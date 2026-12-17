import SwiftUI
import WidgetKit

struct WeatherConfig: Codable, Hashable, Sendable {
    /// Raw values are stored: never rename.
    enum Strip: String, Codable, CaseIterable, Identifiable, Sendable {
        case hours, days
        var id: String { rawValue }
        var label: String { self == .hours ? "Next hours" : "Next days" }
    }

    var spot = WeatherSpot()
    var units: TemperatureUnit = .phone
    /// What medium shows beside the current weather. Large shows both.
    var strip: Strip = .hours
    var showRange = true
    var showRain = true
    var showFeels = false
    var showBee = true

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = WeatherConfig()
        func v<T: Decodable>(_ k: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: k)) ?? fallback }
        spot = v(.spot, d.spot)
        units = v(.units, d.units)
        strip = v(.strip, d.strip)
        showRange = v(.showRange, d.showRange)
        showRain = v(.showRain, d.showRain)
        showFeels = v(.showFeels, d.showFeels)
        showBee = v(.showBee, d.showBee)
    }
}

enum WeatherPlugin: WidgetPlugin {
    static let info = PluginInfo(
        kind: "weather",
        title: "Weather",
        blurb: "Umbrella or sunglasses?",
        detail: "The weather now, the next hours\nand the days ahead.",
        symbol: "cloud.sun",
        families: [.systemSmall, .systemMedium, .systemLarge],
        defaultTheme: .sky
    )

    static var defaultConfig: WeatherConfig { WeatherConfig() }

    static func content(_ config: WeatherConfig, ctx: RenderContext) -> WeatherView { WeatherView(config: config, ctx: ctx) }
    static func editor(_ config: Binding<WeatherConfig>) -> WeatherEditor { WeatherEditor(config: config) }
    static func layoutEditor(_ config: Binding<WeatherConfig>) -> WeatherLayoutEditor { WeatherLayoutEditor(config: config) }

    static func summary(_ config: WeatherConfig) -> String? { config.spot.isSet ? config.spot.label : nil }
    static func isValid(_ config: WeatherConfig) -> Bool { config.spot.isSet }

    static func prepare(_ config: WeatherConfig, setupID: UUID, now: Date) async { await WeatherStore.refresh(config.spot) }

    /// Now, then on every hour, so the forecast takes over if iOS is slow to refresh the widget.
    static func refreshDates(_ config: WeatherConfig, setupID: UUID, now: Date) -> [Date] {
        let hour = Calendar.current.dateInterval(of: .hour, for: now)?.start ?? now
        return [now] + (1...8).map { hour.addingTimeInterval(Double($0) * 3600) }
    }

    static func reloadDate(_ config: WeatherConfig, now: Date) -> Date? { WeatherStore.nextLook(config.spot, now: now) }
}

struct WeatherView: View {
    let config: WeatherConfig
    let ctx: RenderContext

    private var look: WidgetLook { ctx.look }
    private var face: SetupStyle.Typeface { look.face }

    /// An unset place only happens in the Gallery and a new draft: show an example.
    private var report: WeatherReport? {
        _ = WeatherChanges.shared.count  // redraw the preview when weather arrives
        return config.spot.isSet ? config.spot.resolved.flatMap(WeatherStore.report(for:)) : .sample(now: ctx.now)
    }

    private var placeName: String { config.spot.isSet ? config.spot.resolved?.name ?? "Here" : "Your city" }

