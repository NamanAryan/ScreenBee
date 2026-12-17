import EventKit
import SwiftUI
import WidgetKit

struct CalendarConfig: Codable, Hashable, Sendable {
    /// Calendar identifiers to show. Empty = all calendars.
    var calendarIDs: [String] = []
    var showAllDay = true

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        calendarIDs = (try? c.decode([String].self, forKey: .calendarIDs)) ?? []
        showAllDay = (try? c.decode(Bool.self, forKey: .showAllDay)) ?? true
    }
}

struct CalEvent: Hashable, Sendable {
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let color: Color
}

/// Reads events from the phone's Calendar database. Nothing leaves the device.
enum CalendarData {
    static var hasAccess: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    static func requestAccess() async -> Bool {
        let store = EKEventStore()
        return (try? await store.requestFullAccessToEvents()) ?? false
    }

    static func calendars() -> [(id: String, title: String, color: Color, source: String)] {
        guard hasAccess else { return [] }
        return EKEventStore().calendars(for: .event)
            .sorted { ($0.source.title, $0.title) < ($1.source.title, $1.title) }
            .map { ($0.calendarIdentifier, $0.title, Color(cgColor: $0.cgColor), $0.source.title) }
    }

    static func events(_ config: CalendarConfig, from: Date, to: Date) -> [CalEvent] {
        guard hasAccess else { return [] }
        let store = EKEventStore()
        var calendars: [EKCalendar]? = nil
        if !config.calendarIDs.isEmpty {
            let chosen = store.calendars(for: .event).filter { config.calendarIDs.contains($0.calendarIdentifier) }
            guard !chosen.isEmpty else { return [] }
            calendars = chosen
        }
        let predicate = store.predicateForEvents(withStart: from, end: to, calendars: calendars)
        return store.events(matching: predicate)
            .filter { config.showAllDay || !$0.isAllDay }
            .sorted { $0.startDate < $1.startDate }
            .map { CalEvent(title: $0.title ?? "", start: $0.startDate, end: $0.endDate, isAllDay: $0.isAllDay, color: Color(cgColor: $0.calendar.cgColor)) }
    }

