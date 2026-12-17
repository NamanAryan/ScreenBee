import AppIntents
import SwiftUI
import WidgetKit

/// When and in what order a rotating widget (photos, quotes) changes.
struct Rotation: Codable, Hashable, Sendable {
    enum Mode: String, Codable, CaseIterable, Identifiable, Sendable {
        case interval, random, daily, manual
        var id: String { rawValue }
        var title: String {
            switch self {
            case .interval: "On a timer"
            case .random: "At random times"
            case .daily: "Once a day"
            case .manual: "Only when I tap →"
            }
        }
        var subtitle: String {
            switch self {
            case .interval: "Changes every set amount of time"
            case .random: "Changes at unpredictable moments"
            case .daily: "Changes at the same time each day"
            case .manual: "Stays put until you tap →"
            }
        }
    }

    enum Order: String, Codable, CaseIterable, Identifiable, Sendable {
        case inOrder, shuffled, random
        var id: String { rawValue }
        var title: String {
            switch self {
            case .inOrder: "In order"
            case .shuffled: "Shuffle"
            case .random: "Fully random"
            }
        }
        var subtitle: String {
            switch self {
            case .inOrder: "One after another, as you added them"
            case .shuffled: "Mixed up, each one once before repeating"
            case .random: "Any one each time, can repeat"
            }
        }
    }

    static let intervalChoices = [5, 10, 15, 30, 60, 120, 180, 360, 720, 1440]

    var mode: Mode = .interval
    var minutes = 60
    var randomMin = 15
    var randomMax = 120
    /// Minutes after local midnight.
    var dailyMinute = 8 * 60
    var order: Order = .inOrder

    init() {}

    private enum CodingKeys: String, CodingKey {
        case mode, minutes, randomMin, randomMax, dailyMinute, order
        case shuffled  // older builds
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = (try? c.decode(Mode.self, forKey: .mode)) ?? .interval
        minutes = (try? c.decode(Int.self, forKey: .minutes)) ?? 60
        randomMin = (try? c.decode(Int.self, forKey: .randomMin)) ?? 15
        randomMax = (try? c.decode(Int.self, forKey: .randomMax)) ?? 120
        dailyMinute = (try? c.decode(Int.self, forKey: .dailyMinute)) ?? 8 * 60
        if let o = try? c.decode(Order.self, forKey: .order) {
            order = o
        } else {
            order = ((try? c.decode(Bool.self, forKey: .shuffled)) ?? false) ? .shuffled : .inOrder
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(mode, forKey: .mode)
        try c.encode(minutes, forKey: .minutes)
        try c.encode(randomMin, forKey: .randomMin)
        try c.encode(randomMax, forKey: .randomMax)
        try c.encode(dailyMinute, forKey: .dailyMinute)
        try c.encode(order, forKey: .order)
    }

    static func label(_ minutes: Int) -> String {
        switch minutes {
        case ..<60: "\(minutes) min"
        case 60: "1 hour"
        case 1440: "1 day"
        default: "\(minutes / 60) hours"
        }
    }
}

enum Rotator {
    /// Which item to show now.
    static func index(count: Int, rotation: Rotation, setupID: UUID, now: Date) -> Int {
        guard count > 0 else { return 0 }
        let s = step(rotation, setupID: setupID, now: now) &+ ItemOffset.get(setupID)
        switch rotation.order {
        case .inOrder:
            return mod(s, count)
        case .shuffled:
            // A fresh shuffle each full cycle, so the order doesn't feel fixed.
            let cycle = floorDiv(s, count)
            return permutation(count: count, seed: seed(setupID) ^ mix(UInt64(bitPattern: Int64(cycle))))[mod(s, count)]
        case .random:
            let pick = randomPick(s, count: count, setupID: setupID)
            if count > 1 && pick == randomPick(s &- 1, count: count, setupID: setupID) { return (pick + 1) % count }
            return pick
        }
    }

    static func refreshDates(_ rotation: Rotation, count: Int, now: Date, setupID: UUID, maxEntries: Int = 12) -> [Date] {
        let day = now.addingTimeInterval(86_400)
        guard count > 1, rotation.mode != .manual else { return [now, day] }
        let upcoming = changeDates(rotation, setupID: setupID, after: now, limit: maxEntries - 1)
        return [now] + (upcoming.isEmpty ? [day] : upcoming)
    }

    // MARK: - Steps

    /// Count of automatic changes up to `now` (monotonic).
    static func step(_ r: Rotation, setupID: UUID, now: Date) -> Int {
        switch r.mode {
        case .interval:
            return Int(now.timeIntervalSince1970 / Double(max(r.minutes, 1) * 60))
        case .daily:
            return localDay(now.addingTimeInterval(-Double(r.dailyMinute * 60)))
        case .random:
            let d = localDay(now)
            let passed = randomSchedule(r, setupID: setupID, day: d).filter { $0 <= now }.count
            return d &* 1000 &+ passed
        case .manual:
            return 0
        }
    }

