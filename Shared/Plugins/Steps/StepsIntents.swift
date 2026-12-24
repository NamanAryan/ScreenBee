import AppIntents
import Foundation

/// First tap on a Home Screen Steps widget: shows the refresh button for a few seconds.
struct StepsRevealIntent: AppIntent {
    static let title: LocalizedStringResource = "Show Steps refresh"
    static let isDiscoverable = false

    @Parameter(title: "Setup") var setupID: String

    init() {}
    init(_ id: UUID) { setupID = id.uuidString }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: setupID) { StepsReveal.show(id) }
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
