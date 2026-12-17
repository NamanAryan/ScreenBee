import AppIntents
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
    static func random(avoiding existing: [QuoteItem], maxLength: Int = 220) async -> (QuoteItem, Source) {
        let taken = Set(existing.map { normalized($0.text) })
        for fetch in [zenQuotes, dummyJSON] {
            // More tries only when a quote repeats one we have or is too long to fit.
            for _ in 0..<3 {
                guard let q = try? await fetch() else { break }
                if !taken.contains(normalized(q.text)) && q.text.count <= maxLength { return (q, .online) }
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

/// Random mode: the current quote for a setup, kept in the App Group so the widget and app agree.
enum RandomQuote {
    private struct Stored: Codable {
        var text: String
        var author: String
        /// Start of the period this quote is for.
        var period: Date
    }

    private static func key(_ id: UUID) -> String { "randomQuote.\(id.uuidString)" }

    private static func load(_ id: UUID) -> Stored? {
        AppGroup.defaults.data(forKey: key(id)).flatMap { try? JSONDecoder().decode(Stored.self, from: $0) }
    }

    private static func store(_ q: QuoteItem, period: Date, id: UUID) {
        let s = Stored(text: q.text, author: q.author, period: period)
        AppGroup.defaults.set(try? JSONEncoder().encode(s), forKey: key(id))
    }

    /// What the widget shows now. Before the first look-up, a built-in quote for this period.
    static func current(_ id: UUID, every: QuoteConfig.Every, now: Date) -> QuoteItem {
        if let s = load(id) { return QuoteItem(text: s.text, author: s.author) }
        let period = Int(every.periodStart(now).timeIntervalSince1970)
        let i = Int(Rotator.mix(Rotator.seed(id) ^ UInt64(bitPattern: Int64(period))) % UInt64(QuoteLibrary.builtIn.count))
        return QuoteLibrary.builtIn[i]
    }

    /// Looks up a new quote once per period.
    static func refreshIfNeeded(_ id: UUID, every: QuoteConfig.Every, now: Date) async {
        let period = every.periodStart(now)
        if let s = load(id), s.period == period { return }
        await refresh(id, every: every, now: now)
    }

    /// Always looks up a new one (→ on the widget, "Show another" in the app).
    static func refresh(_ id: UUID, every: QuoteConfig.Every, now: Date = .now) async {
        let previous = load(id).map { [QuoteItem(text: $0.text, author: $0.author)] } ?? []
        // Short enough for the small widget.
        let (q, _) = await QuoteLibrary.random(avoiding: previous, maxLength: 90)
        store(q, period: every.periodStart(now), id: id)
    }
}

/// → on a random-quote widget: fetches a new quote right away.
struct NewRandomQuoteIntent: AppIntent {
    static let title: LocalizedStringResource = "New random quote"
    static let isDiscoverable = false

    @Parameter(title: "Setup")
    var setupID: String

    init() {}

    init(setupID: UUID) {
        self.setupID = setupID.uuidString
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: setupID),
              let setup = SetupStore.load().first(where: { $0.id == id }) else { return .result() }
        await RandomQuote.refresh(id, every: QuotePlugin.config(of: setup).every)
        return .result()
    }
}
