import Foundation

/// Shared folder that both the app and the widget extension can read/write.
enum AppGroup {
    /// Set from BUNDLE_PREFIX in Config.xcconfig (via Info.plist), so forks only change that file.
    static let id = Bundle.main.object(forInfoDictionaryKey: "SBAppGroup") as? String ?? "group.com.namanaryan.screenbee"

    static var containerURL: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)!
    }

    static var defaults: UserDefaults { UserDefaults(suiteName: id)! }
}
