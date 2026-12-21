import AppIntents
import SwiftUI
import WidgetKit

/// Each widget type has an intent that lets you pick one of its setups.
protocol SetupIntent: WidgetConfigurationIntent {
    static var kind: String { get }
    var setupID: String? { get }
}

struct SetupEntry: TimelineEntry {
    enum State: Sendable {
        case ready
        /// No setup of this kind exists yet.
        case needsSetup
        /// The setup picked in Edit Widget was deleted.
        case chooseSetup
    }

    let date: Date
    let setup: Setup
    let state: State
}

/// Shared timeline logic for every widget type.
struct SetupProvider<I: SetupIntent>: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SetupEntry {
        SetupEntry(date: .now, setup: Plugins.sample(for: I.kind), state: .ready)
    }

    func snapshot(for configuration: I, in context: Context) async -> SetupEntry {
        context.isPreview ? placeholder(in: context) : entry(configuration, now: .now)
    }

    func timeline(for configuration: I, in context: Context) async -> Timeline<SetupEntry> {
        let now = Date.now
        let first = entry(configuration, now: now)
        if first.state == .ready { await Plugins.plugin(for: I.kind)?.anyPrepare(first.setup, now: now) }
        let base = first
        let dates = base.state == .ready ? (Plugins.plugin(for: I.kind)?.anyRefreshDates(base.setup, now: now) ?? [now]) : [now]
        let entries = dates.map { SetupEntry(date: $0, setup: base.setup, state: base.state) }
        guard base.state == .ready else { return Timeline(entries: entries, policy: .never) }
        let reload = Plugins.plugin(for: I.kind)?.anyReloadDate(base.setup, now: now)
        return Timeline(entries: entries, policy: reload.map { .after($0) } ?? .atEnd)
    }

    private func entry(_ configuration: I, now: Date) -> SetupEntry {
        let mine = SetupStore.load().filter { $0.kind == I.kind }
        if let id = configuration.setupID {
            if let s = mine.first(where: { $0.id.uuidString == id }) {
                return SetupEntry(date: now, setup: s, state: .ready)
            }
            return SetupEntry(date: now, setup: Plugins.newSetup(for: I.kind), state: .chooseSetup)
        }
        if let first = mine.first {
            return SetupEntry(date: now, setup: first, state: .ready)
        }
        return SetupEntry(date: now, setup: Plugins.newSetup(for: I.kind), state: .needsSetup)
    }
}

/// Helpers for the per-type setup pickers.
enum SetupEntities {
    static func all(kind: String) -> [Setup] {
        SetupStore.load().filter { $0.kind == kind }
    }

    static func find(_ ids: [String], kind: String) -> [Setup] {
        all(kind: kind).filter { ids.contains($0.id.uuidString) }
    }
}

struct SetupWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SetupEntry

    private var info: PluginInfo? { Plugins.plugin(for: entry.setup.kind)?.info }

    /// Tapping the widget opens its settings in ScreenBee.
    private var link: URL {
        switch entry.state {
        case .ready: Plugins.plugin(for: entry.setup.kind)?.anyWidgetURL(entry.setup) ?? DeepLink.setup(entry.setup.id)
        case .needsSetup: DeepLink.new(entry.setup.kind)
        case .chooseSetup: DeepLink.widgets
        }
    }

    var body: some View {
        let look = SetupContent.look(for: entry.setup)
        Group {
            if family.isAccessory && entry.state != .ready {
                // Too small for the bee: a hint to open ScreenBee.
                ViewThatFits {
                    Label(entry.state == .needsSetup ? "Set up in ScreenBee" : "Edit Widget", systemImage: "plus")
                    Image(systemName: "plus")
                }
                .font(.system(size: 13, weight: .semibold))
            } else {
            switch entry.state {
            case .ready:
                SetupContent(setup: entry.setup, family: family, now: entry.date)
                    .environment(\.widgetLinksEnabled, true)
            case .needsSetup:
                message(look, "Create a \(info?.title ?? "widget") in ScreenBee", nil)
            case .chooseSetup:
                message(look, "Choose a setup", "Long-press › Edit Widget")
            }
            }
        }
        .containerBackground(for: .widget) { if family.isAccessory { Color.clear } else { look.background } }
        .widgetURL(link)
    }

    private func message(_ look: WidgetLook, _ title: String, _ detail: String?) -> some View {
        VStack(spacing: 6) {
            BeeMark(height: 34)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(look.ink)
                .multilineTextAlignment(.center)
            if let detail {
                Text(detail).font(.system(size: 11)).foregroundStyle(look.ink2).multilineTextAlignment(.center)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .forcedScheme(look.scheme)
    }
}
