import SwiftUI
import WidgetKit

struct CountdownConfig: Codable, Hashable, Sendable {
    /// Raw values are stored: never rename.
    enum Layout: String, Codable, CaseIterable, Identifiable, Sendable {
        case number, ring, page, journey
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
    }

    enum Unit: String, Codable, CaseIterable, Identifiable, Sendable {
        case days, weeks, months
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
    }

    enum Align: String, Codable, CaseIterable, Identifiable, Sendable {
        case leading, center
        var id: String { rawValue }
        var label: String { self == .leading ? "Left" : "Centre" }
    }

    var title = "Big day"
    var emoji = "🎉"
    var date = Calendar.current.date(byAdding: .day, value: 30, to: Calendar.current.startOfDay(for: .now)) ?? .now
    var layout: Layout = .number
    var unit: Unit = .days
    var align: Align = .leading
    /// Birthdays, anniversaries: after the day passes, count to next year's.
    var repeatYearly = false
    /// Replaces "days to go" when not empty.
    var label = ""
    /// Progress counts from here; nil = when the setup was made.
    var startDate: Date?
    var showHead = true
    var showDate = true
    var showProgress = true

    init() {}

    init(title: String, emoji: String, date: Date) {
        self.title = title
        self.emoji = emoji
        self.date = date
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = CountdownConfig()
        title = (try? c.decode(String.self, forKey: .title)) ?? d.title
        emoji = (try? c.decode(String.self, forKey: .emoji)) ?? d.emoji
        date = (try? c.decode(Date.self, forKey: .date)) ?? d.date
        showHead = (try? c.decode(Bool.self, forKey: .showHead)) ?? d.showHead
        // Earlier builds stored classic / centered / number, and no `align`.
        let raw = (try? c.decode(String.self, forKey: .layout)) ?? ""
        if let a = try? c.decode(Align.self, forKey: .align) {
            align = a
            layout = Layout(rawValue: raw) ?? .number
        } else {
            switch raw {
            case "centered": layout = .number; align = .center
            case "number": layout = .number; align = .center; showHead = false
            default: layout = Layout(rawValue: raw) ?? .number
            }
        }
        unit = (try? c.decode(Unit.self, forKey: .unit)) ?? d.unit
        repeatYearly = (try? c.decode(Bool.self, forKey: .repeatYearly)) ?? false
        label = (try? c.decode(String.self, forKey: .label)) ?? ""
        startDate = try? c.decodeIfPresent(Date.self, forKey: .startDate)
        showDate = (try? c.decode(Bool.self, forKey: .showDate)) ?? d.showDate
        showProgress = (try? c.decode(Bool.self, forKey: .showProgress)) ?? d.showProgress
    }
}

enum CountdownPlugin: WidgetPlugin {
    static let info = PluginInfo(
        kind: "countdown",
        title: "Countdown",
        blurb: "Days until, or since",
        detail: "See how many days until a date,\nor how long it’s been since.",
        symbol: "timer",
        families: [.systemSmall, .systemMedium, .systemLarge],
        defaultTheme: .honey
    )

    static var defaultConfig: CountdownConfig { CountdownConfig() }

    static var sampleSetup: Setup {
        let cal = Calendar.current
        let target = cal.date(byAdding: .day, value: 12, to: cal.startOfDay(for: .now)) ?? .now
        var s = setup(name: "Goa trip", config: CountdownConfig(title: "Goa trip", emoji: "✈️", date: target))
        s.createdAt = cal.date(byAdding: .day, value: -18, to: target) ?? .now
        return s
    }

    static func content(_ config: CountdownConfig, ctx: RenderContext) -> CountdownView {
        CountdownView(config: config, ctx: ctx)
    }

    static func editor(_ config: Binding<CountdownConfig>) -> CountdownEditor { CountdownEditor(config: config) }

    static func layoutEditor(_ config: Binding<CountdownConfig>) -> CountdownLayoutEditor { CountdownLayoutEditor(config: config) }

    static func summary(_ config: CountdownConfig) -> String? {
        config.date.formatted(.dateTime.day().month(.abbreviated).year()) + (config.repeatYearly ? " · yearly" : "")
    }

