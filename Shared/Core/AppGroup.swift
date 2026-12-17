import Foundation

/// Shared folder that both the app and the widget extension can read/write.
enum AppGroup {
    static let id = "group.com.namanaryan.screenbee"

    static var containerURL: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)!
    }

    static var defaults: UserDefaults { UserDefaults(suiteName: id)! }
}
