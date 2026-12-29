import AppIntents
import SwiftUI
import WidgetKit

// Generated from the same template for every widget type. Keep in sync.

struct ClockSetupEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Clock"
    static let defaultQuery = ClockSetupQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(_ setup: Setup) {
        id = setup.id.uuidString
        name = setup.name
    }
}

struct ClockSetupQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [ClockSetupEntity] {
        SetupEntities.find(identifiers, kind: ClockIntent.kind).map(ClockSetupEntity.init)
    }

    func suggestedEntities() async throws -> [ClockSetupEntity] {
        SetupEntities.all(kind: ClockIntent.kind).map(ClockSetupEntity.init)
    }
}

struct ClockIntent: SetupIntent {
    static let title: LocalizedStringResource = "Clock"
    static let description = IntentDescription("Pick which setup to show.")
    static let kind = ClockPlugin.info.kind

    @Parameter(title: "Clock")
    var setup: ClockSetupEntity?

    var setupID: String? { setup?.id }
}

struct ClockWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: ClockPlugin.info.kind, intent: ClockIntent.self, provider: SetupProvider<ClockIntent>()) {
            SetupWidgetView(entry: $0)
        }
        .configurationDisplayName(ClockPlugin.info.title)
        .description(ClockPlugin.info.blurb)
        .supportedFamilies(ClockPlugin.info.families)
        .contentMarginsDisabled()
    }
}
