import Foundation

/// Decodes an array but skips elements that fail, instead of failing everything.
struct LenientArray<T: Decodable>: Decodable {
    let values: [T]
    private struct Item: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }
    init(from decoder: Decoder) throws {
        values = try [Item](from: decoder).compactMap(\.value)
    }
}

/// Reads/writes all setups as one JSON file in the App Group folder.
enum SetupStore {
    private struct FileFormat: Encodable {
        var version = 1
        var setups: [Setup]
    }

    private struct ReadFormat: Decodable {
        let setups: LenientArray<Setup>
    }

    static var fileURL: URL { AppGroup.containerURL.appending(path: "setups.json") }

    static func load() -> [Setup] { loadResult(backupOnError: false).setups }

    /// `ok == false` means a file exists but couldn't be read (it's copied aside if asked).
    static func loadResult(backupOnError: Bool) -> (setups: [Setup], ok: Bool) {
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return ([], true) }
        do {
            let data = try Data(contentsOf: fileURL)
            return (try JSONDecoder().decode(ReadFormat.self, from: data).setups.values, true)
        } catch {
            if backupOnError {
                let backup = AppGroup.containerURL.appending(path: "setups.unreadable-\(Int(Date.now.timeIntervalSince1970)).json")
                try? FileManager.default.copyItem(at: fileURL, to: backup)
            }
            return ([], false)
        }
    }

    static func save(_ setups: [Setup]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(FileFormat(setups: setups)).write(to: fileURL, options: .atomic)
    }
}