    static func changeDates(_ r: Rotation, setupID: UUID, after now: Date, limit: Int) -> [Date] {
        switch r.mode {
        case .interval:
            let len = Double(max(r.minutes, 1) * 60)
            let next = (floor(now.timeIntervalSince1970 / len) + 1) * len
            return (0..<limit).map { Date(timeIntervalSince1970: next + Double($0) * len) }
        case .daily:
            let cal = Calendar.current
            let today = cal.startOfDay(for: now).addingTimeInterval(Double(r.dailyMinute * 60))
            let next = today > now ? today : (cal.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400))
            return [next]
        case .random:
            let d = localDay(now)
            let times = (randomSchedule(r, setupID: setupID, day: d) + randomSchedule(r, setupID: setupID, day: d + 1)).filter { $0 > now }
            return Array(times.prefix(limit))
        case .manual:
            return []
        }
    }

    /// Same random change times every time for a given setup and day.
    static func randomSchedule(_ r: Rotation, setupID: UUID, day: Int) -> [Date] {
        let lo = max(5, min(r.randomMin, r.randomMax)), hi = max(lo, max(r.randomMin, r.randomMax))
        var gen = SeededGenerator(state: seed(setupID) ^ mix(UInt64(bitPattern: Int64(day))))
        let start = dayStart(day)
        let end = start.addingTimeInterval(86_400)
        var t = start
        var out: [Date] = []
        while true {
            t = t.addingTimeInterval(Double(Int.random(in: lo...hi, using: &gen) * 60))
            if t >= end { break }
            out.append(t)
        }
        return out
    }

    // MARK: - Helpers

    private static func randomPick(_ s: Int, count: Int, setupID: UUID) -> Int {
        Int(mix(seed(setupID) ^ UInt64(bitPattern: Int64(s))) % UInt64(count))
    }

    static func permutation(count: Int, seed: UInt64) -> [Int] {
        var gen = SeededGenerator(state: seed)
        return Array(0..<count).shuffled(using: &gen)
    }

    static func seed(_ id: UUID) -> UInt64 {
        var u = id.uuid
        return withUnsafeBytes(of: &u) { bytes in
            bytes.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        }
    }

    static func mix(_ x: UInt64) -> UInt64 {
        var g = SeededGenerator(state: x)
        return g.next()
    }

    private static func localDay(_ date: Date) -> Int {
        let offset = Double(TimeZone.current.secondsFromGMT(for: date))
        return Int(floor((date.timeIntervalSince1970 + offset) / 86_400))
    }

    private static func dayStart(_ day: Int) -> Date {
        let utc = Date(timeIntervalSince1970: Double(day) * 86_400)
        return utc.addingTimeInterval(-Double(TimeZone.current.secondsFromGMT(for: utc)))
    }

    private static func mod(_ a: Int, _ n: Int) -> Int { ((a % n) + n) % n }
    private static func floorDiv(_ a: Int, _ n: Int) -> Int { a >= 0 ? a / n : -((-a + n - 1) / n) }
}

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// "Next" taps per setup, stored in the shared defaults.
enum ItemOffset {
    private static func key(_ id: UUID) -> String { "offset.\(id.uuidString)" }
    static func get(_ id: UUID) -> Int { AppGroup.defaults.integer(forKey: key(id)) }
    static func bump(_ id: UUID) { AppGroup.defaults.set(get(id) &+ 1, forKey: key(id)) }
}

/// Tap-to-show controls: remembers when a widget was tapped.
enum ControlsReveal {
    static let duration: TimeInterval = 6
    private static func key(_ id: UUID) -> String { "reveal.\(id.uuidString)" }

    static func mark(_ id: UUID) { AppGroup.defaults.set(Date.now.timeIntervalSince1970, forKey: key(id)) }

    static func isVisible(_ id: UUID, at date: Date) -> Bool {
        let t = AppGroup.defaults.double(forKey: key(id))
        guard t > 0 else { return false }
        let shown = Date(timeIntervalSince1970: t)
        return date >= shown.addingTimeInterval(-1) && date < shown.addingTimeInterval(duration)
    }

    /// When the controls should disappear, if they're showing.
    static func hideDate(_ id: UUID, now: Date) -> Date? {
        let t = AppGroup.defaults.double(forKey: key(id))
        guard t > 0 else { return nil }
        let hide = Date(timeIntervalSince1970: t + duration)
        return hide > now ? hide : nil
    }
}

/// Runs when you tap → on a widget.
struct NextItemIntent: AppIntent {
    static let title: LocalizedStringResource = "Show next"
    static let isDiscoverable = false

