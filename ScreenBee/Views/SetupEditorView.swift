import PhotosUI
import SwiftUI
import WidgetKit

/// Full-screen editor: live preview stage, then Content / Style / Layout tabs.
/// A local draft drives the preview; Save commits, Back discards.
struct SetupEditorView: View {
    enum Tab: String, CaseIterable, Identifiable {
        case content, style, layout
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
    }

    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State var setup: Setup
    let isNew: Bool
    let backTitle: String
    /// Runs after saving a new setup (instead of a plain dismiss).
    var onSaved: (() -> Void)? = nil

    @State private var original: Setup?
    @State private var tab: Tab = .content
    @State private var family: WidgetFamily = .systemSmall
    @State private var confirmDiscard = false
    @State private var saved = 0

    private var plugin: (any WidgetPlugin.Type)? { Plugins.plugin(for: setup.kind) }
    private var info: PluginInfo? { plugin?.info }

    private var isValid: Bool {
        !setup.name.trimmingCharacters(in: .whitespaces).isEmpty && (plugin?.anyIsValid(setup) ?? true)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PreviewStage(setup: setup, families: info?.families ?? [.systemSmall], family: $family)
                    // Lock Screen widgets have no styles: iOS tints them.
                    if info?.lockScreen != true {
                        SketchSegmented(options: Tab.allCases, selection: $tab, label: \.label, font: AppFonts.hand(17, weight: 650))
                    }
                    Group {
                        switch tab {
                        case .content: contentTab
                        case .style:
                            StyleTab(style: $setup.style, allowsPhoto: info?.photoBackground ?? false)
                            if let plugin { plugin.anyStyleEditor($setup).id("pluginStyle") }
                        case .layout: layoutTab
                        }
                    }
                    .id(tab)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 12)), removal: .opacity))
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
                .readableWidth(640)
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: tab)
            }
            .scrollDismissesKeyboard(.interactively)
            #if DEBUG
            .task {
                // Dev only: `-sbEditorScroll 1` scrolls to the widget's own Style controls.
                guard UserDefaults.standard.bool(forKey: "sbEditorScroll") else { return }
                try? await Task.sleep(for: .milliseconds(600))
                proxy.scrollTo("pluginStyle", anchor: .top)
            }
            #endif
            }
        }
        .background(Palette.canvas)
        .hidesSystemBar()
        .navigationBarBackButtonHidden()
        .sensoryFeedback(.success, trigger: saved)
        .onAppear {
            if original == nil { original = setup }
            if let first = info?.families.first, !(info?.families.contains(family) ?? true) { family = first }
            #if DEBUG
            if let t = UserDefaults.standard.string(forKey: "sbEditorTab").flatMap(Tab.init(rawValue:)) { tab = t }
            // `-sbFamily 2` opens the preview on the widget's third size.
            let i = UserDefaults.standard.integer(forKey: "sbFamily")
            if let f = info?.families, f.indices.contains(i), i > 0 { family = f[i] }
            #endif
        }
        .confirmationDialog("Discard your changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        }
    }

    // MARK: Bars

    private var topBar: some View {
        ZStack {
            Text(info?.title ?? "Widget")
                .handFont(21, weight: 700, relativeTo: .headline)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button {
                    if setup != original { confirmDiscard = true } else { dismiss() }
                } label: {
                    HStack(spacing: 2) {
                        Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold))
                        Text(backTitle).handFont(16, weight: 600, relativeTo: .body).lineLimit(1)
                    }
                    .fixedSize()
                    .foregroundStyle(Palette.ink)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SquishStyle(scale: 0.92))
                .accessibilityLabel("Back to \(backTitle)")
                Spacer()
                Button(action: save) {
                    Text("Save")
                        .handFont(16, weight: 700, relativeTo: .body)
                        .padding(.horizontal, 18)
                        .frame(height: 36)
                }
                .buttonStyle(SketchButtonStyle(radius: 12))
                .disabled(!isValid)
                .opacity(isValid ? 1 : 0.45)
                .padding(.trailing, 3)
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    // MARK: Tabs

    @ViewBuilder private var contentTab: some View {
        FormSection {
            FormTextRow("Name", text: $setup.name)
        }
        if let plugin { plugin.anyEditor($setup).environment(\.setupID, setup.id) }
    }

    @ViewBuilder private var layoutTab: some View {
        if let plugin { plugin.anyLayoutEditor($setup) }
        if info?.fullBleed == false {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionLabel("Padding")
                    Spacer()
                    Text("\(Int(setup.style.padding)) pt").appFont(14, .semibold).foregroundStyle(Palette.ink)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: setup.style.padding)
                }
                Slider(value: $setup.style.padding, in: SetupStyle.paddingRange, step: 1)
                    .tint(Palette.honey)
                    .padding(.horizontal, 4)
                    .accessibilityLabel("Padding")
                    .accessibilityValue("\(Int(setup.style.padding)) points")
            }
        }
        Text("iOS sets the corner shape of every widget, so corners can’t be changed.")
            .appFont(13, relativeTo: .caption)
            .foregroundStyle(Palette.ink2)
            .padding(.horizontal, 4)
    }

    private func save() {
        library.save(setup)
        original = setup
        saved += 1
        if isNew, let onSaved { onSaved() } else { dismiss() }
    }
}

