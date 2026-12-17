import SwiftUI

/// How the app itself looks; widgets have their own themes.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Three tabs kept alive side by side, with a hand-drawn tab bar.
struct RootView: View {
    @Environment(AppState.self) private var state
    @Environment(Library.self) private var library
    @AppStorage("appearance") private var appearance: Appearance = .light
    @State private var debugMatrix: String?

    var body: some View {
        ZStack {
            tab(.gallery) { GalleryView() }
            tab(.widgets) { MyWidgetsView() }
            tab(.settings) { SettingsView() }
        }
        .animation(.easeOut(duration: 0.18), value: state.tab)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if state.showsTabBar {
                TabBar().transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: state.showsTabBar)
        .background(Palette.canvas.ignoresSafeArea())
        .preferredColorScheme(appearance.scheme)
        .onOpenURL(perform: open)
        #if DEBUG
        .overlay {
            if let theme = UserDefaults.standard.string(forKey: "sbLayouts").flatMap(SetupStyle.Theme.init(rawValue:)) {
                // Dev only: `-sbLayouts <theme>` shows every countdown layout at all sizes.
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(CountdownConfig.Layout.allCases) { layout in
                            let s: Setup = {
                                var s = Plugins.sample(for: "countdown")
                                var c = CountdownPlugin.config(of: s)
                                c.layout = layout
                                s.setConfig(c)
                                s.style.theme = theme
                                return s
                            }()
                            HStack(alignment: .top, spacing: 8) {
                                WidgetPreview(setup: s, family: .systemLarge, scale: 0.5)
                                VStack(spacing: 8) {
                                    WidgetPreview(setup: s, family: .systemMedium, scale: 0.5)
                                    WidgetPreview(setup: s, family: .systemSmall, scale: 0.5)
                                }
                            }
                        }
                    }
                    .padding(.top, 50).padding(.horizontal, 8)
                }
                .background(Palette.canvas)
            } else if let kind = UserDefaults.standard.string(forKey: "sbLarge") {
                // Dev only: `-sbLarge <kind>` shows one widget's large + medium at full size.
                VStack(spacing: 12) {
                    WidgetPreview(setup: Plugins.sample(for: kind), family: .systemLarge)
                    WidgetPreview(setup: Plugins.sample(for: kind), family: .systemMedium)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.canvas)
            } else if let theme = debugMatrix.flatMap(SetupStyle.Theme.init(rawValue:)) {
                // Dev only: `-sbMatrix <theme>` shows every widget at all sizes, scaled, for review.
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Plugins.infos) { info in
                            let s = { var s = Plugins.sample(for: info.kind); s.style.theme = theme; return s }()
                            HStack(alignment: .top, spacing: 8) {
                                WidgetPreview(setup: s, family: .systemLarge, scale: 0.5)
                                VStack(spacing: 8) {
                                    WidgetPreview(setup: s, family: .systemMedium, scale: 0.5)
                                    WidgetPreview(setup: s, family: .systemSmall, scale: 0.5)
                                }
                            }
                        }
                    }
                    .padding(.top, 50).padding(.horizontal, 8)
                }
                .background(Palette.canvas)
            }
        }
        .onAppear(perform: applyDebugLaunch)
        #endif
    }

    /// screenbee://setup/<id>, screenbee://new/<kind>, screenbee://widgets
    private func open(_ url: URL) {
        guard url.scheme == DeepLink.scheme else { return }
        let arg = url.pathComponents.dropFirst().first
        switch url.host() {
        case "setup":
            state.tab = .widgets
            if let arg, let id = UUID(uuidString: arg), library.setups.contains(where: { $0.id == id }) {
                state.widgetsPath = [id]
            } else {
                state.widgetsPath = []
            }
        case "new":
            state.tab = .gallery
            if let arg, Plugins.plugin(for: arg) != nil { state.galleryPath = [arg] }
        default:
            state.tab = .widgets
            state.widgetsPath = []
        }
    }

    #if DEBUG
    /// Dev only: `-sbTab widgets|settings`, `-sbDetail <kind>` open a screen directly for screenshots.
    private func applyDebugLaunch() {
        let d = UserDefaults.standard
        if let t = d.string(forKey: "sbTab"), let tab = AppTab(rawValue: t) { state.tab = tab }
        if let kind = d.string(forKey: "sbDetail") { state.galleryPath = [kind] }
        debugMatrix = d.string(forKey: "sbMatrix")
        if d.bool(forKey: "sbSeedEvents") { DebugEvents.seed() }
    }
    #endif

    private func tab<V: View>(_ t: AppTab, @ViewBuilder content: () -> V) -> some View {
        content()
            .opacity(state.tab == t ? 1 : 0)
            .allowsHitTesting(state.tab == t)
            .accessibilityHidden(state.tab != t)
    }
}

