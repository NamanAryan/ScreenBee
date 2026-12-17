import AppIntents
import SwiftUI
import WidgetKit

// Generated from the same template for every widget type. Keep in sync.

struct WeatherSetupEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Weather"
    static let defaultQuery = WeatherSetupQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(_ setup: Setup) {
        id = setup.id.uuidString
        name = setup.name
    }
}

struct WeatherSetupQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [WeatherSetupEntity] {
        SetupEntities.find(identifiers, kind: WeatherIntent.kind).map(WeatherSetupEntity.init)
    }

    func suggestedEntities() async throws -> [WeatherSetupEntity] {
        SetupEntities.all(kind: WeatherIntent.kind).map(WeatherSetupEntity.init)
    }
}

struct WeatherIntent: SetupIntent {
    static let title: LocalizedStringResource = "Weather"
    static let description = IntentDescription("Pick which setup to show.")
    static let kind = WeatherPlugin.info.kind

    @Parameter(title: "Weather")
    var setup: WeatherSetupEntity?

    var setupID: String? { setup?.id }
}

struct WeatherWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WeatherPlugin.info.kind, intent: WeatherIntent.self, provider: SetupProvider<WeatherIntent>()) {
            SetupWidgetView(entry: $0)
        }
        .configurationDisplayName(WeatherPlugin.info.title)
        .description(WeatherPlugin.info.blurb)
        .supportedFamilies(WeatherPlugin.info.families)
        .contentMarginsDisabled()
    }
}