    @Parameter(title: "Setup")
    var setupID: String

    init() {}

    init(setupID: UUID) {
        self.setupID = setupID.uuidString
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: setupID) {
            ItemOffset.bump(id)
            ControlsReveal.mark(id)  // keep → visible for more taps
        }
        return .result()
    }
}

/// Runs when you tap a photo widget: shows → for a few seconds.
struct RevealControlsIntent: AppIntent {
    static let title: LocalizedStringResource = "Show controls"
    static let isDiscoverable = false

    @Parameter(title: "Setup")
    var setupID: String

    init() {}

    init(setupID: UUID) {
        self.setupID = setupID.uuidString
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: setupID) { ControlsReveal.mark(id) }
        return .result()
    }
}

/// Small, quiet "next" control for rotating widgets.
struct NextButton: View {
    let setupID: UUID
    var foreground: Color
    var fill: Color
    var size: CGFloat = 22
    /// Hand-drawn: wobbly circle with an ink outline.
    var sketch = false
    var ink: Color = .primary
    var intent: Kind = .next

    enum Kind { case next, randomQuote }

    var body: some View {
        switch intent {
        case .next: Button(intent: NextItemIntent(setupID: setupID)) { label }.buttonStyle(.plain).accessibilityLabel("Show next")
        case .randomQuote: Button(intent: NewRandomQuoteIntent(setupID: setupID)) { label }.buttonStyle(.plain).accessibilityLabel("New random quote")
        }
    }

    private var label: some View {
            Image(systemName: "arrow.forward")
                .font(.system(size: size * 0.45, weight: .bold))
                .foregroundStyle(foreground)
                .frame(width: size, height: size)
                .background {
                    if sketch {
                        SketchCircle(seed: 4).fill(fill).overlay(SketchCircle(seed: 4).stroke(ink.opacity(0.8), lineWidth: 1.3))
                    } else {
                        Circle().fill(fill)
                    }
                }
    }
}

/// Detailed "when / order" settings, shared by photos and quotes.
struct RotationEditor: View {
    @Binding var rotation: Rotation
    var items = "photos"

    var body: some View {
        FormSection("Changes") {
            ForEach(Rotation.Mode.allCases) { mode in
                OptionRow(title: mode.title, subtitle: mode.subtitle, selected: rotation.mode == mode) {
                    rotation.mode = mode
                }
            }
        }

        switch rotation.mode {
        case .interval:
            FormSection(footer: "The \(items) change on their own; → still works any time.") {
                FormRow("Every") { minutesPicker("Every", $rotation.minutes, Rotation.intervalChoices) }
            }
        case .random:
            FormSection(footer: "Each change waits a random time within this range.") {
                FormRow("At least") { minutesPicker("At least", $rotation.randomMin, Rotation.intervalChoices.filter { $0 <= 720 }) }
                FormRow("At most") { minutesPicker("At most", $rotation.randomMax, Rotation.intervalChoices.filter { $0 >= 10 }) }
            }
            .onChange(of: rotation.randomMin) { _, v in if rotation.randomMax < v { rotation.randomMax = v } }
            .onChange(of: rotation.randomMax) { _, v in if rotation.randomMin > v { rotation.randomMin = v } }
        case .daily:
            FormSection(footer: "A new one each day at this time.") {
                FormRow("Time") {
                    DatePicker("Time", selection: dailyTime, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .tint(Palette.actionText)
                }
            }
        case .manual:
            EmptyView()
        }

        FormSection("Order") {
            ForEach(Rotation.Order.allCases) { order in
                OptionRow(title: order.title, subtitle: order.subtitle, selected: rotation.order == order) {
                    rotation.order = order
                }
            }
        }
    }

    private func minutesPicker(_ label: String, _ value: Binding<Int>, _ choices: [Int]) -> some View {
        Picker(label, selection: value) {
            ForEach(choices, id: \.self) { Text(Rotation.label($0)).tag($0) }
        }
        .labelsHidden()
        .tint(Palette.actionText)
    }

    private var dailyTime: Binding<Date> {
        Binding(
            get: { Calendar.current.startOfDay(for: .now).addingTimeInterval(Double(rotation.dailyMinute * 60)) },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                rotation.dailyMinute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            }
        )
    }
}

/// A selectable row with a checkmark.
struct OptionRow: View {
    let title: String
    let subtitle: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).appFont(16).foregroundStyle(Palette.ink)
                    Text(subtitle).appFont(12.5, relativeTo: .caption).foregroundStyle(Palette.ink2)
                }
                Spacer(minLength: 8)
                if selected {
                    Image(systemName: "checkmark").appFont(15, .semibold).foregroundStyle(Palette.actionText)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
