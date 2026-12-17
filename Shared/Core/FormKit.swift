import SwiftUI

/// Fixed-size type that still follows Dynamic Type in the app.
struct ScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    init(size: CGFloat, weight: Font.Weight, design: Font.Design, relativeTo: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: relativeTo)
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: design))
    }
}

extension View {
    func appFont(_ size: CGFloat, _ weight: Font.Weight = .regular, design: Font.Design = .default, relativeTo: Font.TextStyle = .body) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design, relativeTo: relativeTo))
    }
}

/// A rounded card of rows with a 13 pt header and optional footer, as in the editor handoff.
struct FormSection<Content: View>: View {
    let title: String?
    let footer: String?
    let content: Content

    init(_ title: String? = nil, footer: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { SectionLabel(title) }
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows.indices, id: \.self) { i in
                        rows[i]
                        if i < rows.count - 1 {
                            Rectangle().fill(Palette.ink.opacity(0.1)).frame(height: 1).padding(.horizontal, 16)
                        }
                    }
                }
            }
            .sketchCard(radius: 16, seed: (title ?? "").utf8.reduce(5381) { $0 &* 33 &+ UInt64($1) })
            if let footer {
                Text(footer).appFont(12.5, relativeTo: .caption).foregroundStyle(Palette.ink2).lineSpacing(2).padding(.horizontal, 6)
            }
        }
    }
}

/// Label on the left, value/control on the right.
struct FormRow<Trailing: View>: View {
    let label: String
    let trailing: Trailing

    init(_ label: String, @ViewBuilder trailing: () -> Trailing) {
        self.label = label
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(label).appFont(16).foregroundStyle(Palette.ink)
            Spacer(minLength: 8)
            trailing.appFont(15).foregroundStyle(Palette.ink2)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
    }
}

struct FormTextRow: View {
    let label: String
    @Binding var text: String

    init(_ label: String, text: Binding<String>) {
        self.label = label
        _text = text
    }

    var body: some View {
        FormRow(label) {
            TextField(label, text: $text).multilineTextAlignment(.trailing)
        }
    }
}

/// Full-width text field (e.g. Name).
struct FormField: View {
    let placeholder: String
    @Binding var text: String

    init(_ placeholder: String, text: Binding<String>) {
        self.placeholder = placeholder
        _text = text
    }

    var body: some View {
        TextField(placeholder, text: $text)
            .appFont(16)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
    }
}

struct FormToggleRow: View {
    let label: String
    @Binding var isOn: Bool

    init(_ label: String, isOn: Binding<Bool>) {
        self.label = label
        _isOn = isOn
    }

    var body: some View {
        Toggle(isOn: $isOn) { Text(label).appFont(16).foregroundStyle(Palette.ink) }
            .tint(Palette.honey)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
    }
}

/// A tappable row in action colour.
struct FormButtonRow: View {
    let title: String
    let systemImage: String
    var role: ButtonRole? = nil
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                Text(title)
                Spacer()
            }
            .appFont(16, .medium)
            .foregroundStyle(role == .destructive ? Color.red : Palette.actionText)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Hand-lettered label above a group.
struct SectionLabel: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .handFont(17, weight: 650, relativeTo: .headline)
            .foregroundStyle(Palette.ink)
            .padding(.leading, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A labelled group without a card (tiles, swatches, sliders).
struct EditorGroup<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(title)
            content
        }
    }
}

/// Shantell Sans that still follows Dynamic Type.
struct HandFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    let weight: CGFloat

    init(size: CGFloat, weight: CGFloat, relativeTo: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: relativeTo)
        self.weight = weight
    }

    func body(content: Content) -> some View {
        content.font(AppFonts.hand(size, weight: weight))
    }
}

extension View {
    /// Hand-lettered type for titles, labels and buttons.
    func handFont(_ size: CGFloat, weight: CGFloat = 700, relativeTo: Font.TextStyle = .title) -> some View {
        modifier(HandFont(size: size, weight: weight, relativeTo: relativeTo))
    }

    /// Hand-drawn ring for the selected tile.
    func selectionRing(_ on: Bool, radius: CGFloat) -> some View {
        drawOnRing(on, radius: radius)
    }
}
