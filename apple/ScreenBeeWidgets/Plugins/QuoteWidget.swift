import AppIntents
import SwiftUI
import WidgetKit

// Generated from the same template for every widget type. Keep in sync.

struct QuoteSetupEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Quote"
    static let defaultQuery = QuoteSetupQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(_ setup: Setup) {
        id = setup.id.uuidString
        name = setup.name
    }
}

struct QuoteSetupQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [QuoteSetupEntity] {
        SetupEntities.find(identifiers, kind: QuoteIntent.kind).map(QuoteSetupEntity.init)
    }

    func suggestedEntities() async throws -> [QuoteSetupEntity] {
        SetupEntities.all(kind: QuoteIntent.kind).map(QuoteSetupEntity.init)
    }
}

struct QuoteIntent: SetupIntent {
    static let title: LocalizedStringResource = "Quote"
    static let description = IntentDescription("Pick which setup to show.")
    static let kind = QuotePlugin.info.kind

    @Parameter(title: "Quote")
    var setup: QuoteSetupEntity?

    var setupID: String? { setup?.id }
}

struct QuoteWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: QuotePlugin.info.kind, intent: QuoteIntent.self, provider: SetupProvider<QuoteIntent>()) {
            SetupWidgetView(entry: $0)
        }
        .configurationDisplayName(QuotePlugin.info.title)
        .description(QuotePlugin.info.blurb)
        .supportedFamilies(QuotePlugin.info.families)
        .contentMarginsDisabled()
    }
}
