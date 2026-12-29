import SwiftUI
import WidgetKit

struct PluginInfo: Identifiable, Sendable {
    let kind: String          // stable id, stored in setups and used as the widget kind. Never rename.
    let title: String
    /// One line for the Gallery card.
    let blurb: String
    /// Two lines for the detail page.
    let detail: String
    let symbol: String
    let families: [WidgetFamily]
    /// Theme for new setups.
    let defaultTheme: SetupStyle.Theme
    /// Edge to edge: no padding, e.g. photos.
    let fullBleed: Bool
    /// Offers Background › Photo in the editor.
    let photoBackground: Bool
    /// Previews in the app move on every minute.
    let ticks: Bool
    var id: String { kind }
    /// Only Lock Screen sizes: iOS tints it, so there are no styles to pick.
    var lockScreen: Bool { families.allSatisfy(\.isAccessory) }

    init(kind: String, title: String, blurb: String, detail: String, symbol: String,
         families: [WidgetFamily], defaultTheme: SetupStyle.Theme = .paper, fullBleed: Bool = false, photoBackground: Bool = true, ticks: Bool = false) {
        self.kind = kind
        self.title = title
        self.blurb = blurb
        self.detail = detail
        self.symbol = symbol
        self.families = families
        self.defaultTheme = defaultTheme
        self.fullBleed = fullBleed
        self.photoBackground = photoBackground && !fullBleed
        self.ticks = ticks
    }
}

/// Everything a widget view needs besides its config.
struct RenderContext: Sendable {
    let setupID: UUID
    let name: String
    let createdAt: Date
    let family: WidgetFamily
    let now: Date
    let look: WidgetLook
    /// False in StandBy / when iOS removes the background: show fewer details.
    let showsBackground: Bool
}

/// A widget type. To add one: make a type conforming to this, list it in `Plugins.all`,
/// and add its widget file in ScreenBeeWidgets/Plugins + the WidgetBundle.
protocol WidgetPlugin {
    associatedtype Config: Codable & Sendable
    associatedtype Content: View
    associatedtype Editor: View
    associatedtype LayoutEditor: View = EmptyView
    associatedtype StyleEditor: View = EmptyView

    static var info: PluginInfo { get }
    /// Starting point for a new draft.
    static var defaultConfig: Config { get }
    /// Demo setup shown in the Gallery and the iOS widget picker.
    static var sampleSetup: Setup { get }
    @MainActor static func content(_ config: Config, ctx: RenderContext) -> Content
    @MainActor static func editor(_ config: Binding<Config>) -> Editor
    /// Extra controls for the editor's Layout tab.
    @MainActor static func layoutEditor(_ config: Binding<Config>) -> LayoutEditor
    /// Extra controls at the end of the editor's Style tab.
    @MainActor static func styleEditor(_ config: Binding<Config>) -> StyleEditor
    /// 0…1, how solid the widget background is drawn.
    static func backgroundOpacity(_ config: Config) -> Double
    /// Where tapping the widget goes. Nil: the setup's editor.
    static func widgetURL(_ config: Config, setupID: UUID) -> URL?
    /// Short detail for the My Widgets row, e.g. "12 quotes".
    static func summary(_ config: Config) -> String?
    /// Runs before the widget's timeline is built, e.g. to look something up online.
    static func prepare(_ config: Config, setupID: UUID, now: Date) async
    /// Times the widget should redraw (first one = now). After the last one the widget reloads.
    static func refreshDates(_ config: Config, setupID: UUID, now: Date) -> [Date]
    /// When to ask for new times. Nil: once the last one has been shown.
    static func reloadDate(_ config: Config, now: Date) -> Date?
    /// Files in the App Group this setup uses (kept by cleanup, included in backups).
    static func files(_ config: Config) -> [String]
    /// Extra save validation beyond a non-empty name.
    static func isValid(_ config: Config) -> Bool
}

extension WidgetPlugin where LayoutEditor == EmptyView {
    @MainActor static func layoutEditor(_ config: Binding<Config>) -> EmptyView { EmptyView() }
}

extension WidgetPlugin where StyleEditor == EmptyView {
    @MainActor static func styleEditor(_ config: Binding<Config>) -> EmptyView { EmptyView() }
}

