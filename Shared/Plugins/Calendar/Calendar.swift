import EventKit
import SwiftUI
import WidgetKit

enum CalendarPlugin: WidgetPlugin {
    static let info = PluginInfo(
        kind: "calendar",
        title: "Calendar",
        blurb: "Your month at a glance",
        detail: "This month with today marked,\nand what’s coming up next.",
        symbol: "calendar",
        families: [.systemSmall, .systemMedium, .systemLarge],
        photoBackground: false
    )

    static var defaultConfig: CalendarConfig { CalendarConfig() }

    static func content(_ config: CalendarConfig, ctx: RenderContext) -> CalendarView { CalendarView(config: config, ctx: ctx) }

    static func editor(_ config: Binding<CalendarConfig>) -> CalendarEditor { CalendarEditor(config: config) }

    static func styleEditor(_ config: Binding<CalendarConfig>) -> CalendarGridEditor { CalendarGridEditor(grid: config.grid) }

    static func backgroundOpacity(_ config: CalendarConfig) -> Double { config.grid.backgroundOpacity }

    /// Tapping the widget opens the calendar, not the editor.
    static func widgetURL(_ config: CalendarConfig, setupID: UUID) -> URL? { DeepLink.calendar(setupID) }

    static func summary(_ config: CalendarConfig) -> String? {
        let phone: String
        if config.calendarIDs.isEmpty { phone = "Phone calendars" }
        else if config.calendarIDs == ["none"] { phone = "" }
        else { phone = config.calendarIDs.count == 1 ? "1 calendar" : "\(config.calendarIDs.count) calendars" }
        let parts = [config.showLocal ? "ScreenBee events" : "", phone].filter { !$0.isEmpty }
        return parts.isEmpty ? "No events" : parts.joined(separator: " + ")
    }

    /// Redraw at local midnight and when events start/end; reload hourly to pick up new events.
    static func refreshDates(_ config: CalendarConfig, setupID: UUID, now: Date) -> [Date] {
        let horizon = now.addingTimeInterval(3600)
        let cal = Calendar.current
        var dates: Set<Date> = [now, horizon]
        if let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)), midnight < horizon {
            dates.insert(midnight)
        }
        for e in CalendarData.events(config, from: now.addingTimeInterval(-86_400), to: horizon) {
            if e.start > now && e.start < horizon { dates.insert(e.start) }
            if e.end > now && e.end < horizon { dates.insert(e.end) }
        }
        return dates.sorted()
    }
}

// MARK: - Widget

struct CalendarView: View {
    @Environment(\.widgetLinksEnabled) private var linksEnabled
    let config: CalendarConfig
    let ctx: RenderContext

    var body: some View {
        let cal = Calendar.current
        let look = ctx.look
        switch ctx.family {
        case .systemMedium, .systemLarge:
            let large = ctx.family == .systemLarge
            let weeks: [Date] = large ? CalendarGridLayout.monthWeeks(ctx.now) : {
                let first = CalendarGridLayout.startOfWeek(ctx.now)
                return [first, cal.date(byAdding: .day, value: 7, to: first) ?? first]
            }()
            let end = cal.date(byAdding: .day, value: 7, to: weeks.last ?? ctx.now) ?? ctx.now
            VStack(spacing: 0) {
                CalendarHeading(month: ctx.now, look: look, size: large ? 18 : 14)
                CalendarGridView(weeks: weeks, events: CalendarData.events(config, from: weeks.first ?? ctx.now, to: end),
                                 month: large ? ctx.now : nil, today: ctx.now, look: look, grid: config.grid,
                                 size: large ? .large : .medium,
                                 interaction: linksEnabled ? .links(ctx.setupID) : .none)
                    .padding(.top, large ? 6 : 3)
            }
        default:
            VStack(spacing: 0) {
                CalendarHeading(month: ctx.now, look: look, size: 15)
                CalendarGridView(weeks: CalendarGridLayout.monthWeeks(ctx.now), events: [], month: ctx.now, today: ctx.now,
                                 look: look, grid: config.grid, size: .small, showsEvents: false)
                    .padding(.top, 3)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ctx.now.formatted(date: .complete, time: .omitted))
        }
    }
}

