import CoreText
import SwiftUI
import UIKit

/// sRGB colour with the maths the handoff needs (mixing, WCAG contrast).
struct RGB: Hashable, Sendable {
    var r: Double, g: Double, b: Double

    static let white = RGB(r: 1, g: 1, b: 1)
    static let black = RGB(r: 0, g: 0, b: 0)

    init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    init(hex: String, fallback: RGB = RGB(r: 0.96, g: 0.72, b: 0)) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { self = fallback; return }
        r = Double((v >> 16) & 0xFF) / 255
        g = Double((v >> 8) & 0xFF) / 255
        b = Double(v & 0xFF) / 255
    }

    /// `t` = fraction of `other`.
    func mixed(with other: RGB, _ t: Double) -> RGB {
        RGB(r: r + (other.r - r) * t, g: g + (other.g - g) * t, b: b + (other.b - b) * t)
    }

    var luminance: Double {
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    func contrast(_ other: RGB) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    var color: Color { Color(.sRGB, red: r, green: g, blue: b) }
    var uiColor: UIColor { UIColor(red: r, green: g, blue: b, alpha: 1) }
}

extension Color {
    /// sRGB hex of a picked colour (clamped).
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ x: CGFloat) -> Int { Int((min(max(x, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }
}

/// App chrome colours, taken from the logo: ink outlines, honey, warm white (light / dark).
enum Palette {
    static let canvas = dynamic("#FFFEFA", "#191815")
    /// Cards and form sections.
    static let surface = dynamic("#FFFFFF", "#24231F")
    static let ink = dynamic("#1E1B16", "#F4EFE4")
    static let ink2 = dynamic("#5F5A50", "#B5AFA2")
    static let ink3 = dynamic("#8A8476", "#8C8677")
    static let separator = dynamic("#E6E2D8", "#3A3833")
    /// Preview stage and soft fills.
    static let bed = dynamic("#F6F3EA", "#2A2925")
    /// Links and row actions (honey dark enough to read).
    static let actionText = dynamic("#8A5F00", "#F6C445")
    static let honey = RGB(hex: "#F6C445").color
    /// Off-register shadow behind sketch outlines.
    static let shadow = dynamic("#F6C445", "#8A6A14")
    static let onHoney = RGB(hex: "#1E1B16").color

    /// Accent swatches in the editor.
    static let swatches: [(name: String, hex: String)] = [
        ("Honey", "#F5B700"), ("Coral", "#E8553D"), ("Lavender", "#B9A6E8"),
        ("Sage", "#9DC3A5"), ("Sky", "#7FB7E6"), ("Ink", "#1E1B16"),
    ]

    static func dynamic(_ light: String, _ dark: String) -> Color {
        dynamic(RGB(hex: light), RGB(hex: dark))
    }

    static func dynamic(_ light: RGB, _ dark: RGB) -> Color {
        let l = light.uiColor, d = dark.uiColor
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? d : l })
    }

    static func dynamic(_ light: Color, _ dark: Color) -> Color {
        let l = UIColor(light), d = UIColor(dark)
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? d : l })
    }
}

/// Resolved colours and type for one widget, from its style.
struct WidgetLook: Sendable {
    var solid: Color
    var gradient: [Color]
    var useGradient: Bool
    var ink: Color
    var ink2: Color
    /// Accent fill: today marker, progress, quote mark.
    var accent: Color
    /// Text on `accent`.
    var onAccent: Color
    /// Icon well behind the countdown glyph.
    var well: Color
    /// Hairlines and empty progress.
    var line: Color
    var photo: String?
    var face: SetupStyle.Typeface
    var padding: CGFloat
    /// Hand-drawn finish: ink outlines and wobbly shapes, like the app.
    var sketch: Bool
    var scheme: ColorScheme?
    /// Some widgets let you fade their background.
    var backgroundOpacity: Double = 1

    // Older names used by widget views.
    var accentInk: Color { accent }
    var disc: Color { accent }
    var onDisc: Color { onAccent }
    var track: Color { line }

    @MainActor var background: some View { WidgetBackground(look: self) }

    private struct ThemeColors {
        let solid: String, top: String, bottom: String, ink: String, ink2: String
        let well: Color, line: Color, dark: Bool
    }

    private static func light(_ solid: String, ink: String, ink2: String) -> ThemeColors {
        ThemeColors(solid: solid, top: solid, bottom: solid, ink: ink, ink2: ink2,
                    well: .white.opacity(0.55), line: RGB(hex: ink).color.opacity(0.14), dark: false)
    }

    private static func dark(_ solid: String, ink: String, ink2: String) -> ThemeColors {
        ThemeColors(solid: solid, top: solid, bottom: solid, ink: ink, ink2: ink2,
                    well: .white.opacity(0.12), line: .white.opacity(0.18), dark: true)
    }