    static func isValid(_ config: CountdownConfig) -> Bool {
        !config.title.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// Redraw at local midnight.
    static func refreshDates(_ config: CountdownConfig, setupID: UUID, now: Date) -> [Date] {
        let cal = Calendar.current
        let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) ?? now.addingTimeInterval(3600)
        return [now, midnight]
    }

    static func days(from a: Date, to b: Date) -> Int {
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: a), to: cal.startOfDay(for: b)).day ?? 0
    }

    /// The date being counted to: for yearly ones, the next time it comes round (today counts).
    static func target(_ config: CountdownConfig, now: Date) -> Date {
        guard config.repeatYearly else { return config.date }
        let cal = Calendar.current
        let md = cal.dateComponents([.month, .day], from: config.date)
        let today = cal.startOfDay(for: now)
        return cal.nextDate(after: today.addingTimeInterval(-1), matching: md, matchingPolicy: .nextTimePreservingSmallerComponents) ?? config.date
    }

    /// Where progress starts: custom start, last year's date for yearly ones, else creation.
    static func start(_ config: CountdownConfig, created: Date, now: Date) -> Date {
        if let s = config.startDate { return s }
        if config.repeatYearly {
            return Calendar.current.date(byAdding: .year, value: -1, to: target(config, now: now)) ?? created
        }
        return created
    }

    /// Elapsed / total calendar days, clamped. Nil when there is no interval.
    static func progress(start: Date, target: Date, now: Date) -> Double? {
        let total = days(from: start, to: target)
        guard total > 0 else { return nil }
        return min(max(Double(days(from: start, to: now)) / Double(total), 0), 1)
    }

    /// Kept for older callers.
    static func progress(created: Date, target: Date, now: Date) -> Double? {
        progress(start: created, target: target, now: now)
    }
}

/// The number and words a countdown shows.
struct CountdownReading {
    let hero: String
    let unit: String
    let days: Int
    let target: Date
    let progress: Double?

    init(_ config: CountdownConfig, ctx: RenderContext) {
        let target = CountdownPlugin.target(config, now: ctx.now)
        let days = CountdownPlugin.days(from: ctx.now, to: target)
        self.target = target
        self.days = days
        progress = CountdownPlugin.progress(start: CountdownPlugin.start(config, created: ctx.createdAt, now: ctx.now), target: target, now: ctx.now)

        let n = abs(days)
        let ahead = days > 0
        func plural(_ k: Int, _ one: String, _ many: String) -> String { k == 1 ? one : many }
        var hero = "\(n)"
        var unit: String
        switch config.unit {
        case .weeks where n >= 7:
            let w = n / 7, r = n % 7
            hero = "\(w)"
            unit = plural(w, "week", "weeks") + (r > 0 ? " \(r)d" : "")
        case .months where n >= 31:
            let cal = Calendar.current
            let (a, b) = ahead ? (cal.startOfDay(for: ctx.now), target) : (target, cal.startOfDay(for: ctx.now))
            let c = cal.dateComponents([.month, .day], from: a, to: b)
            let m = c.month ?? 0, d = c.day ?? 0
            hero = "\(m)"
            unit = plural(m, "month", "months") + (d > 0 ? " \(d)d" : "")
        default:
            unit = plural(n, "day", "days")
        }
        unit += ahead ? " to go" : " since"
        if days == 0 {
            hero = String(localized: "Today")
            unit = String(localized: "It’s here!")
        }
        let custom = config.label.trimmingCharacters(in: .whitespaces)
        if !custom.isEmpty && days != 0 { unit = custom }
        self.hero = hero
        self.unit = unit
    }
}

struct CountdownView: View {
    let config: CountdownConfig
    let ctx: RenderContext

    private var look: WidgetLook { ctx.look }
    private var face: SetupStyle.Typeface { look.face }
    private var r: CountdownReading { CountdownReading(config, ctx: ctx) }
    private var family: WidgetFamily { ctx.family }
    private var centered: Bool { config.align == .center }
    private var seed: UInt64 { SketchSeed.of(ctx.setupID) }

