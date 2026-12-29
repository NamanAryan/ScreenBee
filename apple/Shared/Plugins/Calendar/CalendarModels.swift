import Foundation
import SwiftUI

// MARK: - Widget setup

struct CalendarConfig: Codable, Hashable, Sendable {
    /// Phone calendar identifiers to show. Empty = all calendars, ["none"] = no phone calendars.
    var calendarIDs: [String] = []
    var showAllDay = true
    /// Events kept only in ScreenBee.
    var showLocal = true
    /// How the month grid looks. Saved per setup.
    var grid = CalendarGridStyle()

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        calendarIDs = (try? c.decode([String].self, forKey: .calendarIDs)) ?? []
        showAllDay = (try? c.decode(Bool.self, forKey: .showAllDay)) ?? true
        showLocal = (try? c.decode(Bool.self, forKey: .showLocal)) ?? true
        grid = (try? c.decode(CalendarGridStyle.self, forKey: .grid)) ?? CalendarGridStyle()
    }

    /// Phone calendars this setup shows: nil = all, empty = none.
    var phoneCalendarFilter: [String]? {
        if calendarIDs.isEmpty { return nil }
        return calendarIDs.filter { $0 != "none" }
    }
}

/// Month grid appearance. Opacity values only change drawing, never geometry.
struct CalendarGridStyle: Codable, Hashable, Sendable {
    enum Lines: String, Codable, CaseIterable, Identifiable, Sendable {
        case full, weeks, none
        var id: String { rawValue }
        var label: String {
            switch self {
            case .full: "Full grid"
            case .weeks: "Week dividers"
            case .none: "None"
            }
        }
    }

    enum Weight: String, Codable, CaseIterable, Identifiable, Sendable {
        case fine, regular, bold
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
        var points: CGFloat {
            switch self {
            case .fine: 0.5
            case .regular: 1
            case .bold: 1.75
            }
        }
    }

    enum Spacing: String, Codable, CaseIterable, Identifiable, Sendable {
        case compact, standard, roomy
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
    }

    enum Events: String, Codable, CaseIterable, Identifiable, Sendable {
        case chips, bars, dots
        var id: String { rawValue }
        var label: String {
            switch self {
            case .chips: "Chips"
            case .bars: "Bars"
            case .dots: "Dots"
            }
        }
    }

    static let defaultOpacity = 0.25
    /// Week dividers start a little stronger than column lines.
    static let horizontalBoost = 1.4

    var lines: Lines = .full
    var opacity: Double = CalendarGridStyle.defaultOpacity
    var horizontalOpacity: Double = min(1, CalendarGridStyle.defaultOpacity * CalendarGridStyle.horizontalBoost)
    var verticalOpacity: Double = CalendarGridStyle.defaultOpacity
    var weight: Weight = .regular
    var spacing: Spacing = .standard
    var events: Events = .chips
    var chipOpacity: Double = 0.24
    var border = true
    var borderWeight: Weight = .regular
    var backgroundOpacity: Double = 1

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CalendarGridStyle()
        func v<T: Decodable>(_ k: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: k)) ?? fallback }
        lines = v(.lines, d.lines)
        opacity = v(.opacity, d.opacity).clamped
        horizontalOpacity = v(.horizontalOpacity, min(1, opacity * Self.horizontalBoost)).clamped
        verticalOpacity = v(.verticalOpacity, opacity).clamped
        weight = v(.weight, d.weight)
        spacing = v(.spacing, d.spacing)
        events = v(.events, d.events)
        chipOpacity = v(.chipOpacity, d.chipOpacity).clamped
        border = v(.border, d.border)
        borderWeight = v(.borderWeight, d.borderWeight)
        backgroundOpacity = v(.backgroundOpacity, d.backgroundOpacity).clamped
    }

    /// The main opacity slider moves both line directions together.
    mutating func setOpacity(_ value: Double) {
        opacity = value.clamped
        horizontalOpacity = min(1, opacity * Self.horizontalBoost)
        verticalOpacity = opacity
    }

    var isDefault: Bool { self == CalendarGridStyle() }
}

private extension Double {
    var clamped: Double { Swift.min(1, Swift.max(0, self)) }
}

// MARK: - Events

/// One occurrence of an event, from either source, ready to draw.
struct CalEvent: Hashable, Identifiable, Sendable {
    enum Source: Hashable, Sendable {
        case local(UUID)
        /// Phone calendar event: `eventIdentifier` + calendar.
        case phone(eventID: String, calendarID: String)
    }