    var body: some View {
        Group {
            if let r = report {
                switch ctx.family {
                case .systemMedium: medium(r)
                case .systemLarge: large(r)
                default: summary(r)
                }
            } else {
                empty
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func text(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        face.isPlayful ? face.words(size, weight: 600) : .system(size: size, weight: weight)
    }

    private var empty: some View {
        VStack(spacing: 6) {
            BeeMark(height: 40)
            Text("No weather yet").font(text(14)).foregroundStyle(look.ink)
            Text(config.spot.here && config.spot.resolved == nil ? "Allow location in ScreenBee" : "Waiting for a connection")
                .font(text(11)).foregroundStyle(look.ink2)
        }
        .multilineTextAlignment(.center)
    }

    // MARK: Arrangements

    /// Small, and the left of medium.
    private func summary(_ r: WeatherReport) -> some View {
        let now = r.conditions(at: ctx.now)
        return VStack(alignment: .leading, spacing: 0) {
            title(r, 13)
            Spacer(minLength: 2)
            HStack(spacing: 2) {
                temperature(now, 42)
                Spacer(minLength: 0)
                picture(now).frame(maxWidth: 60, maxHeight: 58)
            }
            Spacer(minLength: 2)
            Text(now.sky.label(isDay: now.isDay)).font(text(14)).foregroundStyle(look.ink)
            details(r, 11.5)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    /// Small has no room for the sky and the bee: the bee steps in when there's something to shelter from.
    @ViewBuilder private func picture(_ now: WeatherReport.Hour) -> some View {
        if config.showBee && now.sky.isWet {
            WeatherBee(wet: true, look: look)
        } else {
            WeatherArt(sky: now.sky, isDay: now.isDay, look: look)
        }
    }

    private func medium(_ r: WeatherReport) -> some View {
        HStack(spacing: 14) {
            summary(r).frame(width: 118)
            switch config.strip {
            case .hours: hours(r, 4)
            case .days: days(r, 4, bars: false)
            }
        }
    }

    private func large(_ r: WeatherReport) -> some View {
        let now = r.conditions(at: ctx.now)
        return VStack(spacing: 7) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    title(r, 16)
                    temperature(now, 64)
                    Text(now.sky.label(isDay: now.isDay)).font(text(16)).foregroundStyle(look.ink)
                    details(r, 13)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack(alignment: .bottomTrailing) {
                    WeatherArt(sky: now.sky, isDay: now.isDay, look: look)
                        .frame(width: 104, height: 104)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: config.showBee ? .topLeading : .center)
                    if config.showBee { WeatherBee(wet: now.sky.isWet, look: look).frame(height: 78) }
                }
                .frame(width: 140)
            }
            .frame(height: 128)
            rule
            hours(r, 6).frame(height: 82)
            rule
            days(r, 4, bars: true)
        }
    }

    // MARK: Pieces

    private func title(_ r: WeatherReport, _ size: CGFloat) -> some View {
        HStack(spacing: 4) {
            Text(face.text(placeName)).font(text(size)).foregroundStyle(look.ink)
            if let age = r.age(at: ctx.now) {
                Text("· \(age)").font(text(size * 0.82)).foregroundStyle(look.ink2)
            }
        }
    }

    private func temperature(_ now: WeatherReport.Hour, _ size: CGFloat) -> some View {
        Text(config.units.text(now.temperature))
            .font(face.font((size * face.numberScale).rounded()))
            .foregroundStyle(look.ink)
            .widgetAccentable()
    }

    @ViewBuilder private func details(_ r: WeatherReport, _ size: CGFloat) -> some View {
        let today = r.upcomingDays(from: ctx.now).first
        let feels = config.showFeels ? r.feelsLike(at: ctx.now).map { "Feels \(config.units.text($0))" } : nil
        let range = config.showRange ? today.map { "\(config.units.text($0.high)) / \(config.units.text($0.low))" } : nil
        let rain = config.showRain ? today?.rain.map { "Rain \($0)%" } : nil
        let second = [range, rain].compactMap { $0 }.joined(separator: " · ")
        Group {
            if let feels { Text(feels) }
            if !second.isEmpty { Text(second) }
        }
        .font(text(size, .medium))
        .foregroundStyle(look.ink2)
    }

    private func hours(_ r: WeatherReport, _ count: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(r.nextHours(after: ctx.now, count: count), id: \.time) { h in
                VStack(spacing: 4) {
                    Text(hourLabel(h.time, r.timeZone)).font(text(11, .medium)).foregroundStyle(look.ink2)
                    WeatherArt(sky: h.sky, isDay: h.isDay, look: look).frame(maxWidth: 28, maxHeight: 28)
                    Text(config.units.text(h.temperature)).font(text(14)).foregroundStyle(look.ink)
                    if config.showRain { Text(h.rain.map { "\($0)%" } ?? " ").font(text(10, .medium)).foregroundStyle(look.ink2) }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func hourLabel(_ date: Date, _ zone: TimeZone) -> String {
        var style = Date.FormatStyle.dateTime.hour()
        style.timeZone = zone
        return date.formatted(style)
    }

    private func days(_ r: WeatherReport, _ count: Int, bars: Bool) -> some View {
        // Today's numbers are already beside this list.
        let list = Array(r.upcomingDays(from: ctx.now).dropFirst().prefix(count))
        let low = list.map(\.low).min() ?? 0, high = list.map(\.high).max() ?? 1
        return VStack(spacing: 0) {
            ForEach(list, id: \.time) { day in
                HStack(spacing: 6) {
                    Text(weekday(day.time, r.timeZone)).font(text(13)).foregroundStyle(look.ink).frame(width: 34, alignment: .leading)
                    WeatherArt(sky: day.sky, isDay: true, look: look).frame(maxWidth: 24, maxHeight: 24)
                    if bars && config.showRain {
                        Text(day.rain.map { "\($0)%" } ?? "").font(text(11, .medium)).foregroundStyle(look.ink2).frame(width: 34)
                    }
                    Spacer(minLength: 2)
                    Text(config.units.text(day.low)).foregroundStyle(look.ink2).frame(width: 32, alignment: .trailing)
                    if bars { range(day, low, high).frame(width: 84, height: 7) }
                    Text(config.units.text(day.high)).foregroundStyle(look.ink).frame(width: 32, alignment: .trailing)
                }
                .font(text(13))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxHeight: .infinity)
            }
        }
    }

    private func range(_ day: WeatherReport.Day, _ low: Double, _ high: Double) -> some View {
        GeometryReader { g in
            let span = max(high - low, 1), w = g.size.width
            let width = max(g.size.height, w * (day.high - day.low) / span)
            let bar = look.sketch ? AnyShape(SketchRect(radius: 4, wobble: 0.8, seed: 12)) : AnyShape(Capsule())
            ZStack(alignment: .leading) {
                Capsule().fill(look.line)
                bar.fill(look.accent)
                    .overlay { if look.sketch { bar.stroke(look.ink.opacity(0.75), lineWidth: 1.1) } }
                    .frame(width: width)
                    .offset(x: min(w * (day.low - low) / span, w - width))
            }
        }
        .accessibilityHidden(true)
    }

    private func weekday(_ date: Date, _ zone: TimeZone) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated)
        style.timeZone = zone
        return date.formatted(style)
    }

    @ViewBuilder private var rule: some View {
        if look.sketch {
            Squiggle().stroke(look.line, style: StrokeStyle(lineWidth: 1.6, lineCap: .round)).frame(height: 4)
        } else {
            Rectangle().fill(look.line).frame(height: 1)
        }
    }
}

// MARK: - Editors

struct WeatherEditor: View {
    @Binding var config: WeatherConfig

    var body: some View {
        FormSection("Place", footer: config.spot.isSet
                    ? "Looks up this place’s weather about once an hour."
                    : "Pick a place to save this widget. Until then the preview is just an example.") {
            WeatherPlaceRows(title: "Weather for", spot: $config.spot)
        }
        EditorGroup("Temperature in") {
            SketchSegmented(options: TemperatureUnit.allCases, selection: $config.units, label: \.label)
        }
        FormSection("Show") {
            FormToggleRow("High and low", isOn: $config.showRange)
            FormToggleRow("Chance of rain", isOn: $config.showRain)
            FormToggleRow("Feels like", isOn: $config.showFeels)
            FormToggleRow("The bee", isOn: $config.showBee)
        }
    }
}

struct WeatherLayoutEditor: View {
    @Binding var config: WeatherConfig

    var body: some View {
        EditorGroup("Medium shows") {
            SketchSegmented(options: WeatherConfig.Strip.allCases, selection: $config.strip, label: \.label)
        }
    }
}

/// Rows for choosing where the weather comes from. Used by Weather and by the clock.
struct WeatherPlaceRows: View {
    let title: String
    @Binding var spot: WeatherSpot
    /// Starts the search with this, e.g. the clock's city.
    var suggestion = ""
    @State private var picking = false
    @State private var allowed = true
    @State private var failed = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Button { picking = true } label: {
            FormRow(title) {
                HStack(spacing: 6) {
                    Text(spot.label).lineLimit(1)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $picking) { WeatherPlacePicker(query: suggestion) { spot = $0 } }
        .task(id: spot) { await load() }
        .onChange(of: phase) { _, new in
            // Back from Settings, maybe with location turned on.
            if new == .active && spot.here { Task { await load() } }
        }
        if spot.here && !allowed {
            FormButtonRow(title: "Allow location in Settings", systemImage: "location.slash") {
                if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) }
            }
        } else if failed {
            FormButtonRow(title: "Couldn’t get the weather. Try again", systemImage: "arrow.clockwise") { Task { await load() } }
        }
    }

    private func load() async {
        failed = false
        guard spot.isSet else { return }
        if spot.here {
            let ok = await Whereabouts.requestAccess()
            withAnimation { allowed = ok }
            guard ok else { return }
        }
        await WeatherStore.refresh(spot)
        guard !Task.isCancelled else { return }
        let missing = spot.resolved.flatMap(WeatherStore.report(for:)) == nil
        withAnimation { failed = missing }
    }
}

/// Search for a town, or follow the phone.
private struct WeatherPlacePicker: View {
    private enum Phase { case idle, searching, done, failed }

