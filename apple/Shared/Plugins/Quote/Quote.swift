import SwiftUI
import WidgetKit

struct QuoteItem: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var text = ""
    var author = ""

    init(text: String = "", author: String = "") {
        self.text = text
        self.author = author
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        author = (try? c.decode(String.self, forKey: .author)) ?? ""
    }
}

struct QuoteConfig: Codable, Hashable, Sendable {
    static let fallback = QuoteItem(text: "Give good things time.")

    /// Your own list, or a fresh random quote on a schedule.
    enum Source: String, Codable, CaseIterable, Identifiable, Sendable {
        case mine, random
        var id: String { rawValue }
        var label: String { self == .mine ? "My quotes" : "Random" }
    }

    enum Every: String, Codable, CaseIterable, Identifiable, Sendable {
        case hour, halfDay, day
        var id: String { rawValue }
        var label: String {
            switch self {
            case .hour: "Every hour"
            case .halfDay: "Every 12 hours"
            case .day: "Every day"
            }
        }
        var short: String {
            switch self {
            case .hour: "hourly"
            case .halfDay: "twice a day"
            case .day: "daily"
            }
        }

        /// Start of the period `date` falls in (local time): on the hour, at 00:00/12:00, or at midnight.
        func periodStart(_ date: Date, cal: Calendar = .current) -> Date {
            switch self {
            case .hour: return cal.dateInterval(of: .hour, for: date)?.start ?? date
            case .day: return cal.startOfDay(for: date)
            case .halfDay:
                let day = cal.startOfDay(for: date)
                let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? day
                return date >= noon ? noon : day
            }
        }

        func nextChange(after date: Date, cal: Calendar = .current) -> Date {
            let start = periodStart(date, cal: cal)
            switch self {
            case .hour: return cal.date(byAdding: .hour, value: 1, to: start) ?? date.addingTimeInterval(3600)
            case .halfDay:
                // Through the calendar, so DST days still change at 12:00 and midnight.
                let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? start
                return start < noon ? noon : (cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: date)) ?? date)
            case .day: return cal.date(byAdding: .day, value: 1, to: start) ?? date.addingTimeInterval(86_400)
            }
        }
    }

    var quotes: [QuoteItem] = [QuoteConfig.fallback]
    var rotation = Rotation()
    var source: Source = .mine
    var every: Every = .day

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        quotes = (try? c.decode(LenientArray<QuoteItem>.self, forKey: .quotes).values) ?? []
        rotation = (try? c.decode(Rotation.self, forKey: .rotation)) ?? Rotation()
        source = (try? c.decode(Source.self, forKey: .source)) ?? .mine
        every = (try? c.decode(Every.self, forKey: .every)) ?? .day
    }

    var nonEmpty: [QuoteItem] { quotes.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } }
}

enum QuotePlugin: WidgetPlugin {
    static let info = PluginInfo(
        kind: "quote",
        title: "Quote",
        blurb: "A line for your day",
        detail: "A favourite line or note,\nrotating through your day.",
        symbol: "quote.opening",
        families: [.systemSmall, .systemMedium, .systemLarge],
        defaultTheme: .sage
    )

    static var defaultConfig: QuoteConfig { QuoteConfig() }

    static var sampleSetup: Setup { setup(name: "Morning notes", config: QuoteConfig(), style: SetupStyle(theme: .sage)) }

    static func content(_ config: QuoteConfig, ctx: RenderContext) -> QuoteView { QuoteView(config: config, ctx: ctx) }

    static func editor(_ config: Binding<QuoteConfig>) -> QuoteEditor { QuoteEditor(config: config) }

    static func summary(_ config: QuoteConfig) -> String? {
        if config.source == .random { return "Random quote, \(config.every.short)" }
        let n = config.nonEmpty.count
        return n == 1 ? "1 quote" : "\(n) quotes"
    }

    /// Random mode: a new quote is looked up when the period changes (or you tap →).
    static func prepare(_ config: QuoteConfig, setupID: UUID, now: Date) async {
        guard config.source == .random else { return }
        await RandomQuote.refreshIfNeeded(setupID, every: config.every, now: now)
    }

    static func refreshDates(_ config: QuoteConfig, setupID: UUID, now: Date) -> [Date] {
        if config.source == .random { return [now, config.every.nextChange(after: now)] }
        return Rotator.refreshDates(config.rotation, count: config.nonEmpty.count, now: now, setupID: setupID)
    }
}

struct QuoteView: View {
    let config: QuoteConfig
    let ctx: RenderContext

