import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// One JSON file with every setup plus the photo files they use.
struct Backup: Codable, Sendable {
    var app = "ScreenBee"
    var version = 1
    var exportedAt = Date.now
    var setups: [Setup]
    var files: [String: Data]

    init(setups: [Setup]) {
        self.setups = setups
        var files: [String: Data] = [:]
        for s in setups {
            for name in Plugins.plugin(for: s.kind)?.anyFiles(s) ?? [] {
                files[name] = PhotoStore.data(name)
            }
        }
        self.files = files
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard (try? c.decode(String.self, forKey: .app)) == "ScreenBee" else {
            throw CocoaError(.fileReadCorruptFile)
        }
        version = (try? c.decode(Int.self, forKey: .version)) ?? 1
        exportedAt = (try? c.decode(Date.self, forKey: .exportedAt)) ?? .now
        setups = try c.decode(LenientArray<Setup>.self, forKey: .setups).values
        files = (try? c.decode([String: Data].self, forKey: .files)) ?? [:]
    }

    func writeFile() throws -> URL {
        let day = exportedAt.formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory.appending(path: "ScreenBee Backup \(day).json")
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
        return url
    }

    static func read(_ url: URL) throws -> Backup {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try JSONDecoder().decode(Backup.self, from: Data(contentsOf: url))
    }

    /// Writes the photo files to disk (setups are applied by the Library).
    func restoreFiles() {
        for (name, data) in files { PhotoStore.restore(data, name: name) }
    }
}

/// Lets ShareLink build the backup file only when you actually share it.
struct BackupExport: Transferable {
    let setups: [Setup]

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { export in
            SentTransferredFile(try Backup(setups: export.setups).writeFile())
        }
    }
}