    private static func colors(_ t: SetupStyle.Theme) -> ThemeColors {
        let inkLine = RGB(hex: "#1E1B16").color
        switch t {
        case .honey: return ThemeColors(solid: "#F6C445", top: "#FBDD7E", bottom: "#F4BE3A", ink: "#1E1B16", ink2: "#5A4410", well: .white.opacity(0.5), line: inkLine.opacity(0.18), dark: false)
        case .auto, .paper: return ThemeColors(solid: "#FFFEFA", top: "#FFFFFF", bottom: "#F2F0EA", ink: "#1E1B16", ink2: "#635E54", well: inkLine.opacity(0.06), line: inkLine.opacity(0.13), dark: false)
        case .ink: return ThemeColors(solid: "#1F1E1B", top: "#2B2A26", bottom: "#161513", ink: "#F4EFE4", ink2: "#ABA597", well: .white.opacity(0.09), line: .white.opacity(0.15), dark: true)
        case .sage: return ThemeColors(solid: "#E3EDDD", top: "#EEF4EA", bottom: "#D3E3CB", ink: "#1F2A22", ink2: "#52625A", well: .white.opacity(0.55), line: RGB(hex: "#1F2A22").color.opacity(0.15), dark: false)
        case .mist: return ThemeColors(solid: "#E8EFF4", top: "#F1F5F8", bottom: "#D6E3EC", ink: "#1B2128", ink2: "#5A6571", well: .white.opacity(0.55), line: RGB(hex: "#1B2128").color.opacity(0.13), dark: false)
        case .peach: return light("#FFE3CF", ink: "#2B1A10", ink2: "#77482A")
        case .lilac: return light("#E9E0FA", ink: "#221A33", ink2: "#5B4D77")
        case .sky: return light("#DCEBFB", ink: "#13233A", ink2: "#475C77")
        case .mint: return light("#D8F3E6", ink: "#12291F", ink2: "#40665A")
        case .bubblegum: return light("#FFD6E8", ink: "#331423", ink2: "#7A4460")
        case .cherry: return dark("#A82830", ink: "#FFFFFF", ink2: "#FFEAEA")
        case .navy: return dark("#1C2541", ink: "#F1F4FA", ink2: "#A9B4CC")
        case .cocoa: return dark("#3B2A22", ink: "#F6EDE6", ink2: "#D6C4B8")
        }
    }

    /// `allowPhoto` is false for widget types that never take a photo background.
    /// `system` = no background (StandBy): follow the system colours.
    static func make(style: SetupStyle, allowPhoto: Bool = true, system: Bool = false) -> WidgetLook {
        let a = RGB(hex: style.accentHex)
        let photo = allowPhoto && !system ? style.backgroundPhoto : nil
        let darkInk = RGB(hex: "#1E1B16")
        // Honey on honey disappears: use ink instead.
        let accentRGB = style.theme == .honey && photo == nil && style.accentHex.caseInsensitiveCompare(SetupStyle.defaultAccent) == .orderedSame
            ? darkInk : a
        let onAccent: Color = accentRGB.contrast(darkInk) >= 4.5 ? darkInk.color : .white

        func build(_ c: ThemeColors) -> WidgetLook {
            // Gradient runs from a lighter tint into the accent, so it reads clearly against Solid.
            let base = RGB(hex: c.solid)
            let top = c.dark ? base.mixed(with: .white, 0.07) : base.mixed(with: .white, 0.6)
            let bottom = base.mixed(with: a, c.dark ? 0.22 : 0.3)
            return WidgetLook(
                solid: base.color,
                gradient: [top.color, bottom.color],
                useGradient: style.background != .solid,
                ink: RGB(hex: c.ink).color, ink2: RGB(hex: c.ink2).color,
                accent: accentRGB.color, onAccent: onAccent,
                well: c.well, line: c.line,
                photo: photo, face: style.typeface, padding: style.padding,
                sketch: style.finish == .sketch,
                scheme: c.dark ? .dark : .light
            )
        }

        var look: WidgetLook
        if style.theme == .auto {
            // Light and Dark, switching with the phone.
            let l = build(colors(.paper)), d = build(colors(.ink))
            look = l
            look.solid = Palette.dynamic(l.solid, d.solid)
            look.gradient = zip(l.gradient, d.gradient).map { Palette.dynamic($0, $1) }
            look.ink = Palette.dynamic(l.ink, d.ink)
            look.ink2 = Palette.dynamic(l.ink2, d.ink2)
            look.well = Palette.dynamic(l.well, d.well)
            look.line = Palette.dynamic(l.line, d.line)
            look.scheme = nil
        } else {
            look = build(colors(style.theme))
        }
        if photo != nil {
            look.ink = .white
            look.ink2 = .white.opacity(0.85)
            look.well = .white.opacity(0.22)
            look.line = .white.opacity(0.35)
            look.scheme = .dark
        }
        if system {
            look.ink = .primary
            look.ink2 = .secondary
            look.well = .clear
            look.line = Color.primary.opacity(0.2)
            look.scheme = nil
        }
        return look
    }
}