/// Hand-lettered month name with the year.
struct CalendarHeading: View {
    let month: Date
    let look: WidgetLook
    let size: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(month, format: .dateTime.month(.wide))
                .font(look.face.font(look.face == .serif ? size * 1.3 : size))
                .foregroundStyle(look.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            Text(month, format: .dateTime.year())
                .font(.system(size: max(9, size * 0.62), weight: .semibold).monospacedDigit())
                .foregroundStyle(look.ink2)
        }
    }
}

extension EnvironmentValues {
    /// True only inside a real Home Screen widget: parts of the calendar become links.
    @Entry var widgetLinksEnabled = false
}

/// Seven-column grid shared by the widget and the app. All positions come from `CalendarGridLayout`.
struct CalendarGridView: View {
    enum Interaction {
        case none
        /// Widget: dates, events and "+N more" open the app.
        case links(UUID)
        /// App: tapping a date selects it.
        case select((Date) -> Void)
    }

    enum Size {
        case small, medium, large, app

        func metrics(_ s: CalendarGridStyle.Spacing) -> CalendarGridLayout.Metrics {
            let i = s == .compact ? 0 : (s == .standard ? 1 : 2)
            switch self {
            case .small: return .init(dateHeader: 14, chipHeight: 10, chipGap: 1)
            case .medium: return .init(dateHeader: [12.5, 13.5, 15][i], chipHeight: [10, 11, 12.5][i], chipGap: [1, 1.5, 2][i], bottom: 1)
            case .large: return .init(dateHeader: [14, 16, 18][i], chipHeight: [11, 12.5, 14][i], chipGap: [1, 1.5, 2][i])
            case .app: return .init(dateHeader: [24, 26, 28][i], chipHeight: [14, 16, 18][i], chipGap: [2, 2.5, 3][i], bottom: 3)
            }
        }

        var dateFont: CGFloat {
            switch self {
            case .small: 9.5
            case .medium: 10.5
            case .large: 11.5
            case .app: 15
            }
        }
        var chipFont: CGFloat { self == .app ? 11 : (self == .large ? 8.5 : 8) }
        var weekdayFont: CGFloat { self == .app ? 12 : (self == .small ? 8.5 : 9) }
    }

    let weeks: [Date]
    let events: [CalEvent]
    /// Days outside this month are dimmed. Nil: none are.
    let month: Date?
    let today: Date
    var selected: Date? = nil
    let look: WidgetLook
    let grid: CalendarGridStyle
    let size: Size
    var showsEvents = true
    var interaction: Interaction = .none

    private let cal = Calendar.current

    var body: some View {
        VStack(spacing: 0) {
            weekdayRow
            GeometryReader { g in
                let layout = CalendarGridLayout(size: g.size, weekStarts: weeks, events: showsEvents ? events : [],
                                                metrics: size.metrics(grid.spacing), calendar: cal)
                ZStack(alignment: .topLeading) {
                    lines(layout)
                    ForEach(0..<layout.weeks, id: \.self) { w in
                        ForEach(0..<7, id: \.self) { c in dateLabel(layout, week: w, col: c) }
                    }
                    if showsEvents {
                        ForEach(layout.placements) { chip($0) }
                        ForEach(layout.more) { moreLabel($0) }
                    }
                    targets(layout)
                }
                .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            }
        }
    }

    // MARK: Parts

