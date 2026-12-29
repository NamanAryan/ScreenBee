import AppIntents
import SwiftUI
import WidgetKit

/// Home Screen sizes: a ring, and on medium the week as bars. Uses the setup's style like every other widget.
struct StepsHomeView: View {
    @Environment(\.widgetLinksEnabled) private var interactive
    let config: StepsConfig
    let ctx: RenderContext
    let steps: Int

    private var look: WidgetLook { ctx.look }
    private var face: SetupStyle.Typeface { look.face }
    private var seed: UInt64 { SketchSeed.of(ctx.setupID) }
    private var progress: Double { min(Double(steps) / Double(max(config.goal, 1)), 1) }
    private var reached: Bool { steps >= config.goal }
    private var revealed: Bool { interactive && StepsReveal.isShown(ctx.setupID, at: ctx.now) }

    private var week: [Int] {
        if let sample = config.sample { return [4_200, 8_100, 10_300, 6_900, 12_000, 7_600, sample] }
        return StepsStore.week(now: ctx.now)
    }

    var body: some View {
        Group {
            if interactive {
                // One tap shows the refresh button; it hides again after a few seconds.
                Button(intent: StepsRevealIntent(ctx.setupID)) { layout }.buttonStyle(.plain)
            } else {
                layout
            }
        }
        .overlay(alignment: .topTrailing) {
            if revealed {
                Button(intent: StepsRefreshIntent(ctx.setupID)) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(look.onAccent)
                        .frame(width: 30, height: 30)
                        .background(look.accent, in: Circle())
                        .overlay { if look.sketch { SketchCircle(wobble: 0.06, seed: seed &+ 9).stroke(look.ink.opacity(0.8), lineWidth: 1.3) } }
                }
                .buttonStyle(.plain)
                .transition(.scale(scale: 0.5).combined(with: .opacity))
                .accessibilityLabel("Refresh steps")
            }
        }
    }

    @ViewBuilder private var layout: some View {
        if ctx.family == .systemMedium {
            HStack(spacing: 16) {
                ring(118, line: 11)
                VStack(alignment: .leading, spacing: 6) {
                    caption
                    Spacer(minLength: 0)
                    bars
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(spacing: 8) {
                ring(98, line: 10)
                caption
            }
        }
    }

    // MARK: Pieces

    private func text(_ size: CGFloat, _ weight: CGFloat = 600) -> Font {
        face.isPlayful ? face.words(size, weight: weight) : .system(size: size, weight: weight > 650 ? .bold : .semibold, design: design)
    }

    private var design: Font.Design {
        switch face {
        case .rounded: .rounded
        case .serif: .serif
        case .mono: .monospaced
        default: .default
        }
    }

    private var circle: AnyShape { look.sketch ? AnyShape(SketchCircle(wobble: 0.035, seed: seed)) : AnyShape(Circle()) }

    private func ring(_ d: CGFloat, line: CGFloat) -> some View {
        ZStack {
            circle.stroke(look.line, lineWidth: line)
            circle.trim(from: 0, to: max(0.02, progress))
                .stroke(look.accent, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if look.sketch { circle.stroke(look.ink.opacity(0.75), lineWidth: 1.2).padding(-line / 2) }
            VStack(spacing: 0) {
                Image(systemName: reached ? "checkmark" : StepsPlugin.info.symbol)
                    .font(.system(size: d * 0.11, weight: .bold))
                    .foregroundStyle(look.accentInk)
                Text(steps.formatted())
                    .font(text(d * 0.22 * face.numberScale, 750))
                    .foregroundStyle(look.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(steps)))
                Text("of \(StepsView.short(config.goal))")
                    .font(text(max(9, d * 0.09)))
                    .foregroundStyle(look.ink2)
                    .lineLimit(1)
            }
            .padding(.horizontal, line + 6)
        }
        .frame(width: d, height: d)
        .widgetAccentable()
    }

    private var caption: some View {
        Text(reached ? "Goal reached!" : "\((config.goal - steps).formatted()) to go")
            .font(text(13, 650))
            .foregroundStyle(reached ? look.accentInk : look.ink2)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    /// Seven days, today last and in the accent colour; a dashed line marks the goal.
    private var bars: some View {
        let days = week
        let top = Double(max(days.max() ?? 0, config.goal)) * 1.08
        let letters = Self.dayLetters(now: ctx.now)
        return VStack(spacing: 3) {
            GeometryReader { g in
                let goalY = g.size.height * (1 - Double(config.goal) / top)
                ZStack(alignment: .bottom) {
                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(days.indices, id: \.self) { i in
                            let h = max(3, g.size.height * Double(days[i]) / top)
                            bar(today: i == days.count - 1, met: days[i] >= config.goal, seed: UInt64(i))
                                .frame(height: h)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: goalY))
                        p.addLine(to: CGPoint(x: g.size.width, y: goalY))
                    }
                    .stroke(look.ink2.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            HStack(spacing: 5) {
                ForEach(letters.indices, id: \.self) { i in
                    Text(letters[i])
                        .font(text(9, i == letters.count - 1 ? 750 : 600))
                        .foregroundStyle(i == letters.count - 1 ? look.ink : look.ink2)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: 74)
    }

    private func bar(today: Bool, met: Bool, seed s: UInt64) -> some View {
        let shape = look.sketch ? AnyShape(SketchRect(radius: 3, wobble: 0.8, seed: seed &+ s)) : AnyShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        return shape
            .fill(today ? look.accent : (met ? look.accent.opacity(0.55) : look.line))
            .overlay { if look.sketch && today { shape.stroke(look.ink.opacity(0.7), lineWidth: 1) } }
    }

    /// One letter per day for the last 7 days, today last.
    static func dayLetters(now: Date) -> [String] {
        let cal = Calendar.current
        let symbols = cal.veryShortWeekdaySymbols
        return (0..<7).map { back in
            let day = cal.date(byAdding: .day, value: back - 6, to: now) ?? now
            return symbols[cal.component(.weekday, from: day) - 1]
        }
    }
}