/// Stage with the live preview and an S / M / L picker. Changes animate.
private struct PreviewStage: View {
    let setup: Setup
    let families: [WidgetFamily]
    @Binding var family: WidgetFamily

    private var scale: CGFloat {
        switch family {
        case .systemMedium: 0.86
        case .systemLarge: 0.62
        case .accessoryCircular: 1.6
        case .accessoryRectangular: 1.3
        default: 1
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            WidgetPreview(setup: setup, family: family, scale: scale)
                .id(family)
                .transition(.scale(scale: 0.85).combined(with: .opacity))
                .animation(.easeInOut(duration: 0.25), value: setup.style)
                .accessibilityLabel("\(family.label) preview")
            if families.count > 1 {
                SketchSegmented(options: families, selection: $family, label: { $0.label }, font: AppFonts.hand(14, weight: 650))
                    .frame(width: families.count > 3 ? 350 : (families.contains(where: \.isAccessory) ? 300 : 230))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .frame(minHeight: 250)
        .sketchCard(fill: Palette.bed, back: Palette.honey.opacity(0.55), radius: 26, seed: 31, offset: CGSize(width: 4, height: 5))
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: family)
    }
}

/// Theme tiles, colour dots, background and typeface.
private struct StyleTab: View {
    @Binding var style: SetupStyle
    let allowsPhoto: Bool

    @State private var pickedPhoto: PhotosPickerItem?
    @State private var importing = false
    @State private var showColorPicker = false

    private var isCustomAccent: Bool {
        !Palette.swatches.contains { $0.hex.caseInsensitiveCompare(style.accentHex) == .orderedSame }
    }