extension WidgetPlugin {
    static func files(_ config: Config) -> [String] { [] }
    static func isValid(_ config: Config) -> Bool { true }
    static var sampleSetup: Setup { newSetup() }
    static func summary(_ config: Config) -> String? { nil }
    static func backgroundOpacity(_ config: Config) -> Double { 1 }
    static func prepare(_ config: Config, setupID: UUID, now: Date) async {}
    static func anyPrepare(_ setup: Setup, now: Date) async { await prepare(config(of: setup), setupID: setup.id, now: now) }
    static func widgetURL(_ config: Config, setupID: UUID) -> URL? { nil }

    static func reloadDate(_ config: Config, now: Date) -> Date? { nil }
    static func anyReloadDate(_ setup: Setup, now: Date) -> Date? { reloadDate(config(of: setup), now: now) }

    static func anyBackgroundOpacity(_ setup: Setup) -> Double { backgroundOpacity(config(of: setup)) }
    static func anyWidgetURL(_ setup: Setup) -> URL? { widgetURL(config(of: setup), setupID: setup.id) }

    @MainActor static func anyStyleEditor(_ setup: Binding<Setup>) -> AnyView {
        AnyView(styleEditor(Binding(
            get: { Self.config(of: setup.wrappedValue) },
            set: { setup.wrappedValue.setConfig($0) }
        )))
    }

    static func config(of setup: Setup) -> Config { setup.config(Config.self) ?? defaultConfig }

    static func newSetup() -> Setup {
        var s = Setup(kind: info.kind, name: info.title, style: SetupStyle(theme: info.defaultTheme))
        s.setConfig(defaultConfig)
        return s
    }

    static func setup(name: String, config: Config, style: SetupStyle? = nil) -> Setup {
        var s = Setup(kind: info.kind, name: name, style: style ?? SetupStyle(theme: info.defaultTheme))
        s.setConfig(config)
        return s
    }

    static func anyRefreshDates(_ setup: Setup, now: Date) -> [Date] {
        refreshDates(config(of: setup), setupID: setup.id, now: now)
    }

    /// Config files plus a background photo.
    static func anyFiles(_ setup: Setup) -> [String] {
        var f = files(config(of: setup))
        if info.photoBackground, let p = setup.style.photo, !PhotoStore.isBundled(p) { f.append(p) }
        return f
    }

    static func anySummary(_ setup: Setup) -> String? { summary(config(of: setup)) }

    @MainActor static func anyLayoutEditor(_ setup: Binding<Setup>) -> AnyView {
        AnyView(layoutEditor(Binding(
            get: { Self.config(of: setup.wrappedValue) },
            set: { setup.wrappedValue.setConfig($0) }
        )))
    }
    static func anyIsValid(_ setup: Setup) -> Bool { isValid(config(of: setup)) }

    @MainActor static func anyContent(_ setup: Setup, ctx: RenderContext) -> AnyView {
        AnyView(content(config(of: setup), ctx: ctx))
    }

    @MainActor static func anyEditor(_ setup: Binding<Setup>) -> AnyView {
        AnyView(editor(Binding(
            get: { Self.config(of: setup.wrappedValue) },
            set: { setup.wrappedValue.setConfig($0) }
        )))
    }
}

/// Links from widgets into the app.
enum DeepLink {
    static let scheme = "screenbee"

    /// Opens this setup's editor.
    static func setup(_ id: UUID) -> URL { URL(string: "\(scheme)://setup/\(id.uuidString)")! }
    /// Opens the editor for a new setup of this kind.
    static func new(_ kind: String) -> URL { URL(string: "\(scheme)://new/\(kind)")! }
    /// Opens My Widgets.
    static let widgets = URL(string: "\(scheme)://widgets")!
}

enum Plugins {
    /// Register new widget types here.
    static var all: [any WidgetPlugin.Type] {
        #if os(iOS)
        [CountdownPlugin.self, QuotePlugin.self, PhotoPlugin.self, CalendarPlugin.self, ClockPlugin.self, WeatherPlugin.self, StepsPlugin.self]
        #else
        // Health isn't on the Mac, so no Steps.
        [CountdownPlugin.self, QuotePlugin.self, PhotoPlugin.self, CalendarPlugin.self, ClockPlugin.self, WeatherPlugin.self]
        #endif
    }

    static var infos: [PluginInfo] { all.map { $0.info } }

