import AppIntents
import Foundation
import WidgetKit

/// Widgets only get single taps, so a double tap is two taps on the widget less than a second apart.
enum StepsTaps {
    static let window: TimeInterval = 0.9
    private static func key(_ id: UUID) -> String { "steps.tap.\(id.uuidString)" }
    private static let openKey = "steps.open"

    /// Records this tap; true when it's the second of a double tap.
    static func isDouble(_ id: UUID, now: Date = .now) -> Bool {
        let last = AppGroup.defaults.object(forKey: key(id)) as? Date
        if let last, now.timeIntervalSince(last) < window {
            AppGroup.defaults.removeObject(forKey: key(id))
            return true
        }
        AppGroup.defaults.set(now, forKey: key(id))
        return false
    }

    /// The setup a double tap asked ScreenBee to open. Read once by the app.
    static func takeOpenRequest() -> UUID? {
        defer { AppGroup.defaults.removeObject(forKey: openKey) }
        return AppGroup.defaults.string(forKey: openKey).flatMap(UUID.init(uuidString:))
    }

    static func requestOpen(_ id: UUID) { AppGroup.defaults.set(id.uuidString, forKey: openKey) }
}

/// Shared by the widget taps: on a double tap, opens this setup in ScreenBee.
protocol StepsTapIntent: AppIntent {
    var setupID: String { get }
}

extension StepsTapIntent {
    /// Returns true if it opened the app.
    func openIfDouble(_ id: UUID) async throws -> Bool {
        guard StepsTaps.isDouble(id) else { return false }
        StepsTaps.requestOpen(id)
        if #available(iOS 26.0, macOS 26.0, *) { try await continueInForeground(alwaysConfirm: false) }
        return true
    }
}

/// Home Screen tap: shows the refresh button for a few seconds. Double tap opens the setup.
struct StepsRevealIntent: StepsTapIntent {
    static let title: LocalizedStringResource = "Show Steps refresh"
    static let isDiscoverable = false
    @available(iOS 26.0, macOS 26.0, *)
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }

    @Parameter(title: "Setup") var setupID: String

    init() {}
    init(_ id: UUID) { setupID = id.uuidString }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: setupID) else { return .result() }
        if try await openIfDouble(id) { StepsReveal.hide(id); return .result() }
        StepsReveal.show(id)
        return .result()
    }
}

/// Lock Screen tap: reads Health now. Double tap opens the setup.
struct StepsLockTapIntent: StepsTapIntent {
    static let title: LocalizedStringResource = "Refresh Steps from the Lock Screen"
    static let isDiscoverable = false
    @available(iOS 26.0, macOS 26.0, *)
    static var supportedModes: IntentModes { [.background, .foreground(.dynamic)] }

    @Parameter(title: "Setup") var setupID: String

    init() {}
    init(_ id: UUID) { setupID = id.uuidString }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: setupID) else { return .result() }
        if try await openIfDouble(id) { return .result() }
        await StepsStore.refresh()
        return .result()
    }
}

/// Tap on the refresh button: reads Health now. The widget redraws after it returns.
struct StepsRefreshIntent: AppIntent {
    static let title: LocalizedStringResource = "Refresh Steps"
    static let isDiscoverable = false

    @Parameter(title: "Setup") var setupID: String

    init() {}
    init(_ id: UUID) { setupID = id.uuidString }

    func perform() async throws -> some IntentResult {
        await StepsStore.refresh()
        if let id = UUID(uuidString: setupID) { StepsReveal.hide(id) }
        return .result()
    }
}
