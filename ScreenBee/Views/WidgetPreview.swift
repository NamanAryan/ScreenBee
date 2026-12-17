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

    private func preview(now: Date) -> some View {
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
