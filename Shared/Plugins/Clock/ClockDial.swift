import SwiftUI
import UIKit
import WidgetKit

/// A round clock face with hands: plain, the bee's, or a flower. Fills the square it's given.
struct ClockDial: View {
    let face: ClockConfig.Face
    let numerals: ClockConfig.Numerals
    let time: ClockTime
    let look: WidgetLook
    let seed: UInt64
    @Environment(\.widgetRenderingMode) private var mode

    /// Tinted Home Screens and grey desktops flatten colours, so fills there stay see-through.
    private var flat: Bool { mode != .fullColor }

    var body: some View {
        GeometryReader { g in
            let d = min(g.size.width, g.size.height)
            ZStack {
                switch face {
                case .flower: flower(d)
                case .bee: rim(d); hexMarks(d); trail(d)
                default: rim(d); ticks(d)
                }
                if face != .flower { numbers(d) }
                hands(d)
            }
            .frame(width: d, height: d)
            .position(x: g.size.width / 2, y: g.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func circle(_ s: UInt64, wobble: CGFloat = 0.02) -> AnyShape {
        look.sketch ? AnyShape(SketchCircle(wobble: wobble, seed: seed &+ s)) : AnyShape(Circle())
    }

    /// Keeps a hand readable where it crosses a petal or number.
    private var halo: Color {
        if flat || look.scheme == nil && look.ink == .primary { return .clear }
        return look.photo != nil ? .black.opacity(0.4) : look.solid
    }

    /// The dial itself: whiter than the widget on light modes.
    private var plate: Color {
        if flat || look.ink == .primary { return look.well }
        switch look.scheme {
        case .light: return .white.opacity(0.55)
        case .dark: return look.well
        default: return Palette.dynamic(.white.opacity(0.55), .white.opacity(0.09))
        }
    }

    /// Petals for the other hours. An ink accent (Honey mode) would turn muddy, so those are pale instead.
    private var petal: Color { look.accent == look.ink ? look.well : look.accent.opacity(0.28) }

    // MARK: Faces

    private func rim(_ d: CGFloat) -> some View {
        ZStack {
            if look.sketch {
                // Colour printed off-register, like the logo.
                circle(1).fill(look.accent.opacity(flat ? 0.18 : 0.45)).offset(x: d * 0.022, y: d * 0.028)
                if !flat && look.photo == nil { circle(1).fill(look.solid) }
            }
            circle(1).fill(plate)
            circle(1).stroke(look.sketch ? look.ink : look.line, lineWidth: look.sketch ? max(1.6, d * 0.018) : max(1, d * 0.012))
        }
        .padding(d * 0.035)
    }

    private func skipsMark(_ i: Int) -> Bool {
        switch numerals {
        case .all: true
        case .quarters: i % 3 == 0
        case .none: false
        }
    }

    private func ticks(_ d: CGFloat) -> some View {
        ForEach(0..<12, id: \.self) { i in
            if !skipsMark(i) {
                Capsule()
                    .fill(i % 3 == 0 ? look.ink : look.ink2)
                    .frame(width: max(1.5, d * (i % 3 == 0 ? 0.022 : 0.015)), height: d * (i % 3 == 0 ? 0.07 : 0.045))
                    .rotationEffect(.degrees(look.sketch ? Double((i * 7) % 5 - 2) * 3 : 0))
                    .offset(y: -d * 0.395)
                    .rotationEffect(.degrees(Double(i) * 30))
            }
        }
    }

    /// Little honeycomb cells for the hours.
    private func hexMarks(_ d: CGFloat) -> some View {
        ForEach(0..<12, id: \.self) { i in
            if !skipsMark(i) {
                let s = d * (i % 3 == 0 ? 0.085 : 0.055)
                Hexagon()
                    .fill(i % 3 == 0 ? look.accent : look.accent.opacity(0.35))
                    .overlay { if look.sketch { Hexagon().stroke(look.ink, lineWidth: 1) } }
                    .frame(width: s, height: s)
                    .offset(y: -d * 0.39)
                    .rotationEffect(.degrees(Double(i) * 30))
            }
        }
    }

    /// The dotted path the bee has just flown.
    private func trail(_ d: CGFloat) -> some View {
        Circle()
            .trim(from: 0, to: 0.2)
            .stroke(look.ink2, style: StrokeStyle(lineWidth: max(1.2, d * 0.013), lineCap: .round, dash: [d * 0.012, d * 0.045]))
            .frame(width: d * 0.43, height: d * 0.43)
            .rotationEffect(.degrees(-90 - 106))
            .rotationEffect(.degrees(time.minuteAngle))
    }

    /// Twelve petals, one per hour. This hour's petal is in full colour.
    private func flower(_ d: CGFloat) -> some View {
        ZStack {
            ForEach(0..<12, id: \.self) { i in
                let on = time.hour % 12 == i
                let h = d * (on ? 0.4 : 0.36)
                Petal()
                    .fill(on ? look.accent.opacity(flat ? 0.6 : 1) : petal)
                    // Solid underneath, so petals don't show through each other.
                    .background { if !flat && look.photo == nil && look.ink != .primary { Petal().fill(look.solid) } }
                    .overlay { Petal().stroke(look.sketch ? look.ink : look.accent.opacity(0.5), lineWidth: look.sketch ? max(1.1, d * 0.011) : 1) }
                    .frame(width: d * (on ? 0.205 : 0.185), height: h)
                    .rotationEffect(.degrees(look.sketch ? Double((i * 5) % 7 - 3) * 0.9 : 0), anchor: .bottom)
                    .offset(y: -d * 0.095 - h / 2)
                    .rotationEffect(.degrees(Double(i) * 30))
                    .zIndex(on ? 1 : 0)
            }
            numbers(d).zIndex(2)
        }
    }

    @ViewBuilder private func numbers(_ d: CGFloat) -> some View {
        if numerals != .none {
            ForEach(1...12, id: \.self) { n in
                if numerals == .all || n % 3 == 0 {
                    let a = Double(n) * .pi / 6
                    let r = d * (face == .flower ? 0.385 : 0.355)
                    let size = d * (numerals == .all || face == .flower ? 0.085 : 0.105)
                    let onPetal = face == .flower && time.hour % 12 == n % 12
                    Text("\(n)")
                        .font(look.face.font(max(8, size)))
                        .foregroundStyle(onPetal && !flat ? look.onAccent : look.ink)
                        .fixedSize()
                        .offset(x: sin(a) * r, y: -cos(a) * r)
                }
            }
        }
    }

    // MARK: Hands

    private func hand(_ d: CGFloat, length: CGFloat, width: CGFloat, color: Color, angle: Double) -> some View {
        let shape = ClockHand(bow: look.sketch ? 0.05 : 0)
        let w = max(2, d * width)
        return ZStack {
            shape.stroke(halo, style: StrokeStyle(lineWidth: w + d * 0.025, lineCap: .round))
            shape.stroke(color, style: StrokeStyle(lineWidth: w, lineCap: .round))
        }
        .frame(width: d * length, height: d * length)
        .offset(y: -d * length / 2)
        .rotationEffect(.degrees(angle))
    }

    private func hands(_ d: CGFloat) -> some View {
        ZStack {
            hand(d, length: 0.21, width: 0.05, color: look.ink, angle: time.hourAngle)
            switch face {
            case .bee:
                hand(d, length: 0.17, width: 0.02, color: look.ink, angle: time.minuteAngle)
                bee(d)
            default:
                hand(d, length: 0.335, width: 0.028, color: look.ink, angle: time.minuteAngle)
            }
            let hub = d * (face == .flower ? 0.2 : 0.085)
            circle(4, wobble: 0.05).fill(face == .flower ? look.ink : look.accent)
                .overlay { if look.sketch && face != .flower { circle(4, wobble: 0.05).stroke(look.ink, lineWidth: 1.2) } }
                .overlay { if face == .flower && !flat { seeds(hub) } }
                .frame(width: hub, height: hub)
        }
        .widgetAccentable(face != .flower)
    }

    /// Dots in the middle of the flower.
    private func seeds(_ d: CGFloat) -> some View {
        ForEach(0..<7, id: \.self) { i in
            Circle().fill(look.accent)
                .frame(width: d * 0.12, height: d * 0.12)
                .offset(y: i == 0 ? 0 : -d * 0.27)
                .rotationEffect(.degrees(Double(i) * 60))
        }
    }

    /// The bee hovers at the end of the minute hand and always stays upright.
    private func bee(_ d: CGFloat) -> some View {
        Group {
            if let img = BeeMark.small {
                Image(uiImage: img).resizable().widgetAccentedRenderingMode(.desaturated).scaledToFit()
            } else {
                Text("🐝").font(.system(size: d * 0.18))
            }
        }
        .frame(width: d * 0.23, height: d * 0.23)
        .rotationEffect(.degrees(-time.minuteAngle))
        .offset(y: -d * 0.215)
        .rotationEffect(.degrees(time.minuteAngle))
    }
}

/// A line from the bottom centre to the top centre, bowed a little when drawn by hand.
private struct ClockHand: Shape {
    var bow: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.minY), control: CGPoint(x: r.midX + r.height * bow * 2, y: r.midY))
        return p
    }
}

