import SwiftUI
import WidgetKit

struct StepsConfig: Codable, Hashable, Sendable {
    static let goals = 1_000...100_000

    var goal = 10_000
    /// No soft disc behind the ring: just the ring on the wallpaper.
    var transparent = false
    /// Fixed count for the Gallery sample. Real setups read Health.
    var sample: Int?

    init(goal: Int = 10_000, sample: Int? = nil) {
        self.goal = goal
        self.sample = sample
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        goal = (try? c.decode(Int.self, forKey: .goal)).map { min(max($0, Self.goals.lowerBound), Self.goals.upperBound) } ?? 10_000
        sample = try? c.decodeIfPresent(Int.self, forKey: .sample)
        transparent = (try? c.decode(Bool.self, forKey: .transparent)) ?? false
    }
}

enum StepsPlugin: WidgetPlugin {
    static let info = PluginInfo(
        kind: "steps",
        title: "Steps",
        blurb: "Your steps today, on any screen.",
        detail: "A ring that fills as you walk\ntowards your daily goal.",
        symbol: "shoeprints.fill",
        families: [.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline],
        defaultTheme: .mint
    )

    static var defaultConfig: StepsConfig { StepsConfig() }
    static var sampleSetup: Setup { setup(name: "Steps", config: StepsConfig(sample: 6_240)) }

    static func content(_ config: StepsConfig, ctx: RenderContext) -> StepsView { StepsView(config: config, ctx: ctx) }
    static func editor(_ config: Binding<StepsConfig>) -> StepsEditor { StepsEditor(config: config) }

    static func summary(_ config: StepsConfig) -> String? { "Goal \(config.goal.formatted())" }

    static func prepare(_ config: StepsConfig, setupID: UUID, now: Date) async { await StepsStore.refresh(now: now) }

    /// Now, when the refresh button hides again, and midnight so the count starts again even if iOS is slow to refresh.
    static func refreshDates(_ config: StepsConfig, setupID: UUID, now: Date) -> [Date] {
        var dates = [now]
        if let hide = StepsReveal.until(setupID), hide > now { dates.append(hide) }
        let today = Calendar.current.startOfDay(for: now)
        if let midnight = Calendar.current.date(byAdding: .day, value: 1, to: today) { dates.append(midnight) }
        return dates
    }

    /// iOS decides in the end; asking every 5 minutes keeps the count close when it has refreshes to spare.
    static func reloadDate(_ config: StepsConfig, now: Date) -> Date? { now.addingTimeInterval(5 * 60) }
}

/// Lock Screen views. iOS tints them, so they use plain primary/secondary styles.
struct StepsView: View {
    @Environment(\.widgetRenderingMode) private var mode
    let config: StepsConfig
    let ctx: RenderContext

    private var steps: Int {
        _ = StepsChanges.shared.count
        return config.sample ?? StepsStore.steps(now: ctx.now)
    }
    private var progress: Double { min(Double(steps) / Double(max(config.goal, 1)), 1) }
    private var reached: Bool { steps >= config.goal }

    var body: some View {
        Group {
            switch ctx.family {
            case .systemSmall, .systemMedium: StepsHomeView(config: config, ctx: ctx, steps: steps)
            case .accessoryRectangular: lockTap(rectangle)
            case .accessoryInline: inline
            default: lockTap(circle)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(steps.formatted()) of \(config.goal.formatted()) steps")
    }

    @Environment(\.widgetLinksEnabled) private var interactive

    /// Lock Screen: one tap reads Health, a double tap opens the setup. iOS asks to unlock first.
    @ViewBuilder private func lockTap(_ content: some View) -> some View {
        if interactive {
            Button(intent: StepsLockTapIntent(ctx.setupID)) { content }.buttonStyle(.plain)
        } else {
            content
        }
    }

    private var circle: some View {
        ZStack {
            if !config.transparent {
                if mode == .vibrant { AccessoryWidgetBackground() } else { Circle().fill(.white.opacity(0.16)) }
            }
            Circle()
                .stroke(.primary.opacity(0.25), lineWidth: 5)
                .padding(4)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(.primary, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(4)
                .widgetAccentable()
            VStack(spacing: 0) {
                Image(systemName: reached ? "checkmark" : info.symbol)
                    .font(.system(size: 11, weight: .bold))
                Text(Self.short(steps))
                    .font(number(17))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
        }
    }

    private var rectangle: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Image(systemName: info.symbol).font(.system(size: 13, weight: .semibold))
                Text(steps.formatted())
                    .font(number(24))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("steps").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.25))
                    Capsule().fill(.primary)
                        .frame(width: max(g.size.width * progress, progress > 0 ? 6 : 0))
                        .widgetAccentable()
                }
            }
            .frame(height: 6)
            Text(reached ? "Goal reached!" : "\((config.goal - steps).formatted()) to go")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var inline: some View {
        Text("\(Image(systemName: reached ? "checkmark.circle" : info.symbol)) \(steps.formatted()) / \(Self.short(config.goal)) steps")
    }

