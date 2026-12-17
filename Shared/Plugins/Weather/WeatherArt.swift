import SwiftUI
import WidgetKit

/// Hand-drawn sun, moon, clouds and whatever falls out of them. Fills a square.
struct WeatherArt: View {
    let sky: Sky
    let isDay: Bool
    let look: WidgetLook
    @Environment(\.widgetRenderingMode) private var mode

    private var flat: Bool { mode != .fullColor }

    var body: some View {
        GeometryReader { g in
            let d = min(g.size.width, g.size.height)
            ZStack {
                switch sky {
                case .clear:
                    orb(d * (isDay ? 0.92 : 0.7))
                case .partly:
                    orb(d * 0.62).offset(x: d * 0.17, y: -d * 0.17)
                    cloud(d, width: 0.76).offset(x: -d * 0.08, y: d * 0.15)
                case .cloudy:
                    cloud(d, width: 0.5).offset(x: d * 0.2, y: -d * 0.17)
                    cloud(d, width: 0.82).offset(x: -d * 0.04, y: d * 0.08)
                case .fog:
                    cloud(d, width: 0.8).offset(y: -d * 0.12)
                    ForEach(0..<2, id: \.self) { i in
                        Squiggle().stroke(look.ink2, style: line(d))
                            .frame(width: d * 0.66, height: d * 0.07)
                            .offset(x: d * (i == 0 ? -0.05 : 0.06), y: d * (0.26 + 0.14 * Double(i)))
                    }
                case .drizzle, .rain, .snow, .storm:
                    cloud(d, width: 0.84).offset(y: -d * 0.12)
                    falling(d)
                }
            }
            .frame(width: d, height: d)
            .position(x: g.size.width / 2, y: g.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func line(_ d: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: max(1.2, d * 0.028), lineCap: .round, lineJoin: .round)
    }

    private var outline: Color { look.sketch ? look.ink : look.ink.opacity(0.55) }

    private var water: Color {
        if flat { return look.ink }
        return look.scheme == .dark ? RGB(hex: "#9CCBF5").color : RGB(hex: "#3E84C6").color
    }

    /// Clouds are white paper by day and stay pale on dark modes; see-through where colours are flattened.
    private var paper: Color {
        if flat { return look.ink.opacity(0.35) }
        return look.scheme == .dark ? RGB(hex: "#D9DDE6").color : .white
    }

    @ViewBuilder private func orb(_ d: CGFloat) -> some View {
        if isDay {
            ZStack {
                SketchCircle(wobble: look.sketch ? 0.04 : 0, seed: 8).fill(sun)
                    .overlay(SketchCircle(wobble: look.sketch ? 0.04 : 0, seed: 8).stroke(outline, style: line(d)))
                    .frame(width: d * 0.52, height: d * 0.52)
                ForEach(0..<8, id: \.self) { i in
                    Capsule().fill(look.sketch ? look.ink : sun)
                        .frame(width: max(1.3, d * 0.035), height: d * (i.isMultiple(of: 2) ? 0.13 : 0.09))
                        .offset(y: -d * 0.41)
                        .rotationEffect(.degrees(Double(i) * 45 + (look.sketch ? Double(i % 3) * 3 : 0)))
                }
            }
            .frame(width: d, height: d)
        } else {
            Crescent().fill(sun).overlay(Crescent().stroke(outline, style: line(d)))
                .frame(width: d * 0.8, height: d * 0.8)
                .frame(width: d, height: d)
        }
    }

    /// The sun takes the accent, except where that would be ink (Honey mode).
    private var sun: Color {
        if flat { return look.ink.opacity(0.7) }
        return look.accent == look.ink ? RGB(hex: "#FFF1B8").color : look.accent
    }

    private func cloud(_ d: CGFloat, width: CGFloat) -> some View {
        Cloud().fill(paper).overlay(Cloud().stroke(outline, style: line(d)))
            .frame(width: d * width, height: d * width * 0.66)
    }

    @ViewBuilder private func falling(_ d: CGFloat) -> some View {
        switch sky {
        case .snow:
            ForEach(0..<3, id: \.self) { i in
                Snowflake().stroke(water, style: line(d))
                    .frame(width: d * 0.15, height: d * 0.15)
                    .offset(x: d * (Double(i) - 1) * 0.24, y: d * (i == 1 ? 0.39 : 0.31))
            }
        case .storm:
            Bolt().fill(sun).overlay(Bolt().stroke(look.ink, style: line(d)))
                .frame(width: d * 0.26, height: d * 0.4)
                .offset(x: d * 0.02, y: d * 0.28)
            drop(d, x: -0.25, y: 0.3, length: 0.15)
            drop(d, x: 0.28, y: 0.3, length: 0.15)
        default:
            let light = sky == .drizzle
            ForEach(0..<3, id: \.self) { i in
                drop(d, x: (Double(i) - 1) * 0.22, y: i == 1 ? 0.38 : 0.31, length: light ? 0.07 : 0.17)
            }
        }
    }

    private func drop(_ d: CGFloat, x: CGFloat, y: CGFloat, length: CGFloat) -> some View {
        Capsule().fill(water)
            .frame(width: max(1.6, d * 0.045), height: d * length)
            .rotationEffect(.degrees(14))
            .offset(x: d * x, y: d * y)
    }
}

/// The logo bee, who opens an umbrella when it's wet.
struct WeatherBee: View {
    let wet: Bool
    let look: WidgetLook

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                if wet {
                    // Stick from the top of the umbrella to the bee's hand.
                    Path { p in
                        p.move(to: CGPoint(x: w * 0.6, y: h * 0.1))
                        p.addQuadCurve(to: CGPoint(x: w * 0.66, y: h * 0.76), control: CGPoint(x: w * 0.6, y: h * 0.4))
                    }
                    .stroke(look.ink, style: StrokeStyle(lineWidth: max(1.4, h * 0.022), lineCap: .round))
                }
                if let img = BeeMark.small {
                    Image(uiImage: img).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFit()
                        .frame(height: h * (wet ? 0.66 : 0.8))
                        .position(x: w * 0.46, y: h * (wet ? 0.66 : 0.55))
                }
                if wet {
                    Umbrella().fill(umbrella)
                        .overlay(Umbrella().stroke(look.ink, style: StrokeStyle(lineWidth: max(1.4, h * 0.02), lineJoin: .round)))
                        .frame(width: w * 0.92, height: h * 0.34)
                        .rotationEffect(.degrees(6))
                        .position(x: w * 0.54, y: h * 0.21)
                }
            }
        }
        .aspectRatio(0.82, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private var umbrella: Color { look.accent == look.ink ? RGB(hex: "#E8553D").color : look.accent }
}

// MARK: - Shapes

private func point(_ r: CGRect, _ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + r.width * x, y: r.minY + r.height * y) }