    private var face: SetupStyle.Typeface { ctx.look.face }

    private var textSize: CGFloat {
        let base: CGFloat = switch face {
        case .serif: 22
        case .mono: 17
        case .rounded, .hand, .print: 21
        case .pencil: 22
        case .scribble: 24
        case .system: 20
        }
        return switch ctx.family {
        case .systemSmall: base
        case .systemLarge: base * 1.6
        default: base * 1.35
        }
    }

    private var lines: Int { ctx.family == .systemLarge ? 8 : ctx.family == .systemSmall ? 4 : 3 }

    var body: some View {
        let random = config.source == .random
        let _ = RandomQuoteChanges.shared.revision  // redraw the app preview after a look-up
        let quotes = config.nonEmpty.isEmpty ? [QuoteConfig.fallback] : config.nonEmpty
        let q = random ? RandomQuote.current(ctx.setupID, every: config.every, now: ctx.now)
            : quotes[Rotator.index(count: quotes.count, rotation: config.rotation, setupID: ctx.setupID, now: ctx.now)]
        // Hand-drawn already leads with a squiggle; Clean uses a dash instead.
        let attribution = q.author.isEmpty || ctx.look.sketch ? (q.author.isEmpty ? ctx.name : q.author) : "— \(q.author)"
        let markSize: CGFloat = face == .serif ? 56 : 40

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text("\u{201C}")
                    .font(ctx.look.sketch ? AppFonts.hand(markSize * 1.2, weight: 800) : face.font(markSize))
                    .fontWeight(.bold)
                    .foregroundStyle(ctx.look.accent)
                    .background {
                        // Off-register ink print behind the mark, like the logo.
                        if ctx.look.sketch {
                            Text("\u{201C}").font(AppFonts.hand(markSize * 1.2, weight: 800))
                                .foregroundStyle(ctx.look.ink.opacity(0.9)).offset(x: 2.5, y: 2.5)
                        }
                    }
                    .frame(height: face == .serif ? 30 : 24, alignment: .top)
                    .accessibilityHidden(true)
                Spacer()
                if random && ctx.showsBackground {
                    NextButton(setupID: ctx.setupID, foreground: ctx.look.ink2, fill: ctx.look.ink.opacity(0.07), sketch: ctx.look.sketch,
                               ink: ctx.look.ink, intent: .randomQuote)
                } else if quotes.count > 1 && ctx.showsBackground {
                    NextButton(setupID: ctx.setupID, foreground: ctx.look.ink2, fill: ctx.look.ink.opacity(0.07), sketch: ctx.look.sketch, ink: ctx.look.ink)
                }
            }
            Text(face.text(q.text))
                .font(face.font(textSize))
                .tracking(-0.3)
                .lineSpacing(textSize * 0.08)
                .foregroundStyle(ctx.look.ink)
                .lineLimit(lines)
                .minimumScaleFactor(0.6)
                .padding(.top, 8)
            Spacer(minLength: 4)
            HStack(spacing: 6) {
                if ctx.look.sketch {
                    Squiggle().stroke(ctx.look.accent, style: StrokeStyle(lineWidth: 2.2, lineCap: .round)).frame(width: 18, height: 5)
                }
                Text(face.text(attribution))
                    .font(face.isPlayful ? face.words(ctx.family == .systemLarge ? 14 : 12, weight: 600)
                          : .system(size: ctx.family == .systemLarge ? 13 : 11, weight: .semibold))
                    .foregroundStyle(ctx.look.ink2)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct QuoteEditor: View {
    @Binding var config: QuoteConfig
    @State private var finding = false
    @State private var note: String?
    @State private var added = 0

    var body: some View {
        SketchSegmented(options: QuoteConfig.Source.allCases, selection: $config.source.animation(.spring(response: 0.35, dampingFraction: 0.85)),
                        label: \.label)
            .sensoryFeedback(.selection, trigger: config.source)
        if config.source == .random {
            RandomQuoteEditor(every: $config.every)
                .transition(.opacity.combined(with: .move(edge: .top)))
        } else {
            myQuotes
                .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    @ViewBuilder private var myQuotes: some View {
        FormSection("Quotes", footer: "The widget shows the author, or the setup name when there is none.") {
            ForEach($config.quotes) { $quote in
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Quote or note", text: $quote.text, axis: .vertical)
                            .appFont(16)
                            .foregroundStyle(Palette.ink)
                        TextField("Author (optional)", text: $quote.author)
                            .appFont(13)
                            .foregroundStyle(Palette.ink2)
                    }
                    if config.quotes.count > 1 {
                        Button {
                            config.quotes.removeAll { $0.id == quote.id }
                        } label: {
                            Image(systemName: "minus.circle.fill").font(.system(size: 18)).foregroundStyle(.red.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Delete quote")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
            }
            FormButtonRow(title: "Add your own", systemImage: "plus") {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { config.quotes.append(QuoteItem()) }
            }
            Button(action: findQuote) {
                HStack(spacing: 8) {
                    Image(systemName: "dice.fill")
                        .symbolEffect(.bounce, value: added)
                    Text(finding ? "Finding a quote…" : "Get a random quote")
                    Spacer()
                    if finding { ProgressView() }
                }
                .appFont(16, .medium)
                .foregroundStyle(Palette.actionText)
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(finding)
            FormToggleRow("Shuffle", isOn: Binding(
                get: { config.rotation.order != .inOrder },
                set: { config.rotation.order = $0 ? .shuffled : .inOrder }
            ))
        }
        .sensoryFeedback(.success, trigger: added)
        #if DEBUG
        .onAppear {
            if UserDefaults.standard.bool(forKey: "sbRandomMode") { config.source = .random }
            // Dev only: `-sbRandomQuote 1` presses the button for screenshots.
            if UserDefaults.standard.bool(forKey: "sbRandomQuote") && !finding { findQuote() }
        }
        #endif
        if let note {
            Text(note)
                .appFont(13, relativeTo: .caption)
                .foregroundStyle(Palette.ink2)
                .padding(.horizontal, 6)
                .transition(.opacity)
        }
        RotationEditor(rotation: $config.rotation, items: "quotes")
    }

    private func findQuote() {
        finding = true
        note = nil
        Task {
            let (quote, source) = await QuoteLibrary.random(avoiding: config.quotes)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                // Replace a single blank quote instead of leaving it behind.
                if config.quotes.count == 1, config.quotes[0].text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    config.quotes[0] = quote
                } else {
                    config.quotes.append(quote)
                }
                note = source == .builtIn ? "Couldn’t reach the internet, so here’s one from ScreenBee’s own collection." : nil
            }
            added += 1
            finding = false
        }
    }
}

/// Lets the app's preview redraw when a random quote changes.
@MainActor @Observable
final class RandomQuoteChanges {
    static let shared = RandomQuoteChanges()
    var revision = 0
}

/// Random mode: how often the quote changes, today's quote, and "show another".
struct RandomQuoteEditor: View {
    @Binding var every: QuoteConfig.Every
    @Environment(\.setupID) private var setupID
    @State private var finding = false
    @State private var spins = 0

    var body: some View {
        let _ = RandomQuoteChanges.shared.revision
        EditorGroup("New quote") {
            SketchSegmented(options: QuoteConfig.Every.allCases, selection: $every, label: \.label)
        }
        FormSection("Showing now", footer: "ScreenBee looks up a new quote with its author online. Without a connection it picks one from its own collection. Tap → on the widget for another one any time.") {
            if let setupID {
                let q = RandomQuote.current(setupID, every: every, now: .now)
                VStack(alignment: .leading, spacing: 4) {
                    Text(q.text).appFont(16).foregroundStyle(Palette.ink)
                    if !q.author.isEmpty { Text(q.author).appFont(13).foregroundStyle(Palette.ink2) }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
                Button {
                    finding = true
                    Task {
                        await RandomQuote.refresh(setupID, every: every)
                        withAnimation(.easeInOut(duration: 0.25)) { RandomQuoteChanges.shared.revision += 1 }
                        spins += 1
                        finding = false
                        WidgetCenter.shared.reloadTimelines(ofKind: QuotePlugin.info.kind)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "dice.fill").symbolEffect(.bounce, value: spins)
                        Text(finding ? "Finding a quote…" : "Show another now")
                        Spacer()
                        if finding { ProgressView() }
                    }
                    .appFont(16, .medium)
                    .foregroundStyle(Palette.actionText)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(finding)
            }
        }
        .sensoryFeedback(.success, trigger: spins)
        .task(id: setupID) {
            // First time in random mode: look one up so the preview isn't a placeholder.
            guard let setupID else { return }
            await RandomQuote.refreshIfNeeded(setupID, every: every, now: .now)
            RandomQuoteChanges.shared.revision += 1
        }
    }
}

extension EnvironmentValues {
    /// The setup being edited, for editors that keep per-setup state outside the config.
    @Entry var setupID: UUID? = nil
}