    private var info: PluginInfo { StepsPlugin.info }

    /// The count in the setup's font: hand-lettered for Hand-drawn, SF for Clean.
    private func number(_ size: CGFloat) -> Font {
        let face = ctx.look.face
        if face.isPlayful { return face.words(size, weight: 750) }
        return .system(size: size, weight: .bold, design: face == .rounded ? .rounded : (face == .serif ? .serif : (face == .mono ? .monospaced : .default)))
    }

    /// 6,240 → "6.2k" only when it wouldn't fit.
    static func short(_ n: Int) -> String {
        n < 10_000 ? n.formatted() : (Double(n) / 1000).formatted(.number.precision(.fractionLength(0...1))) + "k"
    }
}

/// Lets the app's previews redraw after a new count is read.
@MainActor @Observable
final class StepsChanges {
    static let shared = StepsChanges()
    var count = 0
    func bump() { count += 1 }
}

struct StepsEditor: View {
    @Binding var config: StepsConfig
    @Environment(\.scenePhase) private var phase
    @State private var today: Int?
    @State private var needsAsking = false

    private static let presets = [5_000, 8_000, 10_000, 12_000]

    var body: some View {
        FormSection("Goal", footer: "Steps a day. The ring fills as you get there.") {
            FormRow("Daily goal") {
                TextField("10,000", value: Binding(
                    get: { config.goal },
                    set: { config.goal = min(max($0, StepsConfig.goals.lowerBound), StepsConfig.goals.upperBound) }
                ), format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
            }
            HStack(spacing: 8) {
                ForEach(Self.presets, id: \.self) { g in
                    Button { config.goal = g } label: {
                        Text("\(g / 1000)k")
                            .appFont(14, .semibold)
                            .foregroundStyle(config.goal == g ? Palette.actionText : Palette.ink2)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(config.goal == g ? Palette.honey.opacity(0.35) : Palette.ink.opacity(0.05), in: .rect(cornerRadius: 10))
                    }
                    .buttonStyle(SquishStyle(scale: 0.94))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        FormSection(footer: "Lock Screen circle: just the ring on your wallpaper, without the soft circle behind it.") {
            FormToggleRow("Transparent", isOn: $config.transparent)
        }
        FormSection("Health", footer: "Steps come from the Health app. iPhone keeps Health locked while the phone is, so the widget shows the count from when you last unlocked. Home Screen: tap once to show ↻, then tap ↻ to update now. Lock Screen: tap to update. Double-tap either to open this setup.") {
            if !StepsStore.isAvailable {
                FormRow("Health") { Text("Not on this device") }
            } else if needsAsking {
                FormButtonRow(title: "Allow reading steps", systemImage: "heart") {
                    Task {
                        _ = await StepsStore.requestAccess()
                        await load()
                    }
                }
            } else {
                FormRow("Today so far") { Text(today.map { $0.formatted() } ?? "…") }
            }
        }
        .task { await load() }
        .onChange(of: phase) { _, new in if new == .active { Task { await load() } } }
        if !needsAsking, today == 0 {
            Text("Still 0? Open Health › Profile › Apps › ScreenBee and turn on Steps.")
                .appFont(12.5, relativeTo: .caption)
                .foregroundStyle(Palette.ink2)
                .padding(.horizontal, 6)
        }
    }

    private func load() async {
        let ask = await StepsStore.needsAsking()
        let n = ask ? nil : await StepsStore.refresh()
        withAnimation {
            needsAsking = ask
            today = n
        }
        StepsChanges.shared.bump()
        if !ask {
            StepsStore.watch()
            WidgetCenter.shared.reloadTimelines(ofKind: StepsPlugin.info.kind)
        }
    }
}
