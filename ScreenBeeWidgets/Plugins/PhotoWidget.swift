import AppIntents
import SwiftUI
import WidgetKit

// Generated from the same template for every widget type. Keep in sync.

struct PhotoSetupEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Photos"
    static let defaultQuery = PhotoSetupQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(_ setup: Setup) {
        id = setup.id.uuidString
        name = setup.name
    }
}

struct PhotoSetupQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [PhotoSetupEntity] {
        SetupEntities.find(identifiers, kind: PhotoIntent.kind).map(PhotoSetupEntity.init)
    }

    func suggestedEntities() async throws -> [PhotoSetupEntity] {
        SetupEntities.all(kind: PhotoIntent.kind).map(PhotoSetupEntity.init)
    }
}

struct PhotoIntent: SetupIntent {
    static let title: LocalizedStringResource = "Photos"
    static let description = IntentDescription("Pick which setup to show.")
    static let kind = PhotoPlugin.info.kind

    @Parameter(title: "Photos")
    var setup: PhotoSetupEntity?

    var setupID: String? { setup?.id }
}

struct PhotoWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: PhotoPlugin.info.kind, intent: PhotoIntent.self, provider: SetupProvider<PhotoIntent>()) {
            SetupWidgetView(entry: $0)
        }
        .configurationDisplayName(PhotoPlugin.info.title)
        .description(PhotoPlugin.info.blurb)
        .supportedFamilies(PhotoPlugin.info.families)
        .contentMarginsDisabled()
    }
}
