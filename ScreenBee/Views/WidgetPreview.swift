import SwiftUI
import WidgetKit

/// Draws a setup exactly as the Home Screen widget, at reference size × scale.
struct WidgetPreview: View {
    let setup: Setup
    var family: WidgetFamily = .systemSmall
    var scale: CGFloat = 1

    var body: some View {
        let size = family.previewSize
        let look = SetupContent.look(for: setup)
        SetupContent(setup: setup, family: family)
            .frame(width: size.width, height: size.height)
            .background(look.background)
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
            .forcedScheme(look.scheme)
            .environment(\.dynamicTypeSize, .large)  // widgets render at fixed size
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
    }
}