    private var weekdayRow: some View {
        let symbols = CalendarGridLayout.weekdaySymbols(cal)
        let first = weeks.first ?? today
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let weekend = cal.isDateInWeekend(cal.date(byAdding: .day, value: i, to: first) ?? first)
                Text(symbols[i])
                    .font(words(size.weekdayFont, bold: true))
                    .foregroundStyle(look.ink2.opacity(weekend ? 0.65 : 1))
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, size == .app ? 6 : 2)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func lines(_ layout: CalendarGridLayout) -> some View {
        let w = grid.weight.points
        if grid.lines == .full && grid.verticalOpacity > 0 {
            Path { p in
                for x in layout.columnLines {
                    p.move(to: CGPoint(x: x, y: 0))
                    p.addLine(to: CGPoint(x: x, y: layout.size.height))
                }
            }
            .stroke(look.ink.opacity(grid.verticalOpacity), lineWidth: w)
        }
        if grid.lines != .none && grid.horizontalOpacity > 0 {
            Path { p in
                for y in layout.weekLines {
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: layout.size.width, y: y))
                }
            }
            .stroke(look.ink.opacity(grid.horizontalOpacity), lineWidth: w)
        }
        if grid.border && grid.horizontalOpacity > 0 {
            let bw = grid.borderWeight.points
            Group {
                if look.sketch {
                    SketchRect(radius: 8, wobble: 0.8, seed: 41).stroke(look.ink.opacity(grid.horizontalOpacity), lineWidth: bw)
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(look.ink.opacity(grid.horizontalOpacity), lineWidth: bw)
                }
            }
            .frame(width: layout.size.width, height: layout.size.height)
        }
    }

    private func dateLabel(_ layout: CalendarGridLayout, week w: Int, col c: Int) -> some View {
        let day = layout.days[w][c]
        let isToday = cal.isDate(day, inSameDayAs: today)
        let isSelected = selected.map { cal.isDate(day, inSameDayAs: $0) } ?? false
        let inMonth = month.map { cal.isDate(day, equalTo: $0, toGranularity: .month) } ?? true
        let r = showsEvents ? layout.dateRect(week: w, col: c) : layout.cellRect(week: w, col: c)
        let disc = max(0, min(r.height - 1, size.dateFont * 1.65))
        return ZStack {
            if isToday {
                Group {
                    if look.sketch { SketchCircle(seed: 5).fill(look.disc) } else { Circle().fill(look.disc) }
                }
                .frame(width: disc, height: disc)
                .widgetAccentable()
            }
            if isSelected {
                Circle().stroke(look.ink, lineWidth: 1.6).frame(width: disc + 5, height: disc + 5)
            }
            Text("\(cal.component(.day, from: day))")
                .font(words(size.dateFont, bold: isToday || isSelected).monospacedDigit())
                .foregroundStyle(isToday ? look.onDisc : (cal.isDateInWeekend(day) ? look.ink2 : look.ink))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(width: r.width, height: r.height)
        .opacity(inMonth ? 1 : 0.35)
        .offset(x: r.minX, y: r.minY)
        .accessibilityHidden(true)
    }

    private func chip(_ p: CalendarGridLayout.Placement) -> some View {
        let r = p.rect
        let color = p.event.color
        let filled = grid.events == .chips || p.spansDays
        let marker: CGFloat = grid.events == .bars ? 2 : (grid.events == .dots ? 4 : 0)
        let pad: CGFloat = grid.events == .chips || filled ? 3 : 1
        let gap: CGFloat = marker > 0 ? 2.5 : 0
        let shape = UnevenRoundedRectangle(topLeadingRadius: p.continuesBefore ? 0 : 3, bottomLeadingRadius: p.continuesBefore ? 0 : 3,
                                           bottomTrailingRadius: p.continuesAfter ? 0 : 3, topTrailingRadius: p.continuesAfter ? 0 : 3,
                                           style: .continuous)
        return HStack(spacing: gap) {
            if grid.events == .bars {
                RoundedRectangle(cornerRadius: 1).fill(color).frame(width: 2, height: max(0, r.height - 3))
            } else if grid.events == .dots {
                Circle().fill(color).frame(width: 4, height: 4)
            }
            // Explicit width: widgets don't reliably clip text, so nothing may draw outside the chip.
            Text(p.event.title.isEmpty ? "New event" : p.event.title)
                .font(.system(size: size.chipFont, weight: .semibold))
                .foregroundStyle(look.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .allowsTightening(true)
                .frame(width: max(0, r.width - pad * 2 - marker - gap), alignment: .leading)
        }
        .padding(.horizontal, pad)
        .frame(width: r.width, height: r.height, alignment: .leading)
        .background { if filled { shape.fill(color.opacity(grid.chipOpacity)) } }
        .clipShape(shape)
        .offset(x: r.minX, y: r.minY)
        .accessibilityHidden(true)
    }

    private func moreLabel(_ m: CalendarGridLayout.More) -> some View {
        Text(m.rect.width < 34 ? "+\(m.count)" : "+\(m.count) more")
            .font(.system(size: size.chipFont, weight: .bold).monospacedDigit())
            .foregroundStyle(look.ink2)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 2)
            .frame(width: m.rect.width, height: m.rect.height, alignment: .leading)
            .offset(x: m.rect.minX, y: m.rect.minY)
            .accessibilityHidden(true)
    }

    /// Tap targets, from the same layout as the drawing.
    @ViewBuilder private func targets(_ layout: CalendarGridLayout) -> some View {
        switch interaction {
        case .none:
            EmptyView()
        case .links(let id):
            ForEach(0..<layout.weeks, id: \.self) { w in
                ForEach(0..<7, id: \.self) { c in
                    let r = layout.cellRect(week: w, col: c)
                    Link(destination: DeepLink.calendar(id, day: layout.days[w][c])) { hitArea }
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                }
            }
            ForEach(layout.placements) { p in
                Link(destination: DeepLink.calendar(id, day: layout.days[p.week][p.startCol], event: p.event.id)) { hitArea }
                    .frame(width: p.rect.width, height: p.rect.height)
                    .offset(x: p.rect.minX, y: p.rect.minY)
            }
            ForEach(layout.more) { m in
                Link(destination: DeepLink.calendar(id, day: m.day, agenda: true)) { hitArea }
                    .frame(width: m.rect.width, height: m.rect.height)
                    .offset(x: m.rect.minX, y: m.rect.minY)
            }
        case .select(let action):
            ForEach(0..<layout.weeks, id: \.self) { w in
                ForEach(0..<7, id: \.self) { c in
                    let r = layout.cellRect(week: w, col: c)
                    let day = layout.days[w][c]
                    Button { action(day) } label: { hitArea }
                        .buttonStyle(.plain)
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                        .accessibilityLabel(accessibilityLabel(day))
                        .accessibilityAddTraits(selected.map { cal.isDate(day, inSameDayAs: $0) } == true ? .isSelected : [])
                }
            }
        }
    }

    private var hitArea: some View { Rectangle().fill(Color.white.opacity(0.001)) }

    private func accessibilityLabel(_ day: Date) -> String {
        let n = CalendarGridLayout.events(on: day, in: events, cal: cal).count
        let date = day.formatted(.dateTime.weekday(.wide).day().month(.wide))
        let today = cal.isDate(day, inSameDayAs: self.today) ? ", today" : ""
        return n == 0 ? date + today : "\(date)\(today), \(n) event\(n == 1 ? "" : "s")"
    }

    private func words(_ size: CGFloat, bold: Bool) -> Font {
        look.face.isPlayful ? look.face.words(size + 0.5, weight: bold ? 750 : 600)
            : .system(size: size, weight: bold ? .bold : .semibold, design: .rounded)
    }
}

