import SwiftUI
import WidgetKit

@main
struct ScreenBeeApp: App {
    @State private var library = Library()
    @State private var state = AppState()
    @State private var calendar = CalendarModel()
    @Environment(\.scenePhase) private var phase

    init() {
        _ = AppFonts.registered
        #if os(iOS)
        StepsStore.watch()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .environment(state)
                .environment(calendar)
                .onAppear { LocalAlerts.schedule(calendar.local) }
                #if os(macOS)
                .frame(minWidth: 440, minHeight: 620)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 980, height: 780)
        #endif
        #if os(iOS)
        .onChange(of: phase) { _, new in
            // Opening the app is a sure moment Health is unlocked: hand the Steps widget a fresh count.
            guard new == .active, library.setups.contains(where: { $0.kind == StepsPlugin.info.kind }) else { return }
            Task {
                await StepsStore.refresh()
                StepsChanges.shared.bump()
                WidgetCenter.shared.reloadTimelines(ofKind: StepsPlugin.info.kind)
            }
        }
        #endif
    }
}

enum WidgetsRoute: Hashable {
    case edit(UUID)
    case calendar(CalendarRoute)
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
    /// My Widgets pushes an editor or a calendar.
    var widgetsPath: [WidgetsRoute] = []

    /// Measured, because it grows with the text size.
    var tabBarHeight: CGFloat = 78

    /// Editors own the whole screen, so the tab bar hides.
    var showsTabBar: Bool {
        switch tab {
        case .gallery: galleryPath.isEmpty
        case .widgets: widgetsPath.isEmpty
        case .settings: true
        }
    }
}