/// Narrow at the bottom, round at the top.
struct Petal: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.midX, y: r.minY),
                   control1: CGPoint(x: r.minX - r.width * 0.12, y: r.minY + r.height * 0.55), control2: CGPoint(x: r.minX, y: r.minY))
        p.addCurve(to: CGPoint(x: r.midX, y: r.maxY),
                   control1: CGPoint(x: r.maxX, y: r.minY), control2: CGPoint(x: r.maxX + r.width * 0.12, y: r.minY + r.height * 0.55))
        p.closeSubpath()
        return p
    }
}

struct Hexagon: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        for i in 0..<6 {
            let a = CGFloat(i) * .pi / 3 - .pi / 2
            let pt = CGPoint(x: r.midX + cos(a) * r.width / 2, y: r.midY + sin(a) * r.height / 2)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// Little drawn sun or moon: is it day there?
struct DayMark: View {
    let isDay: Bool
    let look: WidgetLook

    var body: some View {
        GeometryReader { g in
            let d = min(g.size.width, g.size.height)
            let line = StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round)
            if isDay {
                ZStack {
                    Circle().fill(look.accent).overlay(Circle().stroke(look.ink, lineWidth: 1.2)).frame(width: d * 0.46, height: d * 0.46)
                    ForEach(0..<8, id: \.self) { i in
                        Capsule().fill(look.ink).frame(width: 1.2, height: d * 0.13)
                            .offset(y: -d * 0.42).rotationEffect(.degrees(Double(i) * 45))
                    }
                }
                .frame(width: d, height: d)
            } else {
                Crescent().fill(look.ink2.opacity(0.35)).overlay(Crescent().stroke(look.ink, style: line))
                    .frame(width: d * 0.8, height: d * 0.8)
                    .frame(width: d, height: d)
            }
        }
        .accessibilityHidden(true)
    }
}

struct Crescent: Shape {
    func path(in r: CGRect) -> Path {
        let top = CGPoint(x: r.midX + r.width * 0.15, y: r.minY), bottom = CGPoint(x: r.maxX, y: r.midY + r.height * 0.25)
        var p = Path()
        p.move(to: top)
        p.addCurve(to: bottom, control1: CGPoint(x: r.minX - r.width * 0.35, y: r.minY + r.height * 0.15),
                   control2: CGPoint(x: r.minX + r.width * 0.2, y: r.maxY + r.height * 0.4))
        p.addQuadCurve(to: top, control: CGPoint(x: r.midX - r.width * 0.15, y: r.midY + r.height * 0.2))
        p.closeSubpath()
        return p
    }
}
