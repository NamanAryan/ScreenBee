import SwiftUI
import WidgetKit

/// Draws a setup exactly as the Home Screen widget, at reference size × scale.
struct WidgetPreview: View {
    let setup: Setup
    var family: WidgetFamily = .systemSmall
    var scale: CGFloat = 1

    var body: some View {
        if Plugins.plugin(for: setup.kind)?.info.ticks == true {
            TimelineView(.everyMinute) { preview(now: $0.date) }
        } else {
            preview(now: .now)
        }
    }

    @ViewBuilder private func preview(now: Date) -> some View {
        if family.isAccessory {
            lockPreview(now: now)
        } else if Plugins.plugin(for: setup.kind)?.info.lockScreen == true {
            LockScreenCard(setup: setup, now: now)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: 158 * scale, height: 158 * scale, alignment: .topLeading)
        } else {
            homePreview(now: now)
        }
    }

    /// One Lock Screen widget, white on a dark wallpaper as iOS shows it.
    private func lockPreview(now: Date) -> some View {
        let size = family.previewSize
        return SetupContent(setup: setup, family: family, now: now)
            .frame(width: size.width, height: size.height)
            .foregroundStyle(.white)
            .padding(14)
            .background(LockScreenCard.wallpaper, in: .rect(cornerRadius: 22, style: .continuous))
            .environment(\.colorScheme, .dark)
            .environment(\.dynamicTypeSize, .large)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: (size.width + 28) * scale, height: (size.height + 28) * scale, alignment: .topLeading)
    }

    private func homePreview(now: Date) -> some View {
        let size = family.previewSize
        let look = SetupContent.look(for: setup)
        return SetupContent(setup: setup, family: family, now: now)
            .frame(width: size.width, height: size.height)
            .background(look.background)
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
            .forcedScheme(look.scheme)
            .environment(\.dynamicTypeSize, .large)  // widgets render at fixed size
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
    }
}

#if os(iOS)
/// Gallery and My Widgets card for a Lock Screen widget: a tiny Lock Screen with the widget under the time.
struct LockScreenCard: View {
    static let wallpaper = LinearGradient(colors: [RGB(hex: "#3B3550").color, RGB(hex: "#1C1A26").color], startPoint: .top, endPoint: .bottom)

    let setup: Setup
    let now: Date

    var body: some View {
        VStack(spacing: 6) {
            SetupContent(setup: setup, family: .accessoryInline, now: now)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .opacity(0.85)
            Text(now, format: .dateTime.hour().minute())
                .font(.system(size: 42, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            SetupContent(setup: setup, family: .accessoryCircular, now: now)
                .frame(width: 60, height: 60)
        }
        .foregroundStyle(.white)
        .padding(12)
        .frame(width: 158, height: 158)
        .background(Self.wallpaper)
        .clipShape(.rect(cornerRadius: 22, style: .continuous))
        .environment(\.colorScheme, .dark)
        .environment(\.dynamicTypeSize, .large)
    }
}
#else
/// No Lock Screen widgets on the Mac.
struct LockScreenCard: View {
    static let wallpaper = Color.black
    let setup: Setup
    let now: Date
    var body: some View { EmptyView() }
}
#endif
