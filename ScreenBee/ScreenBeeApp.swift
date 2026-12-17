import SwiftUI

@main
struct ScreenBeeApp: App {
    @State private var library = Library()
    @State private var state = AppState()

    init() { _ = AppFonts.registered }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .environment(state)
        }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case gallery, widgets, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .gallery: "Gallery"
        case .widgets: "My Widgets"
        case .settings: "Settings"
        }
    }

    var icon: String {
        switch self {
        case .gallery: "square.grid.2x2.fill"
        case .widgets: "heart.fill"
        case .settings: "gearshape.fill"
        }
    }
}

@MainActor @Observable
final class AppState {
    var tab: AppTab = .gallery
    /// Kinds: the Gallery pushes a new draft editor.
    var galleryPath: [String] = []
    /// Setup ids: My Widgets pushes the editor.
    var widgetsPath: [UUID] = []

    /// Editors own the whole screen, so the tab bar hides.
    var showsTabBar: Bool {
        switch tab {
        case .gallery: galleryPath.isEmpty
        case .widgets: widgetsPath.isEmpty
        case .settings: true
        }
    }
}