    /// Stable per occurrence: source id + start time.
    let id: String
    let source: Source
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let color: Color
    var location: String = ""
    var calendarTitle: String = ""
    var isEditable = true
    var isRecurring = false

    var isLocal: Bool { if case .local = source { true } else { false } }

    static func occurrenceID(_ base: String, start: Date) -> String {
        "\(base)|\(Int(start.timeIntervalSince1970))"
    }

    /// Days the event covers, start of day each. An all-day event's end is exclusive.
    func days(_ cal: Calendar) -> (first: Date, last: Date) {
        let first = cal.startOfDay(for: start)
        let last = cal.startOfDay(for: max(start, end.addingTimeInterval(-1)))
        return (first, max(first, last))
    }
}

/// How often an event repeats.
enum RepeatRule: String, Codable, CaseIterable, Identifiable, Sendable {
    case never, daily, weekly, biweekly, monthly, yearly
    var id: String { rawValue }
    var label: String {
        switch self {
        case .never: "Never"
        case .daily: "Every day"
        case .weekly: "Every week"
        case .biweekly: "Every 2 weeks"
        case .monthly: "Every month"
        case .yearly: "Every year"
        }
    }

    var step: (component: Calendar.Component, value: Int)? {
        switch self {
        case .never: nil
        case .daily: (.day, 1)
        case .weekly: (.day, 7)
        case .biweekly: (.day, 14)
        case .monthly: (.month, 1)
        case .yearly: (.year, 1)
        }
    }
}

/// Alert offsets offered in the editor, in minutes before the start.
enum AlertOption: Int, CaseIterable, Identifiable, Sendable {
    case atTime = 0, five = 5, ten = 10, fifteen = 15, thirty = 30, hour = 60, twoHours = 120, day = 1440, week = 10080
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .atTime: "At time of event"
        case .five: "5 minutes before"
        case .ten: "10 minutes before"
        case .fifteen: "15 minutes before"
        case .thirty: "30 minutes before"
        case .hour: "1 hour before"
        case .twoHours: "2 hours before"
        case .day: "1 day before"
        case .week: "1 week before"
        }
    }
    static func label(_ minutes: Int) -> String {
        AlertOption(rawValue: minutes)?.label ?? "\(minutes) minutes before"
    }
}

/// An event kept only in ScreenBee, in the App Group so the widget can read it.
struct LocalEvent: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var title = ""
    var start = Date.now
    /// Exclusive for all-day events (midnight after the last day).
    var end = Date.now.addingTimeInterval(3600)
    var isAllDay = false
    var location = ""
    var notes = ""
    var repeatRule: RepeatRule = .never
    /// Last day a repeating event may start on.
    var repeatUntil: Date?
    /// Minutes before start.
    var alerts: [Int] = []
    /// Start times of skipped occurrences.
    var exceptions: [Date] = []
    var createdAt = Date.now
    var updatedAt = Date.now

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = LocalEvent()
        func v<T: Decodable>(_ k: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: k)) ?? fallback }
        id = try c.decode(UUID.self, forKey: .id)
        title = v(.title, "")
        start = try c.decode(Date.self, forKey: .start)
        end = v(.end, start)
        isAllDay = v(.isAllDay, false)
        location = v(.location, "")
        notes = v(.notes, "")
        repeatRule = v(.repeatRule, RepeatRule.never)
        repeatUntil = try? c.decode(Date.self, forKey: .repeatUntil)
        alerts = v(.alerts, [Int]())
        exceptions = v(.exceptions, [Date]())
        createdAt = v(.createdAt, d.createdAt)
        updatedAt = v(.updatedAt, d.updatedAt)
    }

    /// Start times of occurrences that overlap `[from, to)`.
    func occurrenceStarts(from: Date, to: Date, calendar cal: Calendar = .current) -> [Date] {
        let length = end.timeIntervalSince(start)
        guard let step = repeatRule.step else {
            return (start < to && max(end, start.addingTimeInterval(1)) > from) ? [start] : []
        }
        let lastStart = repeatUntil.map { cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: $0)) ?? $0 }
        let skipped = Set(exceptions.map { Int($0.timeIntervalSince1970) })
        var out: [Date] = []
        // Jump close to `from` for daily/weekly series instead of walking from the first start.
        var n = 0
        if step.component == .day, from > start {
            n = max(0, Int(from.timeIntervalSince(start).rounded(.down) / (Double(step.value) * 86_400)) - 2)
        }
        while n < 20_000 {
            guard let s = cal.date(byAdding: step.component, value: step.value * n, to: start) else { break }
            n += 1
            if s >= to { break }
            if let lastStart, s >= lastStart { break }
            if skipped.contains(Int(s.timeIntervalSince1970)) { continue }
            let e = occurrenceEnd(start: s, length: length, cal: cal)
            if max(e, s.addingTimeInterval(1)) > from { out.append(s) }
        }
        return out
    }

    /// All-day occurrences keep whole days across DST changes.
    func occurrenceEnd(start s: Date, length: TimeInterval? = nil, cal: Calendar = .current) -> Date {
        if isAllDay {
            let days = cal.dateComponents([.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: end)).day ?? 1
            return cal.date(byAdding: .day, value: max(1, days), to: cal.startOfDay(for: s)) ?? s
        }
        return s.addingTimeInterval(length ?? end.timeIntervalSince(start))
    }

    func occurrences(from: Date, to: Date, color: Color, calendar cal: Calendar = .current) -> [CalEvent] {
        occurrenceStarts(from: from, to: to, calendar: cal).map { s in
            CalEvent(id: CalEvent.occurrenceID("local:\(id.uuidString)", start: s), source: .local(id),
                     title: title, start: s, end: occurrenceEnd(start: s, cal: cal), isAllDay: isAllDay, color: color,
                     location: location, calendarTitle: "ScreenBee", isEditable: true, isRecurring: repeatRule != .never)
        }
    }
}

