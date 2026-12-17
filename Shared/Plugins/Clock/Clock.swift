import EventKit
import SwiftUI
import WidgetKit

enum ClockPlugin: WidgetPlugin {
    static let info = PluginInfo(
        kind: "clock",
        title: "Clock",
        blurb: "The time, here and there",
        detail: "Five clock faces, with the date,\nyour next event and other cities.",
        symbol: "clock",
        families: [.systemSmall, .systemMedium, .systemLarge],
        ticks: true
    )

    static var defaultConfig: ClockConfig { ClockConfig() }

    static func content(_ config: ClockConfig, ctx: RenderContext) -> ClockView { ClockView(config: config, ctx: ctx) }
    static func editor(_ config: Binding<ClockConfig>) -> ClockEditor { ClockEditor(config: config) }
    static func layoutEditor(_ config: Binding<ClockConfig>) -> ClockLayoutEditor { ClockLayoutEditor(config: config) }

    static func summary(_ config: ClockConfig) -> String? {
        let more = config.cities.count
        return config.face.label + (config.home.map { " · \($0.name)" } ?? "") + (more > 0 ? " · +\(more) \(more == 1 ? "city" : "cities")" : "")
    }

    /// One picture per minute for three hours. The widget asks for more after two,
    /// so a late refresh doesn't leave the clock stopped.
    static func refreshDates(_ config: ClockConfig, setupID: UUID, now: Date) -> [Date] {
        let minute = Date(timeIntervalSinceReferenceDate: (now.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
        return [now] + (1...180).map { minute.addingTimeInterval(Double($0) * 60) }
    }

    static func reloadDate(_ config: ClockConfig, now: Date) -> Date? { now.addingTimeInterval(config.showWeather ? 3600 : 2 * 3600) }

    static func prepare(_ config: ClockConfig, setupID: UUID, now: Date) async {
        if config.showWeather { await WeatherStore.refresh(config.weather) }
    }
}

struct ClockView: View {
    let config: ClockConfig
    let ctx: RenderContext

    private enum Extra: CaseIterable { case greeting, date, weather, event, progress }

    private var look: WidgetLook { ctx.look }
    private var face: SetupStyle.Typeface { look.face }
    private var time: ClockTime { ClockTime(ctx.now, zone: config.zone) }
    private var seed: UInt64 { SketchSeed.of(ctx.setupID) }
    private var uses24: Bool { config.uses24 }

    var body: some View {
        Group {
            switch ctx.family {
            case .systemMedium:
                if config.cities.isEmpty {
                    wide
                } else {
                    HStack(spacing: 16) {
                        compact.frame(maxWidth: 118)
                        cityRows(3)
                    }
                }
            case .systemLarge:
                if config.cities.isEmpty {
                    tall
                } else {
                    VStack(spacing: 12) {
                        wide.frame(maxHeight: 136)
                        rule
                        cityRows(ClockConfig.maxCities)
                    }
                }
            default:
                compact
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Arrangements

    /// Small, and the left side of medium with cities: the clock and up to two lines.
    private var compact: some View {
        let extras = Array(extras.prefix(2))
        return VStack(spacing: 5) {
            clock(compact: true)
            ForEach(extras, id: \.self) { line($0, size: 12) }
        }
    }

    /// Medium: the clock beside its lines. Digits and words with a single line sit above it instead.
    @ViewBuilder private var wide: some View {
        if config.face.isDial || extras.count > 1 {
            if extras.isEmpty {
                clock(compact: false)
            } else {
                HStack(spacing: 18) {
                    clock(compact: !config.face.isDial).frame(maxWidth: config.face.isDial ? nil : 136)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(extras, id: \.self) { e in
                            if e == .date && !crowded { bigDate } else { line(e, size: 14, leading: true) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            VStack(spacing: 5) {
                clock(compact: false)
                ForEach(extras, id: \.self) { line($0, size: 13) }
            }
        }
    }

    /// Too many lines for the big weekday.
    private var crowded: Bool { extras.count > (config.home == nil ? 4 : 3) }

    private var tall: some View {
        VStack(spacing: 12) {
            if extras.contains(.greeting) { line(.greeting, size: 20) }
            clock(compact: false)
            ForEach(extras.filter { $0 != .greeting }, id: \.self) { line($0, size: 16) }
        }
    }

    // MARK: Clock

    @ViewBuilder private func clock(compact: Bool) -> some View {
        switch config.face {
        case .digital: digital(compact: compact)
        case .words: words(compact: compact)
        default:
            ClockDial(face: config.face, numerals: config.numerals, time: time, look: look, seed: seed)
                .accessibilityElement()
                .accessibilityLabel(time.text(uses24))
        }
    }

    private func digital(compact: Bool) -> some View {
        let base: CGFloat = compact ? 54 : ctx.family == .systemLarge && config.cities.isEmpty ? 112 : 84
        let size = (base * face.numberScale).rounded()
        return VStack(spacing: 2) {
            Spacer(minLength: 0)
            if config.stacked {
                VStack(spacing: -size * 0.28) {
                    Text(time.hourText(uses24)).foregroundStyle(look.ink)
                    Text(time.minuteText).foregroundStyle(look.sketch ? look.ink2 : look.accent)
                }
                .font(face.font(size * (compact ? 1.05 : ctx.family == .systemLarge ? 1.15 : 0.8)))
                .monospacedDigit()
                .minimumScaleFactor(0.4)
                .widgetAccentable()
            } else {
                HStack(alignment: .firstTextBaseline, spacing: size * 0.06) {
                    Text(time.hourText(uses24) + ":" + time.minuteText)
                        .font(face.font(size))
                        .monospacedDigit()
                        .foregroundStyle(look.ink)
                        .widgetAccentable()
                    if !uses24 {
                        Text(time.period).font(text(max(11, size * 0.2))).foregroundStyle(look.ink2)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                underline(size * 1.3)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement()
        .accessibilityLabel(time.text(uses24))
    }

    private func words(compact: Bool) -> some View {
        let w = time.words
        let base: CGFloat = compact ? 38 : ctx.family == .systemLarge && config.cities.isEmpty ? 84 : 54
        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            Text(w.lead.isEmpty ? "it's" : w.lead)
                .font(text(base * 0.52))
                .foregroundStyle(look.ink2)
            Text(w.hour)
                .font(face.font(base * face.numberScale))
                .foregroundStyle(look.ink)
                .widgetAccentable()
            if w.lead.isEmpty {
                Text("o'clock").font(text(base * 0.4)).foregroundStyle(look.ink2)
            } else {
                underline(base * 1.8)
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityElement()
        .accessibilityLabel(time.sentence)
    }

    @ViewBuilder private func underline(_ width: CGFloat) -> some View {
        if look.sketch {
            Squiggle()
                .stroke(look.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: min(width, 150), height: 7)
        }
    }

    // MARK: Lines

    private var extras: [Extra] {
        Extra.allCases.filter {
            switch $0 {
            case .greeting: config.showGreeting
            // The city's name shares this line.
            case .date: config.showDate || config.home != nil
            case .weather: config.showWeather && config.weather.isSet
            case .event: config.showEvent
            case .progress: config.showProgress
            }
        }
    }

    private func text(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        face.isPlayful ? face.words(size, weight: 600) : .system(size: size, weight: weight)
    }

    @ViewBuilder private func line(_ e: Extra, size: CGFloat, leading: Bool = false) -> some View {
        switch e {
        case .greeting:
            let name = config.greetingName.trimmingCharacters(in: .whitespaces)
            Text(face.text(time.greeting + (name.isEmpty ? "" : ", \(name)")))
                .font(text(size)).foregroundStyle(look.ink).lineLimit(1).minimumScaleFactor(0.65)
        case .date:
            let day = config.showDate ? time.format(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) : nil
            Text([config.home?.name, day].compactMap { $0 }.joined(separator: " · "))
                .font(text(size)).foregroundStyle(look.ink).lineLimit(1).minimumScaleFactor(0.65)
        case .weather: weatherLine(size)
        case .event: eventLine(size)
        case .progress: progressLine(size, label: ctx.family != .systemSmall)
        }
    }

    /// Weekday in big letters, beside a dial.
    private var bigDate: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let home = config.home { Text(home.name).font(text(14)).foregroundStyle(look.ink2) }
            if config.showDate {
                Text(time.format(.dateTime.weekday(.wide))).font(face.font(25 * face.numberScale)).foregroundStyle(look.ink)
                Text(time.format(.dateTime.day().month(.wide))).font(text(15)).foregroundStyle(look.ink2)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    private func weatherLine(_ size: CGFloat) -> some View {
        _ = WeatherChanges.shared.count  // redraw the preview when weather arrives
        let report = config.weather.resolved.flatMap(WeatherStore.report(for:))
        return HStack(spacing: 5) {
            if let now = report?.conditions(at: ctx.now) {
                WeatherArt(sky: now.sky, isDay: now.isDay, look: look).frame(width: size * 1.5, height: size * 1.5)
                Text(config.units.text(now.temperature)).foregroundStyle(look.ink)
                Text(now.sky.label(isDay: now.isDay)).foregroundStyle(look.ink2)
            } else {
                Text("No weather yet").foregroundStyle(look.ink2)
            }
        }
        .font(text(size))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private func eventLine(_ size: CGFloat) -> some View {
        HStack(spacing: 5) {
            if let e = ClockEvents.next(after: ctx.now) {
                Circle().fill(e.color).frame(width: size * 0.5, height: size * 0.5)
                // Events keep the phone's own time, whatever city the clock shows.
                let start = ClockTime(e.start, zone: .autoupdatingCurrent)
                let today = Calendar.current.isDate(e.start, inSameDayAs: ctx.now)
                // "8 PM" rather than "8:00 PM" leaves more room for the name.
                let clock = !uses24 && start.minute == 0 ? "\(start.hourText(false)) \(start.period)" : start.text(uses24)
                Text((today ? "" : start.format(.dateTime.weekday(.abbreviated)) + " ") + clock)
                    .foregroundStyle(look.ink2)
                    .fixedSize()
                Text(face.text(e.title.isEmpty ? "Event" : e.title)).foregroundStyle(look.ink)
            } else {
                Text("Nothing coming up").foregroundStyle(look.ink2)
            }
        }
        .font(text(size * 0.94))
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }

    private func progressLine(_ size: CGFloat, label: Bool) -> some View {
        let p = time.dayProgress
        func bar(_ s: UInt64) -> AnyShape {
            look.sketch ? AnyShape(SketchRect(radius: 4, wobble: 1, seed: seed &+ s)) : AnyShape(Capsule())
        }
        return HStack(spacing: 8) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    bar(6).fill(look.line)
                    bar(7).fill(look.accent).frame(width: max(8, g.size.width * p))
                    if look.sketch { bar(6).stroke(look.ink.opacity(0.75), lineWidth: 1.2) }
                }
            }
            .frame(height: 8)
            if label {
                Text("\(Int(p * 100))%").font(text(size * 0.85)).foregroundStyle(look.ink2).fixedSize()
            }
        }
        .frame(maxWidth: 220)
        .accessibilityElement()
        .accessibilityLabel("\(Int(p * 100)) percent of the day gone")
    }

    // MARK: Other cities

    private func cityRows(_ limit: Int) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(config.cities.prefix(limit).enumerated()), id: \.element.id) { i, city in
                if i > 0 { Rectangle().fill(look.line).frame(height: 1) }
                cityRow(city).frame(maxHeight: 50)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func cityRow(_ city: ClockCity) -> some View {
        let t = ClockTime(ctx.now, zone: city.timeZone)
        return HStack(spacing: 8) {
            DayMark(isDay: t.isDay, look: look).frame(width: 18, height: 18)
            VStack(alignment: .leading, spacing: 0) {
                Text(city.name).font(text(14)).foregroundStyle(look.ink)
                Text(t.difference(from: config.zone)).font(text(10.5, .medium)).foregroundStyle(look.ink2)
            }
            .minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(t.hourText(uses24) + ":" + t.minuteText).font(face.font(19 * face.numberScale)).monospacedDigit().foregroundStyle(look.ink)
                if !uses24 { Text(t.period).font(text(9.5)).foregroundStyle(look.ink2) }
            }
            .fixedSize()
        }
        .lineLimit(1)
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var rule: some View {
        if look.sketch {
            Squiggle().stroke(look.line, style: StrokeStyle(lineWidth: 1.6, lineCap: .round)).frame(height: 5)
        } else {
            Rectangle().fill(look.line).frame(height: 1)
        }
    }
}

// MARK: - Editors

struct ClockEditor: View {
    private enum Picking: String, Identifiable {
        case home, more
        var id: String { rawValue }
    }

    @Binding var config: ClockConfig
    @State private var picking: Picking?
    @State private var status = CalendarData.status
    @Environment(\.openURL) private var openURL

    var body: some View {
        Group {
            EditorGroup("Face") {
                HStack(spacing: 8) {
                    ForEach(Array(ClockConfig.Face.allCases.enumerated()), id: \.element) { i, face in tile(face, i) }
                }
                .sensoryFeedback(.selection, trigger: config.face)
            }
            FormSection("City") {
                Button { picking = .home } label: {
                    FormRow("Show time in") {
                        HStack(spacing: 6) {
                            Text(config.home?.name ?? "Wherever I am").lineLimit(1)
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            FormSection("More cities", footer: "Medium fits three and large fits four. Small shows just the clock.") {
                ForEach(config.cities) { city in
                    FormRow(city.name) {
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { config.cities.removeAll { $0 == city } }
                        } label: {
                            Image(systemName: "minus.circle.fill").font(.system(size: 20)).foregroundStyle(Palette.ink3)
                                .frame(width: 44, height: 44, alignment: .trailing)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(city.name)")
                    }
                }
                if config.cities.count < ClockConfig.maxCities {
                    FormButtonRow(title: "Add a city", systemImage: "plus") { picking = .more }
                }
            }
            FormSection("Show", footer: "Small fits two of these, starting from the top. So does medium when it shows cities.") {
                FormToggleRow("Greeting", isOn: $config.showGreeting)
                if config.showGreeting {
                    FormRow("Your name") {
                        TextField("Optional", text: $config.greetingName).multilineTextAlignment(.trailing)
                    }
                }
                FormToggleRow("Date", isOn: $config.showDate)
                FormToggleRow("Temperature", isOn: $config.showWeather)
                if config.showWeather {
                    WeatherPlaceRows(title: "Weather for", spot: $config.weather, suggestion: config.home?.name ?? "")
                }
                FormToggleRow("Next event", isOn: $config.showEvent)
                if config.showEvent { access }
                FormToggleRow("How much of the day is gone", isOn: $config.showProgress)
            }
            if config.showWeather {
                EditorGroup("Temperature in") {
                    SketchSegmented(options: TemperatureUnit.allCases, selection: $config.units, label: \.label)
                }
            }
            EditorGroup("Hours") {
                SketchSegmented(options: ClockConfig.Hours.allCases, selection: $config.hours, label: \.label)
            }
        }
        .sheet(item: $picking) { p in
            CityPicker(offersHere: p == .home, taken: p == .more ? config.cities : []) { city in
                if p == .home {
                    config.home = city
                } else if let city, !config.cities.contains(city), config.cities.count < ClockConfig.maxCities {
                    config.cities.append(city)
                }
            }
        }
    }

    /// iPhone calendars need permission; ScreenBee's own events don't.
    @ViewBuilder private var access: some View {
        switch status {
        case .fullAccess: EmptyView()
        case .notDetermined:
            FormButtonRow(title: "Connect iPhone calendars", systemImage: "calendar.badge.plus") {
                Task {
                    _ = await CalendarData.requestAccess()
                    ClockEvents.forget()
                    status = CalendarData.status
                }
            }
        default:
            FormButtonRow(title: "Allow calendars in Settings", systemImage: "gearshape") {
                if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) }
            }
        }
    }

    private func tile(_ face: ClockConfig.Face, _ i: Int) -> some View {
        let on = config.face == face
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { config.face = face }
        } label: {
            VStack(spacing: 7) {
                ClockGlyph(face: face)
                    .frame(maxWidth: .infinity)
                    .frame(height: 62)
                    .sketchCard(radius: 14, seed: UInt64(i) &+ 140, line: 1.4, offset: .zero)
                    .drawOnRing(on, radius: 14, seed: UInt64(i) &+ 150)
                Text(face.label).appFont(11, on ? .bold : .medium).foregroundStyle(on ? Palette.ink : Palette.ink2)
            }
        }
        .buttonStyle(SquishStyle(scale: 0.92))
        .accessibilityLabel("\(face.label) face")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct ClockLayoutEditor: View {
    @Binding var config: ClockConfig

    var body: some View {
        if config.face.isDial {
            EditorGroup("Numbers") {
                SketchSegmented(options: ClockConfig.Numerals.allCases, selection: $config.numerals, label: \.label)
            }
        } else if config.face == .digital {
            FormSection("Digits") { FormToggleRow("Hours above minutes", isOn: $config.stacked) }
        }
    }
}

/// Tiny drawing of each face, always at ten past ten.
private struct ClockGlyph: View {
    let face: ClockConfig.Face

    var body: some View {
        Group {
            switch face {
            case .digital:
                VStack(spacing: 1) {
                    Text("10:10").font(AppFonts.hand(18)).foregroundStyle(Palette.ink)
                    Squiggle().stroke(Palette.honey, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).frame(width: 34, height: 5)
                }
            case .words:
                VStack(spacing: -2) {
                    Text("ten past").font(AppFonts.hand(10, weight: 600)).foregroundStyle(Palette.ink2)
                    Text("ten").font(AppFonts.hand(20)).foregroundStyle(Palette.ink)
                }
            default:
                ClockDial(face: face, numerals: .none, time: ClockTime(Date(timeIntervalSinceReferenceDate: 36_600), zone: .gmt), look: look, seed: 5)
                    .padding(4)
            }
        }
        .accessibilityHidden(true)
    }

    /// The app's own colours, so the tiles follow its light and dark looks.
    private var look: WidgetLook {
        var l = WidgetLook.make(style: SetupStyle())
        l.ink = Palette.ink
        l.ink2 = Palette.ink2
        l.solid = Palette.surface
        l.well = .clear
        return l
    }
}

/// Searchable list of cities.
private struct CityPicker: View {
    let offersHere: Bool
    let taken: [ClockCity]
    let pick: (ClockCity?) -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var results: [ClockCity] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let open = ClockCity.all.filter { !taken.contains($0) }
        guard !q.isEmpty else { return open }
        // Names that start with the search come first.
        func starts(_ c: ClockCity) -> Bool { c.name.range(of: q, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil }
        let hits = open.filter { $0.name.localizedStandardContains(q) || $0.zone.replacingOccurrences(of: "_", with: " ").localizedStandardContains(q) }
        return hits.filter(starts) + hits.filter { !starts($0) }
    }

    var body: some View {
        NavigationStack {
            List {
                if offersHere && query.isEmpty {
                    row("Wherever I am", detail: "Follows your iPhone") { pick(nil) }
                }
                ForEach(results) { c in
                    row(c.name, detail: ClockTime(.now, zone: c.timeZone).format(.dateTime.hour().minute())) { pick(c) }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Palette.canvas)
            .overlay { if results.isEmpty { Text("No city called “\(query)”").appFont(16).foregroundStyle(Palette.ink2) } }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search cities")
            .navigationTitle("Pick a city")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .tint(Palette.actionText)
    }

    private func row(_ title: String, detail: String, action: @escaping () -> Void) -> some View {
        Button {
            action()
            dismiss()
        } label: {
            HStack {
                Text(title).appFont(16).foregroundStyle(Palette.ink)
                Spacer()
                Text(detail).appFont(14).foregroundStyle(Palette.ink2)
            }
            .contentShape(Rectangle())
        }
        .listRowBackground(Palette.canvas)
    }
}
