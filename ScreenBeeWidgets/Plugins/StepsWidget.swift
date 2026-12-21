import AppIntents
import SwiftUI
import WidgetKit

// Generated from the same template for every widget type. Keep in sync.

struct StepsSetupEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Steps"
    static let defaultQuery = StepsSetupQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(_ setup: Setup) {
        id = setup.id.uuidString
        name = setup.name
    }
}

struct StepsSetupQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [StepsSetupEntity] {
        SetupEntities.find(identifiers, kind: StepsIntent.kind).map(StepsSetupEntity.init)
    }

    func suggestedEntities() async throws -> [StepsSetupEntity] {
        SetupEntities.all(kind: StepsIntent.kind).map(StepsSetupEntity.init)
    }
}

struct StepsIntent: SetupIntent {
    static let title: LocalizedStringResource = "Steps"
    static let description = IntentDescription("Pick which setup to show.")
    static let kind = StepsPlugin.info.kind

    @Parameter(title: "Steps")
    var setup: StepsSetupEntity?

    var setupID: String? { setup?.id }
}

struct StepsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: StepsPlugin.info.kind, intent: StepsIntent.self, provider: SetupProvider<StepsIntent>()) {
            SetupWidgetView(entry: $0)
        }
        .configurationDisplayName(StepsPlugin.info.title)
        .description(StepsPlugin.info.blurb)
        .supportedFamilies(StepsPlugin.info.families)
        .contentMarginsDisabled()
    }
}