/// Reads/writes ScreenBee-only events as one JSON file in the App Group.
struct LocalEventStore: Sendable {
    let url: URL

    static var shared: LocalEventStore { LocalEventStore(url: AppGroup.containerURL.appending(path: "events.json")) }

    private struct FileFormat: Codable {
        var version = 1
        var events: [LocalEvent]
    }

    private struct ReadFormat: Decodable {
        let events: LenientArray<LocalEvent>
    }

    func load() -> [LocalEvent] {
        guard let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(ReadFormat.self, from: data) else { return [] }
        return file.events.values
    }

    func save(_ events: [LocalEvent]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(FileFormat(events: events)).write(to: url, options: .atomic)
    }

    func upsert(_ event: LocalEvent) throws {
        var all = load()
        var e = event
        e.updatedAt = .now
        if let i = all.firstIndex(where: { $0.id == e.id }) { all[i] = e } else { all.append(e) }
        try save(all)
    }

    func delete(_ id: UUID) throws {
        try save(load().filter { $0.id != id })
    }
}

/// Where new events go: ScreenBee only, or a phone calendar. Shared with the widget.
enum EventDestination: Hashable, Sendable {
    case local
    case phone(String)

    private static let key = "calendar.saveTo"

    static var saved: EventDestination {
        get {
            let raw = AppGroup.defaults.string(forKey: key) ?? "local"
            return raw == "local" ? .local : .phone(raw)
        }
        set {
            switch newValue {
            case .local: AppGroup.defaults.set("local", forKey: key)
            case .phone(let id): AppGroup.defaults.set(id, forKey: key)
            }
        }
    }
}

/// Day keys in links: yyyy-MM-dd in the phone's calendar.
enum DayKey {
    static func string(_ date: Date, _ cal: Calendar = .current) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(_ s: String, _ cal: Calendar = .current) -> Date? {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
}

extension DeepLink {
    /// Opens the in-app calendar for this setup, optionally at a day, an event or that day's agenda.
    static func calendar(_ id: UUID, day: Date? = nil, event: String? = nil, agenda: Bool = false) -> URL {
        var c = URLComponents()
        c.scheme = scheme
        c.host = "calendar"
        c.path = "/" + id.uuidString
        var items: [URLQueryItem] = []
        if let day { items.append(URLQueryItem(name: "day", value: DayKey.string(day))) }
        if let event { items.append(URLQueryItem(name: "event", value: event)) }
        if agenda { items.append(URLQueryItem(name: "agenda", value: "1")) }
        c.queryItems = items.isEmpty ? nil : items
        return c.url ?? URL(string: "\(scheme)://calendar/\(id.uuidString)")!
    }
}