    var body: some View {
        Group {
            switch config.layout {
            case .number: numberLayout
            case .ring: ringLayout
            case .page: pageLayout
            case .journey: journeyLayout
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(config.title), \(r.days == 0 ? "today" : "\(r.hero) \(r.unit)")")
    }

    // MARK: Shared pieces

    /// Words in the widget: hand font when the typeface is Hand, else SF.
    private func text(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        face == .hand ? AppFonts.hand(size, weight: weight == .bold ? 750 : 600) : .system(size: size, weight: weight)
    }

    private func shape(_ radius: CGFloat, _ s: UInt64) -> AnyShape {
        look.sketch ? AnyShape(SketchRect(radius: radius, wobble: 1.3, seed: s)) : AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    private var circle: AnyShape { look.sketch ? AnyShape(SketchCircle(wobble: 0.035, seed: seed)) : AnyShape(Circle()) }

    @ViewBuilder private var header: some View {
        if config.showHead {
            HStack(spacing: 7) {
                Text(config.emoji)
                    .font(.system(size: 12))
                    .frame(width: 22, height: 22)
                    .background(look.well, in: shape(7, seed &+ 1))
                Text(config.title)
                    .font(text(13))
                    .foregroundStyle(look.ink)
                    .lineLimit(1)
            }
        }
    }

    private func hero(_ base: CGFloat) -> some View {
        let size = (base * face.numberScale).rounded()
        let today = r.days == 0
        return Text(r.hero)
            .font(face.font(today ? size * 0.55 : size))
            .tracking(face == .hand ? 0 : -size * 0.035)
            .foregroundStyle(look.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .widgetAccentable()
    }

    private func unit(_ size: CGFloat) -> some View {
        Text(r.unit)
            .font(text(size))
            .foregroundStyle(look.ink2)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    /// Hero with its unit, plus a squiggle in the accent for the hand-drawn look.
    private func count(_ base: CGFloat, unitSize: CGFloat) -> some View {
        VStack(alignment: centered ? .center : .leading, spacing: 3) {
            hero(base)
            if look.sketch && r.days != 0 {
                Squiggle()
                    .stroke(look.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: min(base * 0.9, 90), height: 6)
                    .padding(.leading, centered ? 0 : 2)
            }
            unit(unitSize)
        }
    }

    private var dateLine: some View {
        Text(r.target, format: .dateTime.weekday(.wide).day().month(.wide))
            .font(text(family == .systemLarge ? 16 : 13))
            .foregroundStyle(look.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private func rule() -> some View {
        Group {
            if look.sketch {
                Squiggle().stroke(look.line, style: StrokeStyle(lineWidth: 1.6, lineCap: .round)).frame(height: 5)
            } else {
                DottedLine().stroke(look.line, style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1)
            }
        }
    }

    @ViewBuilder private func progressBar(_ height: CGFloat = 6, rider: Bool = false) -> some View {
        if let p = r.progress {
            GeometryReader { g in
                let w = g.size.width
                ZStack(alignment: .leading) {
                    shape(height / 2, seed &+ 3).fill(look.line)
                    shape(height / 2, seed &+ 4).fill(look.accent).frame(width: max(height, w * p))
                    if look.sketch {
                        shape(height / 2, seed &+ 3).stroke(look.ink.opacity(0.7), lineWidth: 1.2)
                    }
                    if rider {
                        // The emoji travels along the bar.
                        Text(config.emoji)
                            .font(.system(size: height * 2.4))
                            .position(x: min(max(w * p, height * 1.2), w - height * 1.2), y: height / 2 - height * 0.15)
                    }
                }
            }
            .frame(height: height)
        }
    }

    private var percent: some View {
        HStack {
            Text("Elapsed").font(text(12, .medium)).foregroundStyle(look.ink2)
            Spacer()
            if let p = r.progress {
                Text(p, format: .percent.precision(.fractionLength(0))).font(text(12)).foregroundStyle(look.ink)
            }
        }
    }

    private var stub: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(r.target, format: .dateTime.month(.abbreviated))
                .font(.system(size: 11, weight: .bold)).tracking(1).textCase(.uppercase)
                .foregroundStyle(look.ink2)
            Text(r.target, format: .dateTime.day())
                .font(face.font(face == .serif ? 48 : 40))
                .foregroundStyle(look.ink)
            Text(r.target, format: .dateTime.weekday(.wide))
                .font(text(13, .medium)).foregroundStyle(look.ink2)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(width: 84, alignment: .leading)
        .frame(maxHeight: .infinity)
    }

    private var divider: some View {
        Group {
            if look.sketch {
                Squiggle().stroke(look.line, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .frame(width: 100, height: 5).rotationEffect(.degrees(90)).frame(width: 6)
            } else {
                Rectangle().fill(look.line).frame(width: 1)
            }
        }
    }

    // MARK: Number

    @ViewBuilder private var numberLayout: some View {
        let a: HorizontalAlignment = centered ? .center : .leading
        switch family {
        case .systemMedium:
            HStack(spacing: 16) {
                VStack(alignment: a, spacing: 0) {
                    header
                    Spacer(minLength: 0)
                    count(64, unitSize: 14)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: centered ? .center : .leading)
                if config.showDate {
                    divider
                    stub
                }
            }
        case .systemLarge:
            VStack(alignment: a, spacing: 0) {
                header
                Spacer(minLength: 0)
                count(124, unitSize: 19)
                Spacer(minLength: 10)
                if config.showDate || config.showProgress {
                    VStack(alignment: .leading, spacing: 10) {
                        rule()
                        if config.showDate { dateLine }
                        if config.showProgress && r.progress != nil {
                            percent
                            progressBar()
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
        default:
            VStack(alignment: a, spacing: 0) {
                header
                Spacer(minLength: 0)
                count(64, unitSize: 14)
            }
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
        }
    }

    // MARK: Ring

    private func ring(_ d: CGFloat, line: CGFloat) -> some View {
        ZStack {
            circle.stroke(look.line, lineWidth: line)
            if config.showProgress, let p = r.progress {
                circle.trim(from: 0, to: max(0.02, p))
                    .stroke(look.accent, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            if look.sketch {
                circle.stroke(look.ink.opacity(0.75), lineWidth: 1.2).padding(-line / 2)
            }
            VStack(spacing: 0) {
                hero(d * 0.36)
                Text(r.unit).font(text(max(9, d * 0.085))).foregroundStyle(look.ink2).lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, line + 6)
            }
        }
        .frame(width: d, height: d)
    }

    @ViewBuilder private var ringLayout: some View {
        switch family {
        case .systemMedium:
            HStack(spacing: 16) {
                ring(118, line: 10)
                VStack(alignment: .leading, spacing: 8) {
                    header
                    Spacer(minLength: 0)
                    if config.showDate { dateLine }
                    if let p = r.progress, config.showProgress {
                        Text("\(Int((p * 100).rounded()))% of the way").font(text(12, .medium)).foregroundStyle(look.ink2)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        case .systemLarge:
            VStack(spacing: 14) {
                header.frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 0)
                ring(210, line: 16)
                Spacer(minLength: 0)
                if config.showDate { dateLine }
            }
        default:
            VStack(spacing: 6) {
                ring(config.showHead ? 100 : 118, line: 9)
                if config.showHead {
                    Text("\(config.emoji) \(config.title)").font(text(12)).foregroundStyle(look.ink).lineLimit(1)
                }
            }
        }
    }

    // MARK: Page (a tear-off calendar sheet)

    private func page(width: CGFloat, height: CGFloat) -> some View {
        let band = height * 0.26
        return VStack(spacing: 0) {
            Text(r.target, format: .dateTime.month(.abbreviated))
                .font(text(band * 0.5, .bold))
                .textCase(.uppercase)
                .foregroundStyle(look.onAccent)
                .frame(maxWidth: .infinity, maxHeight: band)
                .background(look.accent)
            VStack(spacing: 0) {
                Text(r.target, format: .dateTime.day())
                    .font(face.font(height * 0.42 * face.numberScale))
                    .foregroundStyle(Color(red: 0.12, green: 0.11, blue: 0.09))
                    .lineLimit(1)
                Text(r.target, format: .dateTime.weekday(.wide))
                    .font(text(height * 0.09, .medium))
                    .foregroundStyle(Color(red: 0.39, green: 0.37, blue: 0.33))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
        }
        .frame(width: width, height: height)
        .clipShape(shape(12, seed &+ 5))
        .overlay {
            if look.sketch { shape(12, seed &+ 5).stroke(Color(red: 0.12, green: 0.11, blue: 0.09), lineWidth: 1.6) }
        }
        .background {
            // Sheets underneath, like a pad.
            shape(12, seed &+ 6).fill(look.line).offset(x: 3, y: 4)
        }
        .rotationEffect(.degrees(look.sketch ? -2 : 0))
    }

    @ViewBuilder private var pageLayout: some View {
        switch family {
        case .systemMedium:
            HStack(spacing: 18) {
                page(width: 104, height: 118)
                VStack(alignment: .leading, spacing: 0) {
                    header
                    Spacer(minLength: 0)
                    count(52, unitSize: 13)
                    if config.showProgress {
                        progressBar(5).padding(.top, 8)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        case .systemLarge:
            VStack(spacing: 0) {
                header.frame(maxWidth: .infinity, alignment: .leading)
                Spacer(minLength: 8)
                page(width: 180, height: 196)
                Spacer(minLength: 12)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    hero(44)
                    unit(16)
                }
                if config.showProgress {
                    progressBar(6).padding(.top, 10)
                }
            }
        default:
            VStack(spacing: 8) {
                page(width: 92, height: 92)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(r.hero).font(face.font(18 * face.numberScale)).foregroundStyle(look.ink).lineLimit(1)
                    Text(r.days == 0 ? "" : r.unit).font(text(11)).foregroundStyle(look.ink2).lineLimit(1)
                }
                .minimumScaleFactor(0.6)
            }
        }
    }

    // MARK: Journey (the emoji travels toward the day)

    @ViewBuilder private var journeyLayout: some View {
        let a: HorizontalAlignment = centered ? .center : .leading
        switch family {
        case .systemLarge:
            VStack(alignment: a, spacing: 0) {
                header
                Spacer(minLength: 0)
                count(110, unitSize: 19)
                Spacer(minLength: 16)
                progressBar(14, rider: true)
                HStack {
                    Text(CountdownPlugin.start(config, created: ctx.createdAt, now: ctx.now), format: .dateTime.day().month(.abbreviated))
                    Spacer()
                    Text(r.target, format: .dateTime.day().month(.abbreviated))
                }
                .font(text(12, .medium))
                .foregroundStyle(look.ink2)
                .padding(.top, 10)
                if config.showDate { dateLine.padding(.top, 8) }
            }
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
        default:
            VStack(alignment: a, spacing: 0) {
                HStack {
                    header
                    if family == .systemMedium && config.showDate {
                        Spacer()
                        Text(r.target, format: .dateTime.day().month(.abbreviated)).font(text(12, .medium)).foregroundStyle(look.ink2)
                    }
                }
                Spacer(minLength: 0)
                count(family == .systemMedium ? 56 : 50, unitSize: 13)
                progressBar(family == .systemMedium ? 10 : 8, rider: true).padding(.top, 10)
            }
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
        }
    }
}

// MARK: - Editors

struct CountdownEditor: View {
    @Binding var config: CountdownConfig

    var body: some View {
        FormSection("Countdown") {
            FormTextRow("Title", text: $config.title)
            FormRow("Emoji") {
                TextField("Emoji", text: $config.emoji)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 60)
                    .onChange(of: config.emoji) { _, new in
                        // Keep a single glyph.
                        if new.count > 1, let last = new.last { config.emoji = String(last) }
                    }
            }
            FormRow("Date") {
                DatePicker("Date", selection: $config.date, displayedComponents: .date)
                    .labelsHidden()
                    .tint(Palette.actionText)
            }
            FormToggleRow("Repeat every year", isOn: $config.repeatYearly)
        }
        EditorGroup("Count in") {
            SketchSegmented(options: CountdownConfig.Unit.allCases, selection: $config.unit, label: \.label)
        }
        FormSection("Words", footer: "Leave empty for “days to go” or “days since”.") {
            FormRow("Label") {
                TextField("days to go", text: $config.label).multilineTextAlignment(.trailing)
            }
        }
        FormSection("Progress", footer: config.repeatYearly && config.startDate == nil
                    ? "Counts from the same day last year."
                    : "Fills up from the start date to the day.") {
            FormToggleRow("Show progress", isOn: $config.showProgress)
            FormToggleRow("Custom start date", isOn: Binding(
                get: { config.startDate != nil },
                set: { config.startDate = $0 ? Calendar.current.startOfDay(for: .now) : nil }
            ))
            if let start = config.startDate {
                FormRow("Starts") {
                    DatePicker("Starts", selection: Binding(get: { start }, set: { config.startDate = $0 }),
                               in: ...config.date, displayedComponents: .date)
                        .labelsHidden()
                        .tint(Palette.actionText)
                }
            }
        }
    }
}

/// Layout tiles + alignment + Show toggles in the Layout tab.
struct CountdownLayoutEditor: View {
    @Binding var config: CountdownConfig

    var body: some View {
        EditorGroup("Layout") {
            HStack(spacing: 10) {
                ForEach(Array(CountdownConfig.Layout.allCases.enumerated()), id: \.element) { i, layout in
                    let on = config.layout == layout
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { config.layout = layout }
                    } label: {
                        VStack(spacing: 7) {
                            LayoutGlyph(layout: layout)
                                .frame(maxWidth: .infinity)
                                .frame(height: 64)
                                .sketchCard(radius: 14, seed: UInt64(i) &+ 120, line: 1.4, offset: .zero)
                                .drawOnRing(on, radius: 14, seed: UInt64(i) &+ 130)
                            Text(layout.label)
                                .appFont(11, on ? .bold : .medium)
                                .foregroundStyle(on ? Palette.ink : Palette.ink2)
                        }
                    }
                    .buttonStyle(SquishStyle(scale: 0.92))
                    .accessibilityLabel("\(layout.label) layout")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: config.layout)
        }
        if config.layout == .number || config.layout == .journey {
            EditorGroup("Align") {
                SketchSegmented(options: CountdownConfig.Align.allCases, selection: $config.align, label: \.label)
            }
        }
        FormSection("Show") {
            FormToggleRow("Icon and title", isOn: $config.showHead)
            FormToggleRow("Date", isOn: $config.showDate)
            FormToggleRow("Progress", isOn: $config.showProgress)
        }
    }
}

/// Tiny drawings of each layout for the picker.
private struct LayoutGlyph: View {
    let layout: CountdownConfig.Layout

    var body: some View {
        Group {
            switch layout {
            case .number:
                VStack(alignment: .leading, spacing: 2) {
                    Text("12").font(AppFonts.hand(24)).foregroundStyle(Palette.ink).frame(height: 22)
                    Squiggle().stroke(Palette.honey, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).frame(width: 26, height: 5)
                }
            case .ring:
                ZStack {
                    SketchCircle(seed: 7).stroke(Palette.ink3.opacity(0.5), lineWidth: 4)
                    SketchCircle(seed: 7).trim(from: 0, to: 0.65).stroke(Palette.honey, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                    Text("12").font(AppFonts.hand(13)).foregroundStyle(Palette.ink)
                }
                .frame(width: 38, height: 38)
            case .page:
                VStack(spacing: 0) {
                    Palette.honey.frame(height: 9)
                    Text("28").font(AppFonts.hand(15)).foregroundStyle(Palette.ink).frame(maxHeight: .infinity)
                }
                .frame(width: 32, height: 38)
                .background(Palette.surface)
                .clipShape(SketchRect(radius: 6, seed: 8))
                .overlay(SketchRect(radius: 6, seed: 8).stroke(Palette.ink, lineWidth: 1.3))
                .rotationEffect(.degrees(-3))
            case .journey:
                ZStack(alignment: .leading) {
                    SketchRect(radius: 3, seed: 9).fill(Palette.ink3.opacity(0.35)).frame(height: 6)
                    SketchRect(radius: 3, seed: 10).fill(Palette.honey).frame(width: 30, height: 6)
                    Text("✈️").font(.system(size: 14)).offset(x: 22, y: -1)
                }
                .frame(width: 58)
            }
        }
        .accessibilityHidden(true)
    }
}