    var body: some View {
        EditorGroup("Look") {
            SketchSegmented(options: SetupStyle.Finish.allCases, selection: Binding(
                get: { style.finish },
                set: { new in
                    style.finish = new
                    // Each look has its own fonts: keep the pick inside the new look's set.
                    if style.typeface.isPlayful != (new == .sketch) {
                        style.typeface = SetupStyle.Typeface.options(for: new)[0]
                    }
                }
            ), label: \.label)
        }
        EditorGroup("Mode") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 7), spacing: 10) {
                ForEach(Array(SetupStyle.Theme.allCases.enumerated()), id: \.element) { i, theme in
                    themeTile(theme, seed: UInt64(i) &+ 70)
                }
            }
            .sensoryFeedback(.selection, trigger: style.theme)
        }
        EditorGroup("Accent") {
            HStack(spacing: 6) {
                ForEach(Array(Palette.swatches.enumerated()), id: \.element.hex) { i, swatch in
                    let on = swatch.hex.caseInsensitiveCompare(style.accentHex) == .orderedSame
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { style.accentHex = swatch.hex }
                    } label: {
                        ColorDot(fill: RGB(hex: swatch.hex).color, selected: on, seed: UInt64(i) &+ 80)
                    }
                    .buttonStyle(SquishStyle(scale: 0.85))
                    .accessibilityLabel(swatch.name)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
                customAccent
            }
            .sensoryFeedback(.selection, trigger: style.accentHex)
        }
        EditorGroup("Background") {
            SketchSegmented(options: SetupStyle.Background.allCases.filter { allowsPhoto || $0 != .photo },
                            selection: $style.background, label: \.label)
            if style.background == .photo && allowsPhoto {
                let photo = style.photo, busy = importing
                FormSection {
                    PhotosPicker(selection: $pickedPhoto, matching: .images) {
                        ChoosePhotoLabel(photo: photo, busy: busy)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 8)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: style.background)
        .onChange(of: pickedPhoto) {
            guard let item = pickedPhoto else { return }
            pickedPhoto = nil
            importing = true
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let name = await PhotoStore.importImage(data) {
                    style.photo = name
                }
                importing = false
            }
        }
        EditorGroup("Typeface") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                ForEach(Array(SetupStyle.Typeface.options(for: style.finish).enumerated()), id: \.element) { i, face in
                    let on = style.typeface == face
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { style.typeface = face }
                    } label: {
                        VStack(spacing: 4) {
                            Text("Aa").font(face.font(24)).foregroundStyle(Palette.ink).frame(height: 30)
                            Text(face.label).appFont(11, .medium).foregroundStyle(Palette.ink2).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 66)
                        .sketchCard(radius: 14, seed: UInt64(i) &+ 90, line: 1.4, offset: .zero)
                        .drawOnRing(on, radius: 14)
                    }
                    .buttonStyle(SquishStyle(scale: 0.92))
                    .accessibilityLabel(face.label)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: style.typeface)
        }
    }

    private func themeTile(_ theme: SetupStyle.Theme, seed: UInt64) -> some View {
        let on = style.theme == theme
        func look(_ t: SetupStyle.Theme) -> WidgetLook {
            var s = style
            s.theme = t
            if s.background == .photo { s.background = .solid }
            return WidgetLook.make(style: s, allowPhoto: false)
        }
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { style.theme = theme }
        } label: {
            VStack(spacing: 6) {
                Group {
                    if theme == .auto {
                        // Half light, half dark.
                        look(.paper).background.overlay {
                            look(.ink).background
                                .mask(LinearGradient(stops: [.init(color: .clear, location: 0.5), .init(color: .black, location: 0.5)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                        }
                    } else {
                        look(theme).background
                    }
                }
                .frame(height: 40)
                .clipShape(SketchRect(radius: 11, seed: seed))
                .overlay(SketchRect(radius: 11, seed: seed).stroke(Palette.ink, lineWidth: 1.4))
                .drawOnRing(on, radius: 11, inset: -3, seed: seed &+ 1)
                .scaleEffect(on ? 1.06 : 1)
                Text(theme.label)
                    .appFont(11, on ? .bold : .medium)
                    .foregroundStyle(on ? Palette.ink : Palette.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .buttonStyle(SquishStyle(scale: 0.9))
        .accessibilityLabel("\(theme.label) mode")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    #if os(macOS)
    /// The Mac's colour panel; updates live as you pick.
    private var customAccent: some View {
        ColorPicker("Custom colour", selection: Binding(
            get: { RGB(hex: style.accentHex).color },
            set: { style.accentHex = $0.hexString }
        ), supportsOpacity: false)
        .labelsHidden()
        .overlay { ColorDot(fill: isCustomAccent ? RGB(hex: style.accentHex).color : nil, selected: isCustomAccent, seed: 99).allowsHitTesting(false) }
    }
    #else
    private var customAccent: some View {
        Button { showColorPicker = true } label: {
            ColorDot(fill: isCustomAccent ? RGB(hex: style.accentHex).color : nil, selected: isCustomAccent, seed: 99)
        }
        .buttonStyle(SquishStyle(scale: 0.85))
        .accessibilityLabel("Custom colour")
        .sheet(isPresented: $showColorPicker) {
            ColorPickerSheet(hex: $style.accentHex)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .ignoresSafeArea()
        }
    }
    #endif
}

#if os(iOS)
/// Apple's full colour picker; updates live as you pick.
private struct ColorPickerSheet: UIViewControllerRepresentable {
    @Binding var hex: String

    func makeUIViewController(context: Context) -> UIColorPickerViewController {
        let vc = UIColorPickerViewController()
        vc.supportsAlpha = false
        vc.selectedColor = RGB(hex: hex).platformColor
        vc.title = "Accent colour"
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: UIColorPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(hex: $hex) }

    final class Coordinator: NSObject, UIColorPickerViewControllerDelegate {
        let hex: Binding<String>
        init(hex: Binding<String>) { self.hex = hex }

        func colorPickerViewController(_ vc: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
            hex.wrappedValue = Color(uiColor: color).hexString
        }
    }
}

#endif

private struct ChoosePhotoLabel: View {
    let photo: String?
    let busy: Bool

    var body: some View {
        HStack(spacing: 12) {
            if let photo { PhotoThumb(name: photo).frame(width: 36, height: 36) }
            Text(photo == nil ? "Choose photo" : "Change photo").handFont(16, weight: 650, relativeTo: .body)
            Spacer()
            if busy { ProgressView() }
        }
        .foregroundStyle(Palette.actionText)
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

/// Hand-drawn colour dot; the ring draws itself in when selected. Nil fill = custom (+).
private struct ColorDot: View {
    let fill: Color?
    let selected: Bool
    let seed: UInt64

    var body: some View {
        ZStack {
            SketchCircle(wobble: 0.06, seed: seed &+ 1)
                .trim(from: 0, to: selected ? 1 : 0)
                .stroke(Palette.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .frame(width: 42, height: 42)
                .animation(.easeOut(duration: 0.3), value: selected)
            if let fill {
                SketchCircle(seed: seed).fill(fill).frame(width: 30, height: 30)
                    .overlay(SketchCircle(seed: seed).stroke(Palette.ink, lineWidth: 1.4))
                    .scaleEffect(selected ? 1.08 : 1)
            } else {
                SketchCircle(seed: seed).stroke(Palette.ink2, style: StrokeStyle(lineWidth: 1.4, dash: [3, 2.5])).frame(width: 30, height: 30)
                Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.ink2)
            }
        }
        .frame(width: 44, height: 46)
        .contentShape(Rectangle())
    }
}