    static func upcoming(_ config: CalendarConfig, now: Date, limit: Int) -> [CalEvent] {
        Array(events(config, from: Calendar.current.startOfDay(for: now), to: now.addingTimeInterval(7 * 86_400))
            .filter { $0.end > now }
            .prefix(limit))
    }
}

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

    static func summary(_ config: CalendarConfig) -> String? {
        if config.calendarIDs.isEmpty { return "Phone calendars" }
        if config.calendarIDs == ["none"] { return "No calendars" }
        return config.calendarIDs.count == 1 ? "1 calendar" : "\(config.calendarIDs.count) calendars"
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

struct CalendarView: View {
    let config: CalendarConfig
    let ctx: RenderContext

    var body: some View {
        switch ctx.family {
        case .systemMedium:
            EventCalendar(config: config, ctx: ctx, span: .twoWeeks)
        case .systemLarge:
            EventCalendar(config: config, ctx: ctx, span: .month)
        default:
            MonthGrid(now: ctx.now, look: ctx.look, metrics: .small, eventDays: [])
        }
    }
}

/// Packs a week's events into lanes. Multi-day events become one bar across their days.
struct WeekLayout {
    struct Bar: Identifiable {
        let id: Int
        let event: CalEvent
        let startCol: Int
        let endCol: Int
        let lane: Int
        /// All-day or multi-day: drawn as a filled chip.
        var filled: Bool { event.isAllDay || endCol > startCol }
    }

    let days: [Date]
    let bars: [Bar]
    /// Events per column that didn't fit.
    let hidden: [Int: Int]

    init(weekStart: Date, events: [CalEvent], lanes: Int) {
        let cal = Calendar.current
        days = (0..<7).map { cal.date(byAdding: .day, value: $0, to: weekStart) ?? weekStart }
        let weekEnd = cal.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart

        func col(_ d: Date) -> Int { cal.dateComponents([.day], from: weekStart, to: d).day ?? 0 }

        var items: [(event: CalEvent, start: Int, end: Int)] = []
        for e in events {
            let first = cal.startOfDay(for: e.start)
            let last = cal.startOfDay(for: max(e.start, e.end.addingTimeInterval(-1)))
            guard last >= weekStart, first < weekEnd else { continue }
            items.append((e, max(0, col(first)), min(6, col(last))))
        }
        // Long bars first so they get the top lanes, then all-day, then by time.
        items.sort {
            if $0.start != $1.start { return $0.start < $1.start }
            if ($0.end - $0.start) != ($1.end - $1.start) { return ($0.end - $0.start) > ($1.end - $1.start) }
            if $0.event.isAllDay != $1.event.isAllDay { return $0.event.isAllDay }
            return $0.event.start < $1.event.start
        }

        var laneEnds = Array(repeating: -1, count: max(lanes, 0))
        var bars: [Bar] = []
        var hidden: [Int: Int] = [:]
        for (i, item) in items.enumerated() {
            if let lane = laneEnds.firstIndex(where: { $0 < item.start }) {
                bars.append(Bar(id: i, event: item.event, startCol: item.start, endCol: item.end, lane: lane))
                laneEnds[lane] = item.end
            } else {
                for c in item.start...item.end { hidden[c, default: 0] += 1 }
            }
        }
        self.bars = bars
        self.hidden = hidden
    }
}

/// Month or two-week calendar with events drawn inside the days.
struct EventCalendar: View {
    enum Span { case month, twoWeeks }

    let config: CalendarConfig
    let ctx: RenderContext
    let span: Span

    private var look: WidgetLook { ctx.look }
    private let numberHeight: CGFloat = 16
    private let chipHeight: CGFloat = 12
    private let chipGap: CGFloat = 1.5

    var body: some View {
        let cal = Calendar.current
        let weeks = weekStarts(cal)
        let gridEnd = cal.date(byAdding: .day, value: 7, to: weeks.last ?? ctx.now) ?? ctx.now
        let events = CalendarData.events(config, from: weeks.first ?? ctx.now, to: gridEnd)
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let ordered = Array(symbols[(cal.firstWeekday - 1)...] + symbols[..<(cal.firstWeekday - 1)])
        let weekendCols = Set((0..<7).filter { cal.isDateInWeekend(cal.date(byAdding: .day, value: $0, to: weeks.first ?? ctx.now) ?? ctx.now) })

        VStack(spacing: 0) {
            header
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(ordered[i])
                        .font(look.face == .hand ? AppFonts.hand(10, weight: 700) : .system(size: 9, weight: .bold))
                        .foregroundStyle(look.ink2.opacity(weekendCols.contains(i) ? 0.6 : 1))
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, span == .month ? 8 : 5)
            .padding(.bottom, 3)
            GeometryReader { g in
                let rowHeight = g.size.height / CGFloat(weeks.count)
                let lanes = max(1, Int((rowHeight - numberHeight + chipGap) / (chipHeight + chipGap)))
                VStack(spacing: 0) {
                    ForEach(weeks, id: \.self) { start in
                        weekRow(WeekLayout(weekStart: start, events: events, lanes: lanes), width: g.size.width, height: rowHeight, cal: cal)
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(ctx.now, format: .dateTime.month(.wide))
                .font(look.face.font(look.face == .serif ? (span == .month ? 24 : 19) : (span == .month ? 18 : 14)))
                .foregroundStyle(look.ink)
            Text(ctx.now, format: .dateTime.year())
                .font(.system(size: span == .month ? 12 : 10, weight: .semibold))
                .foregroundStyle(look.ink2)
            Spacer(minLength: 4)
            if !CalendarData.hasAccess {
                Text("Allow access in ScreenBee to see events")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(look.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private func weekStarts(_ cal: Calendar) -> [Date] {
        func startOfWeek(_ d: Date) -> Date {
            let day = cal.startOfDay(for: d)
            let back = (cal.component(.weekday, from: day) - cal.firstWeekday + 7) % 7
            return cal.date(byAdding: .day, value: -back, to: day) ?? day
        }
        switch span {
        case .twoWeeks:
            let first = startOfWeek(ctx.now)
            return [first, cal.date(byAdding: .day, value: 7, to: first) ?? first]
        case .month:
            guard let month = cal.dateInterval(of: .month, for: ctx.now) else { return [startOfWeek(ctx.now)] }
            var out: [Date] = []
            var w = startOfWeek(month.start)
            while w < month.end {
                out.append(w)
                w = cal.date(byAdding: .day, value: 7, to: w) ?? month.end
            }
            return out
        }
    }

    private func weekRow(_ week: WeekLayout, width: CGFloat, height: CGFloat, cal: Calendar) -> some View {
        let colW = width / 7
        return ZStack(alignment: .topLeading) {
            ForEach(0..<7, id: \.self) { c in
                dayCell(week.days[c], hidden: week.hidden[c] ?? 0, cal: cal)
                    .frame(width: colW, height: height, alignment: .top)
                    .offset(x: CGFloat(c) * colW)
            }
            ForEach(week.bars) { bar in
                chip(bar, width: CGFloat(bar.endCol - bar.startCol + 1) * colW - 3)
                    .offset(x: CGFloat(bar.startCol) * colW + 1.5,
                            y: numberHeight + CGFloat(bar.lane) * (chipHeight + chipGap))
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
    }

    private func dayCell(_ day: Date, hidden: Int, cal: Calendar) -> some View {
        let isToday = cal.isDate(day, inSameDayAs: ctx.now)
        let inSpan = span == .twoWeeks || cal.isDate(day, equalTo: ctx.now, toGranularity: .month)
        let weekend = cal.isDateInWeekend(day)
        return ZStack(alignment: .top) {
            if isToday {
                Group {
                    if look.sketch {
                        SketchRect(radius: 7, wobble: 1, seed: 17).stroke(look.ink.opacity(0.55), lineWidth: 1.2)
                    } else {
                        RoundedRectangle(cornerRadius: 7, style: .continuous).fill(look.ink.opacity(0.06))
                    }
                }
                .padding(1)
            }
            HStack(spacing: 1) {
                Text(day, format: .dateTime.day())
                    .font(look.face == .hand ? AppFonts.hand(11.5, weight: isToday ? 750 : 600)
                          : .system(size: 11, weight: isToday ? .bold : .semibold, design: .rounded))
                    .foregroundStyle(isToday ? look.onDisc : (weekend ? look.ink2 : look.ink))
                    .frame(width: 16, height: 16)
                    .background { if isToday { SketchCircle(seed: 5).fill(look.disc).frame(width: 18, height: 18) } }
                    .widgetAccentable(isToday)
                if hidden > 0 {
                    Text("+\(hidden)")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(look.ink2)
                }
            }
        }
        .opacity(inSpan ? 1 : 0.35)
    }

    /// Width is passed in so the title is truncated inside the chip.
    /// Widgets don't reliably clip overflowing text, so nothing here may draw outside `width`.
    @ViewBuilder private func chip(_ bar: WeekLayout.Bar, width: CGFloat) -> some View {
        let barWidth: CGFloat = 2
        let gap: CGFloat = 2.5
        HStack(spacing: gap) {
            RoundedRectangle(cornerRadius: 1).fill(bar.event.color).frame(width: barWidth, height: chipHeight - 2)
            Text(bar.event.title)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(look.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .allowsTightening(true)
                .frame(width: max(0, width - barWidth - gap - 3), alignment: .leading)
        }
        .frame(width: width, height: chipHeight, alignment: .leading)
        .background {
            if bar.filled {
                if look.sketch {
                    SketchRect(radius: 3, wobble: 0.6, seed: 23).fill(bar.event.color.opacity(0.25))
                } else {
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(bar.event.color.opacity(0.22))
                }
            }
        }
        .clipShape(.rect(cornerRadius: 3, style: .continuous))
        .accessibilityLabel(bar.event.title)
    }
}

/// Month grid using the locale's first weekday; today gets an accent disc.
struct MonthGrid: View {
    struct Metrics {
        let month: CGFloat, year: CGFloat, weekday: CGFloat, day: CGFloat, row: CGFloat, disc: CGFloat, headerGap: CGFloat
        static let small = Metrics(month: 18, year: 10, weekday: 9, day: 10.3, row: 16.4, disc: 17, headerGap: 6)
        static let large = Metrics(month: 22, year: 12, weekday: 11, day: 15, row: 27, disc: 25, headerGap: 10)
    }

    let now: Date
    let look: WidgetLook
    let metrics: Metrics
    let eventDays: Set<Int>

    var body: some View {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .month, for: now)?.start ?? now
        let count = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        let lead = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        let today = cal.component(.day, from: now)
        let rows = (lead + count + 6) / 7
        // Tighten a six-week month.
        let row = rows > 5 ? metrics.row * 0.9 : metrics.row
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let ordered = Array(symbols[(cal.firstWeekday - 1)...] + symbols[..<(cal.firstWeekday - 1)])

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(now, format: .dateTime.month(.wide))
                    .font(look.face.font(look.face == .serif ? metrics.month * 1.25 : metrics.month))
                    .foregroundStyle(look.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text(now, format: .dateTime.year())
                    .font(.system(size: metrics.year, weight: .semibold))
                    .foregroundStyle(look.ink2)
            }
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(ordered[i])
                        .font(look.face == .hand ? AppFonts.hand(metrics.weekday + 1, weight: 700) : .system(size: metrics.weekday, weight: .bold))
                        .foregroundStyle(look.ink2)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, metrics.headerGap)
            .padding(.bottom, 2)
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { c in
                        let n = r * 7 + c - lead + 1
                        cell(n >= 1 && n <= count ? n : nil, today: today)
                            .frame(maxWidth: .infinity)
                            .frame(height: row)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(now.formatted(date: .complete, time: .omitted))
    }

    @ViewBuilder private func cell(_ day: Int?, today: Int) -> some View {
        if let day {
            ZStack {
                if day == today {
                    SketchCircle(seed: 5).fill(look.disc).frame(width: metrics.disc, height: metrics.disc)
                }
                Text("\(day)")
                    .font(look.face == .hand ? AppFonts.hand(metrics.day + 0.5, weight: day == today ? 750 : 550)
                          : .system(size: metrics.day, weight: day == today ? .bold : .medium))
                    .foregroundStyle(day == today ? look.onDisc : look.ink)
                    .opacity(day < today ? 0.4 : 1)
                    .widgetAccentable(day == today)
                if eventDays.contains(day) && day != today {
                    Circle().fill(look.accentInk).frame(width: 4, height: 4).offset(y: metrics.day * 0.85)
                }
            }
        } else {
            Color.clear
        }
    }
}

struct CalendarEditor: View {
    @Binding var config: CalendarConfig
    @State private var status = EKEventStore.authorizationStatus(for: .event)
    @State private var calendars: [(id: String, title: String, color: Color, source: String)] = []

    var body: some View {
        Group {
            FormSection("Events", footer: "The month grid works without access. Events are read on this phone only, nothing is uploaded.") {
                switch status {
                case .fullAccess:
                    FormRow("Calendar access") {
                        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                case .notDetermined:
                    FormButtonRow(title: "Allow calendar access", systemImage: "calendar.badge.plus") {
                        Task {
                            _ = await CalendarData.requestAccess()
                            refresh()
                        }
                    }
                default:
                    Text("ScreenBee can’t read your calendars. Turn on Full Access in Settings › Apps › ScreenBee › Calendars.")
                        .appFont(14)
                        .foregroundStyle(Palette.ink2)
                        .padding(14)
                }
            }

            if status == .fullAccess {
                FormSection("Calendars") {
                    ForEach(calendars, id: \.id) { c in
                        Toggle(isOn: binding(for: c.id)) {
                            HStack(spacing: 10) {
                                Circle().fill(c.color).frame(width: 12, height: 12)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(c.title).appFont(16).foregroundStyle(Palette.ink)
                                    Text(c.source).appFont(12).foregroundStyle(Palette.ink2)
                                }
                            }
                        }
                        .tint(Palette.honey)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 50)
                    }
                }
                FormSection {
                    FormToggleRow("Show all-day events", isOn: $config.showAllDay)
                }
            }
        }
        .onAppear(perform: refresh)
    }

    private func refresh() {
        status = EKEventStore.authorizationStatus(for: .event)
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