// MARK: - Editors

/// Content tab: where events come from.
struct CalendarEditor: View {
    @Binding var config: CalendarConfig
    @State private var status = CalendarData.status
    @State private var calendars: [PhoneCalendar] = []
    @Environment(\.openURL) private var openURL

    var body: some View {
        Group {
            FormSection("Show events from", footer: "ScreenBee events stay on this \(Platform.device) and work without calendar access.") {
                FormToggleRow("ScreenBee events", isOn: $config.showLocal)
                switch status {
                case .fullAccess:
                    EmptyView()
                case .notDetermined:
                    FormButtonRow(title: "Connect \(Platform.device) calendars", systemImage: "calendar.badge.plus") {
                        Task {
                            _ = await CalendarData.requestAccess()
                            refresh()
                        }
                    }
                default:
                    VStack(alignment: .leading, spacing: 8) {
                        Text("ScreenBee can’t see your \(Platform.device) calendars. Turn on Full Access in \(Platform.calendarSettings).")
                            .appFont(14)
                            .foregroundStyle(Palette.ink2)
                        Button("Open Settings") { if let u = Platform.settingsURL { openURL(u) } }
                            .appFont(15, .medium)
                            .foregroundStyle(Palette.actionText)
                    }
                    .padding(14)
                }
            }

            if status == .fullAccess {
                FormSection("\(Platform.device) calendars", footer: "Your calendar accounts keep these in sync. Subscribed calendars can be shown but not edited.") {
                    ForEach(calendars) { c in
                        Toggle(isOn: binding(for: c.id)) {
                            HStack(spacing: 10) {
                                Circle().fill(c.color).frame(width: 12, height: 12)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(c.title).appFont(16).foregroundStyle(Palette.ink)
                                    Text(c.writable ? c.source : "\(c.source) · Read-only").appFont(12).foregroundStyle(Palette.ink2)
                                }
                            }
                        }
                        .tint(Palette.honey)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 50)
                    }
                }
            }
            FormSection {
                FormToggleRow("Show all-day events", isOn: $config.showAllDay)
            }
        }
        .onAppear(perform: refresh)
    }

    private func refresh() {
        status = CalendarData.status
        calendars = CalendarData.calendars()
    }

    /// Empty list means "all"; toggling keeps that rule.
    private func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { config.calendarIDs.isEmpty || config.calendarIDs.contains(id) },
            set: { on in
                var ids = config.calendarIDs.isEmpty ? calendars.map(\.id) : config.calendarIDs.filter { $0 != "none" }
                if on { if !ids.contains(id) { ids.append(id) } } else { ids.removeAll { $0 == id } }
                if ids.isEmpty { ids = ["none"] }  // matches no calendar
                config.calendarIDs = Set(ids) == Set(calendars.map(\.id)) ? [] : ids
            }
        )
    }
}