    @State var query: String
    let pick: (WeatherSpot) -> Void
    @State private var results: [WeatherPlace] = []
    @State private var phase = Phase.idle
    @Environment(\.dismiss) private var dismiss

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            List {
                row("Where I am", detail: "Uses your rough location", icon: "location.fill") { pick(WeatherSpot(here: true)) }
                ForEach(results) { p in
                    row(p.name, detail: p.detail, icon: "mappin") { pick(WeatherSpot(place: p)) }
                }
                if let note {
                    Text(note).appFont(15).foregroundStyle(Palette.ink2).listRowBackground(Palette.canvas).listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Palette.canvas)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search towns and cities")
            .navigationTitle("Weather for")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task(id: trimmed) { await search() }
        }
        .tint(Palette.actionText)
    }

    private var note: String? {
        switch phase {
        case .idle: "Or type the name of a town."
        case .searching: results.isEmpty ? "Looking…" : nil
        case .done: results.isEmpty ? "No place called “\(trimmed)”." : nil
        case .failed: "Couldn’t search. Check your connection and try again."
        }
    }

    private func search() async {
        guard trimmed.count >= 2 else { results = []; phase = .idle; return }
        phase = .searching
        // Wait for a pause in typing.
        try? await Task.sleep(for: .milliseconds(300))
        if Task.isCancelled { return }
        do {
            let found = try await WeatherService.places(matching: trimmed)
            if Task.isCancelled { return }
            (results, phase) = (found, .done)
        } catch {
            if Task.isCancelled { return }
            (results, phase) = ([], .failed)
        }
    }

    private func row(_ title: String, detail: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).foregroundStyle(Palette.actionText).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).appFont(16).foregroundStyle(Palette.ink)
                    if !detail.isEmpty { Text(detail).appFont(13).foregroundStyle(Palette.ink2) }
                }
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .listRowBackground(Palette.canvas)
    }
}
