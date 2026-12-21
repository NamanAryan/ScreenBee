import SwiftUI
#if canImport(UIKit)
import UIKit
typealias PlatformImage = UIImage
typealias PlatformColor = UIColor
#else
import AppKit
typealias PlatformImage = NSImage
typealias PlatformColor = NSColor
#endif

/// The few places where iPhone and Mac differ.
enum Platform {
    #if os(macOS)
    static let isMac = true
    static let device = "Mac"
    static let calendarSettings = "System Settings › Privacy & Security › Calendars"
    /// Privacy settings, where calendar and location access are turned on.
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")
    #else
    static let isMac = false
    static let device = "iPhone"
    static let calendarSettings = "Settings › Apps › ScreenBee › Calendars"
    static let settingsURL = URL(string: UIApplication.openSettingsURLString)
    #endif

    static func image(_ cg: CGImage) -> PlatformImage {
        #if os(macOS)
        NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        #else
        UIImage(cgImage: cg)
        #endif
    }

    static func jpeg(_ cg: CGImage, quality: CGFloat) -> Data? {
        #if os(macOS)
        NSBitmapImageRep(cgImage: cg).representation(using: .jpeg, properties: [.compressionFactor: quality])
        #else
        UIImage(cgImage: cg).jpegData(compressionQuality: quality)
        #endif
    }

    static func color(_ r: Double, _ g: Double, _ b: Double) -> PlatformColor {
        #if os(macOS)
        NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
        #else
        UIColor(red: r, green: g, blue: b, alpha: 1)
        #endif
    }

    /// A colour that follows light / dark mode.
    static func dynamic(light: PlatformColor, dark: PlatformColor) -> Color {
        #if os(macOS)
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light })
        #else
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
        #endif
    }

    static func rgba(_ color: Color) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        #if os(macOS)
        (NSColor(color).usingColorSpace(.sRGB) ?? .black).getRed(&r, green: &g, blue: &b, alpha: &a)
        #else
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        #endif
        return (r, g, b)
    }
}

extension Image {
    init(platformImage: PlatformImage) {
        #if os(macOS)
        self.init(nsImage: platformImage)
        #else
        self.init(uiImage: platformImage)
        #endif
    }
}

extension View {
    /// The app draws its own bars: hide the system navigation bar (iPhone) or window toolbar (Mac).
    func hidesSystemBar() -> some View {
        #if os(macOS)
        self.navigationBarBackButtonHidden()
        #else
        self.toolbar(.hidden, for: .navigationBar)
        #endif
    }

    /// Mac: keeps forms a readable column in a wide window, centred.
    func readableWidth(_ width: CGFloat = 720) -> some View {
        #if os(macOS)
        self.frame(maxWidth: width).frame(maxWidth: .infinity)
        #else
        self
        #endif
    }

    func inlineTitle() -> some View {
        #if os(macOS)
        self
        #else
        self.navigationBarTitleDisplayMode(.inline)
        #endif
    }

    func alwaysSearchable(text: Binding<String>, prompt: String) -> some View {
        #if os(macOS)
        self.searchable(text: text, prompt: prompt)
        #else
        self.searchable(text: text, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
        #endif
    }
}
