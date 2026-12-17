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

    var quotes: [QuoteItem] = [QuoteConfig.fallback]
    var rotation = Rotation()

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        quotes = (try? c.decode(LenientArray<QuoteItem>.self, forKey: .quotes).values) ?? []
        rotation = (try? c.decode(Rotation.self, forKey: .rotation)) ?? Rotation()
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
        let n = config.nonEmpty.count
        return n == 1 ? "1 quote" : "\(n) quotes"
    }

    static func refreshDates(_ config: QuoteConfig, setupID: UUID, now: Date) -> [Date] {
        Rotator.refreshDates(config.rotation, count: config.nonEmpty.count, now: now, setupID: setupID)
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
        let quotes = config.nonEmpty.isEmpty ? [QuoteConfig.fallback] : config.nonEmpty
        let q = quotes[Rotator.index(count: quotes.count, rotation: config.rotation, setupID: ctx.setupID, now: ctx.now)]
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
                if quotes.count > 1 && ctx.showsBackground {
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