/// Style tab: the month grid's look. Every change shows in the preview at once.
struct CalendarGridEditor: View {
    @Binding var grid: CalendarGridStyle
    @State private var advanced = false

    var body: some View {
        EditorGroup("Calendar grid") {
            VStack(alignment: .leading, spacing: 16) {
                SketchSegmented(options: CalendarGridStyle.Lines.allCases, selection: $grid.lines, label: \.label)
                percent("Grid opacity", value: Binding(get: { grid.opacity }, set: { grid.setOpacity($0) }))
                labeled("Line weight") {
                    SketchSegmented(options: CalendarGridStyle.Weight.allCases, selection: $grid.weight, label: \.label)
                }
                labeled("Cell spacing") {
                    SketchSegmented(options: CalendarGridStyle.Spacing.allCases, selection: $grid.spacing, label: \.label)
                }
                labeled("Events") {
                    SketchSegmented(options: CalendarGridStyle.Events.allCases, selection: $grid.events, label: \.label)
                }
                percent("Event fill", value: $grid.chipOpacity)

                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { advanced.toggle() }
                } label: {
                    HStack {
                        Text("More grid options").appFont(15, .medium)
                        Spacer()
                        Image(systemName: "chevron.down").rotationEffect(.degrees(advanced ? 180 : 0))
                    }
                    .foregroundStyle(Palette.actionText)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if advanced {
                    VStack(alignment: .leading, spacing: 16) {
                        percent("Week lines", value: $grid.horizontalOpacity)
                        percent("Day lines", value: $grid.verticalOpacity)
                        FormSection {
                            FormToggleRow("Outer border", isOn: $grid.border)
                        }
                        if grid.border {
                            labeled("Border weight") {
                                SketchSegmented(options: CalendarGridStyle.Weight.allCases, selection: $grid.borderWeight, label: \.label)
                            }
                        }
                        percent("Background", value: $grid.backgroundOpacity)
                        Text("Some Home Screen modes draw their own backing behind see-through widgets.")
                            .appFont(12.5, relativeTo: .caption)
                            .foregroundStyle(Palette.ink2)
                            .padding(.horizontal, 4)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { grid = CalendarGridStyle() }
                } label: {
                    Label("Reset to default", systemImage: "arrow.counterclockwise")
                        .appFont(15, .semibold)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                }
                .buttonStyle(SketchButtonStyle(fill: Palette.surface, seed: 12))
                .disabled(grid.isDefault)
                .opacity(grid.isDefault ? 0.45 : 1)
            }
        }
        .sensoryFeedback(.selection, trigger: grid.lines)
        .sensoryFeedback(.selection, trigger: grid.events)
    }

    private func labeled<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).appFont(14, .semibold).foregroundStyle(Palette.ink2).padding(.leading, 4)
            content()
        }
    }

    private func percent(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).appFont(14, .semibold).foregroundStyle(Palette.ink2)
                Spacer()
                Text("\(Int((value.wrappedValue * 100).rounded()))%")
                    .appFont(14, .semibold)
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 4)
            Slider(value: value, in: 0...1, step: 0.05)
                .tint(Palette.honey)
                .accessibilityLabel(title)
                .accessibilityValue("\(Int((value.wrappedValue * 100).rounded())) percent")
        }
    }
}