private struct TabBar: View {
    @Environment(AppState.self) private var state
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 6) {
            ForEach(AppTab.allCases) { t in
                let selected = state.tab == t
                Button {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.7)) { state.tab = t }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: t.icon)
                            .font(.system(size: 19, weight: .semibold))
                            .symbolEffect(.bounce, value: selected)
                            .frame(height: 24)
                        Text(t.title).handFont(13, weight: selected ? 700 : 500, relativeTo: .caption)
                    }
                    .foregroundStyle(selected ? Palette.onHoney : Palette.ink2)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background {
                        if selected {
                            SketchRect(radius: 16, wobble: 1.4, seed: 41)
                                .fill(Palette.honey)
                                .overlay(SketchRect(radius: 16, wobble: 1.4, seed: 41).stroke(Palette.ink, lineWidth: 1.6))
                                .matchedGeometryEffect(id: "tab", in: ns)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(SquishStyle(scale: 0.92))
                .accessibilityLabel(t.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(6)
        .sketchCard(radius: 22, seed: 40, line: 1.8)
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
        .sensoryFeedback(.selection, trigger: state.tab)
    }
}

/// Bobbing bee + hand-lettered title with a honey squiggle, and an optional subtitle.
struct ScreenHeader: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    var subtitle: String? = nil
    @State private var drawn = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: -2) {
                    Text(title)
                        .handFont(38, weight: 800, relativeTo: .largeTitle)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .accessibilityAddTraits(.isHeader)
                    Squiggle()
                        .trim(from: 0, to: drawn ? 1 : 0)
                        .stroke(Palette.honey, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .frame(width: 92, height: 8)
                        .padding(.leading, 2)
                        .accessibilityHidden(true)
                }
                Spacer(minLength: 8)
                BeeMark(height: 58, bobbing: true)
            }
            if let subtitle {
                Text(subtitle)
                    .appFont(15)
                    .foregroundStyle(Palette.ink2)
                    .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .onAppear {
            if reduceMotion { drawn = true } else { withAnimation(.easeOut(duration: 0.6).delay(0.15)) { drawn = true } }
        }
    }
}

/// Honey sketch button: fill prints off-register, presses flat.
struct HoneyButton: View {
    let title: String
    var systemImage: String? = nil
    var width: CGFloat? = nil
    var height: CGFloat = 52
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage { Image(systemName: systemImage).font(.system(size: 15, weight: .bold)) }
                Text(title).handFont(18, weight: 700, relativeTo: .body)
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: width)
            .frame(minHeight: height)
            .contentShape(Rectangle())
        }
        .buttonStyle(SketchButtonStyle())
    }
}

/// Quieter white sketch button, e.g. "+ New widget".
struct OutlineButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage).font(.system(size: 14, weight: .bold))
                Text(title).handFont(16, weight: 650, relativeTo: .body)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(SketchButtonStyle(fill: Palette.surface, seed: 12))
    }
}

#if DEBUG
import EventKit

/// Dev only: fills the simulator calendar with sample events for screenshots.
enum DebugEvents {
    static func seed() {
        let store = EKEventStore()
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess,
              let calendar = store.defaultCalendarForNewEvents else { return }
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let month = cal.dateInterval(of: .month, for: .now)!
        let existing = store.events(matching: store.predicateForEvents(withStart: month.start, end: month.end, calendars: nil))
        guard !existing.contains(where: { $0.notes == "sb-seed" }) else { return }
        func add(_ title: String, day: Int, hour: Int? = nil, days: Int = 1) {
            let e = EKEvent(eventStore: store)
            e.title = title
            e.calendar = calendar
            e.notes = "sb-seed"
            let start = cal.date(byAdding: .day, value: day, to: today)!
            if let hour {
                e.startDate = start.addingTimeInterval(Double(hour) * 3600)
                e.endDate = e.startDate.addingTimeInterval(5400)
            } else {
                e.isAllDay = true
                e.startDate = start
                e.endDate = cal.date(byAdding: .day, value: days, to: start)!
            }
            try? store.save(e, span: .thisEvent)
        }
        add("⚽ Real Sociedad", day: -14, hour: 20)
        add("🪐 Space talk", day: -10)
        add("⚽ Arsenal", day: -6, hour: 21)
        add("Dentist", day: 0, hour: 11)
        add("⚽ Real Madrid", day: 2, hour: 20)
        add("🎄 Holidays", day: 7, days: 4)
        add("Christmas", day: 9)
        add("Dinner w/ Riya", day: 9, hour: 19)
        add("Gym", day: 9, hour: 7)
        add("New Year", day: 16)
    }
}
#endif
