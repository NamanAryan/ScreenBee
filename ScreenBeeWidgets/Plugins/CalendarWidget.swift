import AppIntents
import SwiftUI
import WidgetKit

// Generated from the same template for every widget type. Keep in sync.

struct CalendarSetupEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Calendar"
    static let defaultQuery = CalendarSetupQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(_ setup: Setup) {
        id = setup.id.uuidString
        name = setup.name
    }
}

struct CalendarSetupQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [CalendarSetupEntity] {
        SetupEntities.find(identifiers, kind: CalendarIntent.kind).map(CalendarSetupEntity.init)
    }

    func suggestedEntities() async throws -> [CalendarSetupEntity] {
        SetupEntities.all(kind: CalendarIntent.kind).map(CalendarSetupEntity.init)
    }
}

struct CalendarIntent: SetupIntent {
    static let title: LocalizedStringResource = "Calendar"
    static let description = IntentDescription("Pick which setup to show.")
    static let kind = CalendarPlugin.info.kind

    @Parameter(title: "Calendar")
    var setup: CalendarSetupEntity?

    var setupID: String? { setup?.id }
}

struct CalendarWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: CalendarPlugin.info.kind, intent: CalendarIntent.self, provider: SetupProvider<CalendarIntent>()) {
            SetupWidgetView(entry: $0)
        }
        .configurationDisplayName(CalendarPlugin.info.title)
        .description(CalendarPlugin.info.blurb)
        .supportedFamilies(CalendarPlugin.info.families)
        .contentMarginsDisabled()
    }
}
