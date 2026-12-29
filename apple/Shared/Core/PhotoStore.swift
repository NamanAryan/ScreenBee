import Foundation
import ImageIO

/// Resized photo copies in the App Group folder. Setups reference them by file name.
enum PhotoStore {
    static var folder: URL {
        let url = AppGroup.containerURL.appending(path: "photos", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func url(_ name: String) -> URL {
        folder.appending(path: (name as NSString).lastPathComponent)
    }

    /// Names starting with this load from the app bundle (sample photos).
    static let bundlePrefix = "bundle:"

    static func isBundled(_ name: String) -> Bool { name.hasPrefix(bundlePrefix) }

    static func load(_ name: String, maxPixel: CGFloat) -> PlatformImage? {
        let source: URL?
        if isBundled(name) {
            let file = String(name.dropFirst(bundlePrefix.count)) as NSString
            source = Bundle.main.url(forResource: file.deletingPathExtension, withExtension: file.pathExtension)
        } else {
            source = url(name)
        }
        guard let source, let src = CGImageSourceCreateWithURL(source as CFURL, nil),
              let cg = thumbnail(src, maxPixel: maxPixel) else { return nil }
        return Platform.image(cg)
    }

    /// Resizes (max 1200 px), saves as JPEG, returns the new file name. Runs off the main thread.
    static func importImage(_ data: Data) async -> String? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = thumbnail(src, maxPixel: 1200),
              let jpeg = Platform.jpeg(cg, quality: 0.85) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try jpeg.write(to: url(name), options: .atomic)
            return name
        } catch {
            return nil
        }
    }

    static func data(_ name: String) -> Data? { try? Data(contentsOf: url(name)) }

    /// Used by backup restore. Never overwrites an existing file.
    static func restore(_ data: Data, name: String) {
        let target = url(name)
        guard !FileManager.default.fileExists(atPath: target.path(percentEncoded: false)) else { return }
        try? data.write(to: target, options: .atomic)
    }

    static func allNames() -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
    }

    /// Deletes photo files no setup uses.
    static func garbageCollect(keep: Set<String>) {
        for name in allNames() where !keep.contains(name) {
            try? FileManager.default.removeItem(at: url(name))
        }
    }

    private static func thumbnail(_ src: CGImageSource, maxPixel: CGFloat) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary)
    }
}
