import SwiftUI

struct MyWidgetsView: View {
    @Environment(Library.self) private var library
    @Environment(AppState.self) private var state

    private var subtitle: String {
        switch library.setups.count {
        case 0: "Nothing here yet."
        case 1: "One widget, kept on this phone."
        default: "\(library.setups.count) widgets, kept on this phone."
        }
    }

    var body: some View {
        @Bindable var state = state
        NavigationStack(path: $state.widgetsPath) {
            Group {
                if library.setups.isEmpty {
                    VStack(spacing: 0) {
                        ScreenHeader(title: "My Widgets", subtitle: subtitle).padding(.top, 10)
                        emptyState.padding(.top, 40)
                        Spacer()
                    }
                } else {
                    list
                }
            }
            .clearsTabBar()
            .background(Palette.canvas)
            .hidesSystemBar()
            .navigationDestination(for: WidgetsRoute.self) { route in
                switch route {
                case .edit(let id):
                    if let setup = library.setups.first(where: { $0.id == id }) {
                        SetupEditorView(setup: setup, isNew: false, backTitle: state.widgetsPath.count > 1 ? "Calendar" : "My Widgets")
                            // A new editor per setup: jumping from one setup to another (e.g. a widget tap) must not keep the old one's draft.
                            .id(setup.id)
                    }
                case .calendar(let r):
                    CalendarScreen(route: r)
                }
            }
            #if DEBUG
            .onAppear {
                // Dev only: `-sbEditOne 1` opens the first setup for screenshots.
                if UserDefaults.standard.bool(forKey: "sbEditOne"), let id = library.setups.first?.id { state.widgetsPath = [.edit(id)] }
            }
            #endif
        }
        .tint(Palette.ink)
    }

    private var list: some View {
        rows.readableWidth()
    }

    private var rows: some View {
        List {
            ScreenHeader(title: "My Widgets", subtitle: subtitle)
                .padding(.top, 8)
                .padding(.bottom, 14)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

            ForEach(library.setups) { setup in
                Button { state.widgetsPath.append(primaryRoute(setup)) } label: { row(setup) }
                    .buttonStyle(SquishStyle(scale: 0.97))
                    .hoverDelete { library.delete([setup.id]) }
                    .listRowInsets(EdgeInsets(top: 7, leading: 22, bottom: 7, trailing: 24))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity), removal: .opacity))
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) { library.delete([setup.id]) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                    .contextMenu {
                        if setup.kind == CalendarPlugin.info.kind {
                            Button("Customize widget", systemImage: "slider.horizontal.3") { state.widgetsPath.append(.edit(setup.id)) }
                        }
                        Button("Duplicate", systemImage: "plus.square.on.square") { library.duplicate(setup) }
                        Button("Delete", systemImage: "trash", role: .destructive) { library.delete([setup.id]) }
                    }
                    .accessibilityActions {
                        Button("Duplicate") { library.duplicate(setup) }
                        Button("Delete") { library.delete([setup.id]) }
                    }
            }

            VStack(alignment: .leading, spacing: 22) {
                HoneyButton(title: "New widget", systemImage: "plus") { state.tab = .gallery }
                    .fixedSize()
                Text(Platform.isMac
                     ? "Right-click a widget on your desktop, choose Edit, then pick a setup. Right-click a row here to duplicate or delete it."
                     : "Long-press your Home Screen, tap Edit Widget, then pick a setup.")
                    .appFont(12.5, relativeTo: .caption)
                    .foregroundStyle(Palette.ink2)
                    .lineSpacing(3)
            }
            .padding(.top, 16)
            .padding(.bottom, 24)
            .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 0, trailing: 24))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .animation(.default, value: library.setups)
    }

    /// Calendar setups open the calendar; Customize is in its top bar and the context menu.
    private func primaryRoute(_ setup: Setup) -> WidgetsRoute {
        setup.kind == CalendarPlugin.info.kind ? .calendar(CalendarRoute(setupID: setup.id)) : .edit(setup.id)
    }

    private func row(_ setup: Setup) -> some View {
        let plugin = Plugins.plugin(for: setup.kind)
        let detail = Plugins.iPhoneOnly(setup.kind)
            ? "Steps · iPhone only"
            : [plugin?.info.title ?? setup.kind, plugin?.anySummary(setup)].compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: 14) {
            WidgetPreview(setup: setup, scale: 56.0 / 158.0)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(setup.name).handFont(19, weight: 700, relativeTo: .title3).foregroundStyle(Palette.ink).lineLimit(1)
                Text(detail).appFont(13).foregroundStyle(Palette.ink2).lineLimit(1)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.ink2)
        }
        .padding(10)
        .padding(.trailing, 6)
        .sketchCard(radius: 18, seed: setup.id.uuidString.utf8.reduce(7) { $0 &* 31 &+ UInt64($1) })
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(setup.kind == CalendarPlugin.info.kind ? "Open calendar" : "Edit setup")
    }

    private var emptyState: some View {
        VStack(spacing: 0) {
            BeeMark(height: 120, bobbing: true)
            Text("No widgets yet")
                .handFont(28, weight: 800, relativeTo: .title)
                .foregroundStyle(Palette.ink)
                .padding(.top, 22)
            Text("Pick one in the Gallery and make it yours.")
                .appFont(15)
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.center)
                .padding(.top, 6)
            HoneyButton(title: "Browse Gallery", systemImage: "square.grid.2x2.fill") { state.tab = .gallery }
                .fixedSize()
                .padding(.top, 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }
}

extension View {
    /// Mac: a small cross on the top-left corner while the pointer is over the row.
    @ViewBuilder func hoverDelete(_ action: @escaping () -> Void) -> some View {
        #if os(macOS)
        modifier(HoverDelete(action: action))
        #else
        self
        #endif
    }
}

#if os(macOS)
private struct HoverDelete: ViewModifier {
    let action: () -> Void
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topLeading) {
                if hovering {
                    Button(action: action) {
                        Image(systemName: "xmark")
                            .font(.system(size: 6.5, weight: .black))
                            .foregroundStyle(Palette.ink)
                            .frame(width: 14, height: 14)
                            .background(Palette.surface, in: Circle())
                            .overlay(Circle().stroke(Palette.ink, lineWidth: 1.1))
                            .padding(4)
                            .contentShape(Circle())
                    }
                    .buttonStyle(SquishStyle(scale: 0.85))
                    .offset(x: -9, y: -9)
                    .help("Delete")
                    .accessibilityLabel("Delete")
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .onHover { h in withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { hovering = h } }
    }
}
#endif
