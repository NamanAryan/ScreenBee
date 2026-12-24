import EventKit
import SwiftUI
import WidgetKit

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
    @Environment(CalendarModel.self) private var calendarModel
    @AppStorage("appearance") private var appearance: Appearance = .light
    @State private var debugMatrix: String?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            tab(.gallery) { GalleryView() }
            tab(.widgets) { MyWidgetsView() }
            tab(.settings) { SettingsView() }
        }
        .animation(.easeOut(duration: 0.18), value: state.tab)
        .overlay(alignment: .bottom) {
            if state.showsTabBar {
                TabBar()
                    .frame(maxWidth: Platform.isMac ? 460 : .infinity)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { state.tabBarHeight = $0 }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: state.showsTabBar)
        .background(Palette.canvas.ignoresSafeArea())
        .preferredColorScheme(appearance.scheme)
        .onOpenURL(perform: open)
        #if os(iOS)
        .onChange(of: scenePhase, initial: true) { _, new in
            // A double tap on a Steps widget opens its setup, also when it starts the app.
            if new == .active, let id = StepsTaps.takeOpenRequest() { open(DeepLink.setup(id)) }
        }
        #endif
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
            } else if let arg = UserDefaults.standard.string(forKey: "sbClocks") {
                // Dev only: `-sbClocks <theme>[,clean][,extras][,cities][,last]` shows every clock face at all sizes.
                let parts = arg.split(separator: ",").map(String.init)
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(parts.contains("last") ? ClockConfig.Face.allCases.reversed() : ClockConfig.Face.allCases) { face in
                            let s: Setup = {
                                var s = Plugins.sample(for: "clock")
                                var c = ClockConfig()
                                c.face = face
                                if parts.contains("extras") {
                                    (c.showEvent, c.showProgress, c.showGreeting, c.greetingName) = (true, true, true, "Naman")
                                    (c.stacked, c.numerals) = (true, .all)
                                    let place = WeatherPlace(name: "Sample", latitude: 1, longitude: -170)
                                    WeatherStore.save(.sample(code: 65), for: place)
                                    (c.showWeather, c.weather.place) = (true, place)
                                }
                                if parts.contains("cities") {
                                    c.home = ClockCity(name: "Tokyo", zone: "Asia/Tokyo")
                                    c.cities = ["London", "New York", "Mumbai", "Sydney"].compactMap { n in ClockCity.all.first { $0.name == n } }
                                }
                                s.setConfig(c)
                                s.style.theme = SetupStyle.Theme(rawValue: parts[0]) ?? .paper
                                if parts.contains("clean") { s.style.finish = .clean; s.style.typeface = .rounded }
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
            } else if let arg = UserDefaults.standard.string(forKey: "sbWeathers") {
                // Dev only: `-sbWeathers <theme>[,clean][,days][,nobee]` shows several kinds of weather at all sizes.
                let parts = arg.split(separator: ",").map(String.init)
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach([0, 2, 65, 75, 95], id: \.self) { code in
                            let s: Setup = {
                                let place = WeatherPlace(name: "San Francisco", latitude: Double(code) / 10, longitude: -170)
                                var report = WeatherReport.sample(code: code)
                                if code == 0 { report.current.isDay = false }
                                if code == 75 { report.fetched = .now.addingTimeInterval(-5 * 3600) }
                                WeatherStore.save(report, for: place)
                                var s = Plugins.sample(for: "weather")
                                var c = WeatherConfig()
                                c.spot.place = place
                                c.showBee = !parts.contains("nobee")
                                c.showFeels = code == 65
                                c.strip = parts.contains("days") ? .days : .hours
                                c.units = parts.contains("clean") ? .fahrenheit : .celsius
                                s.setConfig(c)
                                s.style.theme = SetupStyle.Theme(rawValue: parts[0]) ?? .sky
                                if parts.contains("clean") { s.style.finish = .clean; s.style.typeface = .rounded }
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
            } else if let arg = UserDefaults.standard.string(forKey: "sbSteps") {
                // Dev only: `-sbSteps home|lock[,clean]` shows the Steps sample at Home Screen or Lock Screen sizes.
                StepsDebugSheet(lock: arg.hasPrefix("lock"), clean: arg.contains("clean"))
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
                state.widgetsPath = [.edit(id)]
            } else {
                state.widgetsPath = []
            }
        case "calendar":
            // screenbee://calendar/<id>?day=yyyy-MM-dd&event=<id>&agenda=1
            state.tab = .widgets
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func q(_ n: String) -> String? { items.first { $0.name == n }?.value }
            if let arg, let id = UUID(uuidString: arg), library.setups.contains(where: { $0.id == id }) {
                state.widgetsPath = [.calendar(CalendarRoute(setupID: id, day: q("day").flatMap { DayKey.date($0) },
                                                             event: q("event"), agenda: q("agenda") == "1"))]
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
        if d.bool(forKey: "sbSeedLocal") { DebugEvents.seedLocal(); calendarModel.debugReload() }
        if d.bool(forKey: "sbTestSave") {
            // Dev only: saves one event into the default iPhone calendar through the app's normal save path.
            Task {
                let store = EKEventStore()
                guard let target = store.defaultCalendarForNewEvents?.calendarIdentifier else { print("SBTEST no default calendar"); return }
                var draft = EventDraft(day: DayKey.date("2026-12-17")!, destination: .phone(target))
                draft.title = "ScreenBee sync test"
                draft.location = "Home"
                draft.alerts = [15]
                do { try calendarModel.save(draft, original: nil, scope: .thisEvent); print("SBTEST saved") }
                catch { print("SBTEST failed \(error.localizedDescription)") }
            }
        }
        if d.bool(forKey: "sbWeatherHere") {
            // Dev only: looks up real weather for the current location and for a searched town, then opens the widget's editor.
            Task {
                var setup = Plugins.newSetup(for: "weather")
                var c = WeatherConfig()
                c.spot.here = true
                setup.setConfig(c)
                await WeatherStore.refresh(c.spot)
                let here = WeatherStore.herePlace
                print("SBWEATHER here \(here?.name ?? "none") \(here?.key ?? "") \(here.flatMap(WeatherStore.report(for:))?.current.temperature.description ?? "none")")
                let found = try? await WeatherService.places(matching: "Tromsø")
                if let p = found?.first {
                    await WeatherStore.refresh(WeatherSpot(place: p))
                    print("SBWEATHER town \(p.name), \(p.detail) \(WeatherStore.report(for: p)?.current.temperature.description ?? "none")")
                }
                library.save(setup)
                state.tab = .widgets
                state.widgetsPath = [.edit(setup.id)]
                try? await Task.sleep(for: .seconds(1))
                print("SBWEATHER ready")
            }
        }
        #if os(iOS)
        if d.bool(forKey: "sbBottom") {
            // Dev only: scrolls every screen as far down as a finger could.
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                func walk(_ v: UIView) {
                    if let s = v as? UIScrollView, s.bounds.height > 300 {
                        let y = s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height
                        s.setContentOffset(CGPoint(x: 0, y: max(y, -s.adjustedContentInset.top)), animated: false)
                    }
                    v.subviews.forEach(walk)
                }
                for _ in 0..<3 {  // lists grow as rows load
                    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes { scene.windows.forEach(walk) }
                    try? await Task.sleep(for: .milliseconds(150))
                }
            }
        }
        #endif
        if let link = d.string(forKey: "sbOpen").flatMap(URL.init(string:)) { open(link) }
        // `-sbSeedSetups 1` adds one sample of each widget; `-sbCalendar yyyy-MM-dd[,agenda]` opens the first calendar.
        if d.bool(forKey: "sbSeedSetups") && library.setups.isEmpty {
            for info in Plugins.infos { library.save(Plugins.sample(for: info.kind)) }
        }
        if let arg = d.string(forKey: "sbCalendar"), let id = library.setups.first(where: { $0.kind == "calendar" })?.id {
            let parts = arg.split(separator: ",").map(String.init)
            open(DeepLink.calendar(id, day: DayKey.date(parts[0]), agenda: parts.contains("agenda")))
        }
    }
    #endif

    private func tab<V: View>(_ t: AppTab, @ViewBuilder content: () -> V) -> some View {
        content()
            .opacity(state.tab == t ? 1 : 0)
            .allowsHitTesting(state.tab == t)
            .accessibilityHidden(state.tab != t)
    }
}

extension View {
    /// Lets a tab's page scroll clear of the tab bar. It has to sit inside the page's NavigationStack:
    /// space reserved outside one doesn't reach the scroll view.
    func clearsTabBar() -> some View { modifier(TabBarClearance()) }
}

private struct TabBarClearance: ViewModifier {
    @Environment(AppState.self) private var state

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: state.tabBarHeight).allowsHitTesting(false).accessibilityHidden(true)
        }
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

    /// Dev only: ScreenBee-only events, including a crowded day and a weekend span.
    static func seedLocal() {
        let store = LocalEventStore.shared
        guard !store.load().contains(where: { $0.notes == "sb-seed" }) else { return }
        let cal = Calendar.current
        let month = cal.dateInterval(of: .month, for: .now)!.start
        func day(_ n: Int) -> Date { cal.date(byAdding: .day, value: n - 1, to: month)! }
        var all: [LocalEvent] = []
        func add(_ title: String, _ d: Int, hour: Int? = nil, days: Int = 1) {
            var e = LocalEvent()
            e.title = title
            e.notes = "sb-seed"
            if let hour {
                e.start = day(d).addingTimeInterval(Double(hour) * 3600)
                e.end = e.start.addingTimeInterval(7200)
            } else {
                e.isAllDay = true
                e.start = day(d)
                e.end = cal.date(byAdding: .day, value: days, to: e.start)!
            }
            all.append(e)
        }
        add("⚽ Football", 2, hour: 20)
        add("🏕️ Camping", 2, days: 2)
        // A Saturday–Sunday span in this month.
        if let sat = (1...7).first(where: { cal.component(.weekday, from: day($0)) == 7 }) {
            add("🎡 Weekend trip", sat + 7, days: 2)
        }
        add("🎁 Wrap gifts", 24)
        add("🎄 Christmas Eve dinner", 24, hour: 19)
        add("Call grandma", 24, hour: 11)
        add("Church", 24, hour: 22)
        add("Board games", 24, hour: 15)
        var gym = LocalEvent()
        gym.title = "🏋️ Gym"
        gym.notes = "sb-seed"
        gym.start = day(1).addingTimeInterval(7 * 3600)
        gym.end = gym.start.addingTimeInterval(3600)
        gym.repeatRule = .weekly
        all.append(gym)
        try? store.save(store.load() + all)
    }
}
#endif