/// Theme fill, or a photo with a bottom scrim.
struct WidgetBackground: View {
    let look: WidgetLook
    var maxPixel: CGFloat = 1100

    var body: some View {
        fill.opacity(look.backgroundOpacity)
    }

    @ViewBuilder private var fill: some View {
        if let name = look.photo, let image = PhotoStore.load(name, maxPixel: maxPixel) {
            ZStack {
                Color.black
                    .overlay { Image(uiImage: image).resizable().scaledToFill() }
                    .clipped()
                LinearGradient(stops: [.init(color: .clear, location: 0.4), .init(color: .black.opacity(0.5), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
        } else if look.useGradient {
            LinearGradient(colors: look.gradient, startPoint: .topLeading, endPoint: .bottomTrailing)
        } else {
            look.solid
        }
    }
}

// MARK: - Fonts

enum AppFonts {
    /// Registers the bundled fonts once per process (app and widget extension).
    static let registered: Void = {
        for name in ["InstrumentSerif-Regular", "Nunito", "JetBrainsMono-SemiBold", "ShantellSans",
                     "Gaegu-Bold", "Caveat", "PatrickHand-Regular"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }()

    /// Shantell Sans, a marker hand: weight 300–800, extra informal and a little bounce.
    static func hand(_ size: CGFloat, weight: CGFloat = 700) -> Font {
        _ = registered
        func tag(_ s: String) -> Int { s.utf8.reduce(0) { $0 << 8 | Int($1) } }
        let variations: [Int: CGFloat] = [tag("wght"): weight, tag("INFM"): 100, tag("BNCE"): 40]
        let desc = CTFontDescriptorCreateWithAttributes([
            kCTFontNameAttribute: "ShantellSans-Light",
            kCTFontVariationAttribute: variations,
        ] as CFDictionary)
        return Font(CTFontCreateWithFontDescriptor(desc, size, nil))
    }
}

extension SetupStyle.Typeface {
    /// Display face for numbers and headlines.
    func font(_ size: CGFloat) -> Font {
        _ = AppFonts.registered
        switch self {
        case .system: return .system(size: size, weight: .bold)
        case .hand: return AppFonts.hand(size, weight: 700)
        case .pencil: return .custom("Gaegu-Bold", fixedSize: size * 1.12)
        case .scribble: return .custom("CaveatRoman-Bold", fixedSize: size * 1.22)
        case .print: return .custom("PatrickHand-Regular", fixedSize: size * 1.08)
        case .serif: return .custom("InstrumentSerif-Regular", fixedSize: size)
        case .rounded: return .custom("Nunito-ExtraBold", fixedSize: size)
        case .mono: return .custom("JetBrainsMono-SemiBold", fixedSize: size)
        }
    }

    /// Serif runs small; mono runs wide.
    var numberScale: CGFloat {
        switch self {
        case .serif: 1.2
        case .system, .rounded, .hand, .pencil, .scribble, .print: 1
        case .mono: 0.86
        }
    }

    /// Hand-lettered fonts space curly apostrophes badly ("There’ s"), so they get straight ones.
    func text(_ s: String) -> String {
        isPlayful ? s.replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "‘", with: "'") : s
    }

    /// Small words (labels, dates) in this face; `weight` only matters for Marker.
    func words(_ size: CGFloat, weight: CGFloat = 600) -> Font {
        self == .hand ? AppFonts.hand(size, weight: weight) : font(size)
    }
}

extension View {
    @ViewBuilder func forcedScheme(_ scheme: ColorScheme?) -> some View {
        if let scheme { environment(\.colorScheme, scheme) } else { self }
    }
}

// MARK: - Small shapes shared by widgets

/// A straight line drawn dotted with `.stroke(style:)`.
struct DottedLine: Shape {
    var vertical = false
    func path(in r: CGRect) -> Path {
        var p = Path()
        if vertical {
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        } else {
            p.move(to: CGPoint(x: r.minX, y: r.midY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
        }
        return p
    }
}

extension Shape {
    func dotted(_ color: Color) -> some View {
        stroke(color, style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [1, 3.5]))
    }
}

struct ProgressTrack: View {
    let value: Double
    let fill: Color
    let track: Color
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: max(height, g.size.width * value))
            }
        }
        .frame(height: height)
    }
}
