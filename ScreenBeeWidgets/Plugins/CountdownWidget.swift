import AppIntents
import SwiftUI
import WidgetKit

// Generated from the same template for every widget type. Keep in sync.

struct CountdownSetupEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Countdown"
    static let defaultQuery = CountdownSetupQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(_ setup: Setup) {
        id = setup.id.uuidString
        name = setup.name
    }
}

struct CountdownSetupQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [CountdownSetupEntity] {
        SetupEntities.find(identifiers, kind: CountdownIntent.kind).map(CountdownSetupEntity.init)
    }

    func suggestedEntities() async throws -> [CountdownSetupEntity] {
        SetupEntities.all(kind: CountdownIntent.kind).map(CountdownSetupEntity.init)
    }
}

struct CountdownIntent: SetupIntent {
    static let title: LocalizedStringResource = "Countdown"
    static let description = IntentDescription("Pick which setup to show.")
    static let kind = CountdownPlugin.info.kind

    @Parameter(title: "Countdown")
    var setup: CountdownSetupEntity?

    var setupID: String? { setup?.id }
}

struct CountdownWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: CountdownPlugin.info.kind, intent: CountdownIntent.self, provider: SetupProvider<CountdownIntent>()) {
            SetupWidgetView(entry: $0)
        }
        .configurationDisplayName(CountdownPlugin.info.title)
        .description(CountdownPlugin.info.blurb)
        .supportedFamilies(CountdownPlugin.info.families)
        .contentMarginsDisabled()
    }
}