private struct Cloud: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { point(r, x, y) }
        var path = Path()
        path.move(to: p(0.2, 0.97))
        path.addCurve(to: p(0.23, 0.46), control1: p(-0.04, 0.98), control2: p(-0.02, 0.44))
        path.addCurve(to: p(0.62, 0.28), control1: p(0.2, -0.02), control2: p(0.54, -0.1))
        path.addCurve(to: p(0.82, 0.52), control1: p(0.74, 0.18), control2: p(0.86, 0.32))
        path.addCurve(to: p(0.8, 0.97), control1: p(1.05, 0.5), control2: p(1.04, 0.98))
        path.addQuadCurve(to: p(0.2, 0.97), control: p(0.5, 1.02))
        path.closeSubpath()
        return path
    }
}

private struct Bolt: Shape {
    func path(in r: CGRect) -> Path {
        var path = Path()
        path.addLines([point(r, 0.62, 0), point(r, 0.05, 0.58), point(r, 0.46, 0.56), point(r, 0.3, 1), point(r, 0.95, 0.38), point(r, 0.52, 0.4)])
        path.closeSubpath()
        return path
    }
}

private struct Snowflake: Shape {
    func path(in r: CGRect) -> Path {
        var path = Path()
        for i in 0..<3 {
            let a = CGFloat(i) * .pi / 3 + .pi / 2
            let (dx, dy) = (cos(a) * r.width / 2, sin(a) * r.height / 2)
            path.move(to: CGPoint(x: r.midX - dx, y: r.midY - dy))
            path.addLine(to: CGPoint(x: r.midX + dx, y: r.midY + dy))
        }
        return path
    }
}

private struct Umbrella: Shape {
    func path(in r: CGRect) -> Path {
        var path = Path()
        path.move(to: point(r, 0, 0.92))
        path.addCurve(to: point(r, 1, 0.92), control1: point(r, 0.08, -0.28), control2: point(r, 0.92, -0.28))
        for i in 0..<3 {
            let to = 1 - CGFloat(i + 1) / 3
            path.addQuadCurve(to: point(r, to, 0.92), control: point(r, to + 1.0 / 6, 0.62))
        }
        path.closeSubpath()
        return path
    }
}