    /// Kinds that only work on iPhone (Steps needs Health). Their setups still show on the Mac, e.g. after a backup.
    static func iPhoneOnly(_ kind: String) -> Bool { Platform.isMac && kind == "steps" }

    static func plugin(for kind: String) -> (any WidgetPlugin.Type)? {
        all.first { $0.info.kind == kind }
    }

    static func sample(for kind: String) -> Setup {
        plugin(for: kind)?.sampleSetup ?? Setup(kind: kind, name: kind)
    }

    static func newSetup(for kind: String) -> Setup {
        plugin(for: kind)?.newSetup() ?? Setup(kind: kind, name: kind)
    }
}

/// Renders any setup. The same view is used by real widgets, the Gallery and the editor.
struct SetupContent: View {
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let setup: Setup
    let family: WidgetFamily
    var now: Date = .now

    static func look(for setup: Setup, showsBackground: Bool = true) -> WidgetLook {
        // Without a background (StandBy), fall back to system colours.
        var look = WidgetLook.make(style: setup.style,
                                   allowPhoto: Plugins.plugin(for: setup.kind)?.info.photoBackground ?? false,
                                   system: !showsBackground)
        look.backgroundOpacity = Plugins.plugin(for: setup.kind)?.anyBackgroundOpacity(setup) ?? 1
        return look
    }

    var body: some View {
        if family.isAccessory {
            // Lock Screen: iOS draws the background and the tint.
            Plugins.plugin(for: setup.kind)?.anyContent(setup, ctx: RenderContext(
                setupID: setup.id, name: setup.name, createdAt: setup.createdAt,
                family: family, now: now, look: Self.look(for: setup), showsBackground: false
            ))
        } else {
            homeScreen
        }
    }

    private var homeScreen: some View {
        let look = Self.look(for: setup, showsBackground: showsBackground)
        let fullBleed = Plugins.plugin(for: setup.kind)?.info.fullBleed ?? false
        return Group {
            if let plugin = Plugins.plugin(for: setup.kind) {
                plugin.anyContent(setup, ctx: RenderContext(
                    setupID: setup.id, name: setup.name, createdAt: setup.createdAt,
                    family: family, now: now, look: look, showsBackground: showsBackground
                ))
            } else {
                Text(Plugins.iPhoneOnly(setup.kind) ? "iPhone only" : "Update ScreenBee to show this widget")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(look.ink)
            }
        }
        .padding(fullBleed ? 0 : look.padding + (look.sketch ? 4 : 0))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            // Hand-drawn finish: a wobbly ink frame just inside the widget edge.
            if look.sketch && showsBackground {
                SketchRect(radius: 16, wobble: 1.6, seed: SketchSeed.of(setup.id))
                    .stroke(fullBleed ? Color.white.opacity(0.9) : look.ink.opacity(0.85),
                            style: StrokeStyle(lineWidth: fullBleed ? 2.4 : 1.8, lineCap: .round, lineJoin: .round))
                    .padding(fullBleed ? 9 : 6)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .forcedScheme(look.scheme)
    }
}

extension WidgetFamily {
    /// Pixel size to decode photos at.
    var photoPixels: CGFloat {
        switch self {
        case .systemSmall: 520
        default: 1100
        }
    }

    /// Reference iPhone widget sizes in points.
    var previewSize: CGSize {
        switch self {
        case .systemMedium: CGSize(width: 338, height: 158)
        case .systemLarge: CGSize(width: 338, height: 354)
        #if os(iOS)
        case .accessoryCircular: CGSize(width: 72, height: 72)
        case .accessoryRectangular: CGSize(width: 172, height: 76)
        case .accessoryInline: CGSize(width: 234, height: 26)
        #endif
        default: CGSize(width: 158, height: 158)
        }
    }

    var isAccessory: Bool {
        #if os(iOS)
        [.accessoryCircular, .accessoryRectangular, .accessoryInline].contains(self)
        #else
        false
        #endif
    }

    var label: String {
        switch self {
        case .systemSmall: "Small"
        case .systemMedium: "Medium"
        case .systemLarge: "Large"
        #if os(iOS)
        case .accessoryCircular: "Circle"
        case .accessoryRectangular: "Rectangle"
        case .accessoryInline: "Inline"
        #endif
        default: "Other"
        }
    }
}
