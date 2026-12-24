import SwiftUI
import WidgetKit

struct GalleryView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private var columns: [GridItem] {
        #if os(macOS)
        // As many cards as fit the window.
        return [GridItem(.adaptive(minimum: 158, maximum: 158), spacing: 22, alignment: .topLeading)]
        #else
        // One column once captions no longer fit two.
        return typeSize >= .accessibility1
            ? [GridItem(.flexible(), alignment: .leading)]
            : [GridItem(.fixed(158), spacing: 22, alignment: .topLeading), GridItem(.fixed(158), alignment: .topLeading)]
        #endif
    }

    var body: some View {
        @Bindable var state = state
        NavigationStack(path: $state.galleryPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenHeader(title: "Gallery", subtitle: "Tap a widget to make your own.")
                        .padding(.top, 8)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 30) {
                        ForEach(Array(Plugins.infos.enumerated()), id: \.element.id) { i, info in
                            NavigationLink(value: info.kind) { card(info, index: i) }
                                .buttonStyle(SquishStyle())
                                .opacity(appeared ? 1 : 0)
                                .offset(y: appeared ? 0 : 24)
                                .animation(.spring(response: 0.5, dampingFraction: 0.75).delay(Double(i) * 0.07), value: appeared)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 26)
                    .padding(.bottom, 28)
                }
            }
            .clearsTabBar()
            .background(Palette.canvas)
            .navigationTitle("Gallery")
            .hidesSystemBar()
            .navigationDestination(for: String.self) { kind in
                SetupEditorView(setup: Plugins.newSetup(for: kind), isNew: true, backTitle: "Gallery") {
                    state.galleryPath = []
                    state.tab = .widgets
                }
                .id(kind)
            }
            .onAppear { appeared = true }
            .transaction { if reduceMotion { $0.animation = nil } }
        }
        .tint(Palette.ink)
    }

    private func card(_ info: PluginInfo, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            WidgetPreview(setup: Plugins.sample(for: info.kind))
                .background {
                    // Sticker shadow, slightly off-register.
                    SketchRect(radius: 24, seed: UInt64(index) &+ 60).fill(Palette.ink.opacity(0.12)).offset(x: 4, y: 5)
                }
                .rotationEffect(.degrees(index.isMultiple(of: 2) ? -1.2 : 1.2))
            VStack(alignment: .leading, spacing: 2) {
                Text(info.title)
                    .handFont(19, weight: 700, relativeTo: .title3)
                    .foregroundStyle(Palette.ink)
                Text(info.blurb)
                    .appFont(13, relativeTo: .caption)
                    .foregroundStyle(Palette.ink2)
                    .lineLimit(2)
            }
            .padding(.leading, 2)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(info.title). \(info.blurb)")
        .accessibilityHint("Creates a \(info.title) widget")
    }
}
