import Foundation

/// Finds a random quote with its author: online first, then a small built-in set.
/// Nothing about the person is sent; the request carries no data.
enum QuoteLibrary {
    enum Source: Sendable { case online, builtIn }

    /// Used when there's no connection or the online sources fail.
    static let builtIn: [QuoteItem] = [
        QuoteItem(text: "The best way out is always through.", author: "Robert Frost"),
        QuoteItem(text: "Act as if what you do makes a difference. It does.", author: "William James"),
        QuoteItem(text: "Well done is better than well said.", author: "Benjamin Franklin"),
        QuoteItem(text: "It does not matter how slowly you go as long as you do not stop.", author: "Confucius"),
        QuoteItem(text: "Do what you can, with what you have, where you are.", author: "Theodore Roosevelt"),
        QuoteItem(text: "Happiness depends upon ourselves.", author: "Aristotle"),
        QuoteItem(text: "Not all those who wander are lost.", author: "J. R. R. Tolkien"),
        QuoteItem(text: "The only way to do great work is to love what you do.", author: "Steve Jobs"),
        QuoteItem(text: "If you want to go fast, go alone. If you want to go far, go together.", author: "African proverb"),
        QuoteItem(text: "Life is what happens when you’re busy making other plans.", author: "John Lennon"),
        QuoteItem(text: "Dwell on the beauty of life.", author: "Marcus Aurelius"),
        QuoteItem(text: "Little by little, one travels far.", author: "Spanish proverb"),
        QuoteItem(text: "Hope is the thing with feathers.", author: "Emily Dickinson"),
        QuoteItem(text: "Stay hungry. Stay foolish.", author: "Stewart Brand"),
    ]

    /// A quote not already in `existing` (by text), and where it came from.
    static func random(avoiding existing: [QuoteItem]) async -> (QuoteItem, Source) {
        let taken = Set(existing.map { normalized($0.text) })
        for fetch in [zenQuotes, dummyJSON] {
            // A second try only when the first one repeats a quote we already have.
            for _ in 0..<2 {
                guard let q = try? await fetch() else { break }
                if !taken.contains(normalized(q.text)) { return (q, .online) }
            }
        }
        let fresh = builtIn.filter { !taken.contains(normalized($0.text)) }
        let pick = (fresh.isEmpty ? builtIn : fresh).randomElement() ?? builtIn[0]
        return (QuoteItem(text: pick.text, author: pick.author), .builtIn)
    }

    // MARK: Online sources

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 4
        c.timeoutIntervalForResource = 5
        c.httpCookieStorage = nil
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    private enum Failure: Error { case badResponse, empty }

    private static func get(_ url: String) async throws -> Data {
        guard let u = URL(string: url) else { throw Failure.badResponse }
        let (data, response) = try await session.data(from: u)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.badResponse }
        return data
    }

    /// zenquotes.io: `[{"q": text, "a": author}]`. When rate-limited it returns a notice signed "zenquotes.io".
    private static func zenQuotes() async throws -> QuoteItem {
        struct Row: Decodable { let q: String; let a: String }
        let rows = try JSONDecoder().decode([Row].self, from: try await get("https://zenquotes.io/api/random"))
        guard let r = rows.first, !r.a.lowercased().contains("zenquotes") else { throw Failure.empty }
        return try clean(r.q, r.a)
    }

    /// dummyjson.com: `{"quote": text, "author": author}`.
    private static func dummyJSON() async throws -> QuoteItem {
        struct Row: Decodable { let quote: String; let author: String }
        let r = try JSONDecoder().decode(Row.self, from: try await get("https://dummyjson.com/quotes/random"))
        return try clean(sentenceCase(r.quote), r.author)
    }

    /// "History Is More Or Less Bunk." → "History is more or less bunk."
    private static func sentenceCase(_ text: String) -> String {
        let words = text.split(separator: " ")
        let capped = words.filter { $0.first?.isUppercase == true }.count
        guard words.count > 3, Double(capped) / Double(words.count) > 0.8 else { return text }
        var out = ""
        var startOfSentence = true
        for w in words {
            var word = String(w)
            if !startOfSentence && word != "I" && !word.hasPrefix("I'") && !word.hasPrefix("I’") { word = word.lowercased() }
            out += (out.isEmpty ? "" : " ") + word
            startOfSentence = [".", "!", "?"].contains(word.last ?? " ")
        }
        return out
    }

    private static func clean(_ text: String, _ author: String) throws -> QuoteItem {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Some sources capitalise after apostrophes ("Doesn'T", "I'M").
        var chars = Array(t)
        for i in chars.indices where i >= 2 && chars[i].isUppercase && (chars[i - 1] == "'" || chars[i - 1] == "’")
            && chars[i - 2].isLetter && (i + 1 == chars.count || !chars[i + 1].isLetter) {
            chars[i] = Character(chars[i].lowercased())
        }
        t = String(chars).replacingOccurrences(of: "'", with: "’")
        let a = author.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, t.count <= 220 else { throw Failure.empty }
        return QuoteItem(text: t, author: a.lowercased() == "unknown" ? "" : a)
    }

    private static func normalized(_ s: String) -> String {
        s.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}