#if DEBUG
/// Dev only: the Steps sample in a few styles, for README screenshots.
struct StepsDebugSheet: View {
    let lock: Bool
    var clean = false

    var body: some View {
        #if os(iOS)
        VStack(spacing: 14) {
            if lock {
                ForEach([.accessoryCircular, .accessoryRectangular, .accessoryInline] as [WidgetFamily], id: \.self) { f in
                    WidgetPreview(setup: Self.sample(.mint, clean: clean), family: f, scale: f == .accessoryInline ? 1.3 : 1.6)
                }
            } else {
                WidgetPreview(setup: Self.sample(.mint), family: .systemMedium, scale: 0.9)
                HStack(spacing: 14) {
                    WidgetPreview(setup: Self.sample(.honey, steps: 10_480), family: .systemSmall, scale: 0.9)
                    WidgetPreview(setup: Self.sample(.navy, clean: true, steps: 3_150), family: .systemSmall, scale: 0.9)
                }
                WidgetPreview(setup: Self.sample(.peach, clean: true, steps: 8_020), family: .systemMedium, scale: 0.9)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.canvas)
        #else
        EmptyView()
        #endif
    }

    #if os(iOS)
    static func sample(_ theme: SetupStyle.Theme, clean: Bool = false, steps: Int = 6_240) -> Setup {
        var s = Plugins.sample(for: "steps")
        s.id = UUID()
        s.setConfig(StepsConfig(goal: 10_000, sample: steps))
        s.style.theme = theme
        if clean { s.style.finish = .clean; s.style.typeface = .rounded }
        return s
    }
    #endif
}
#endif
