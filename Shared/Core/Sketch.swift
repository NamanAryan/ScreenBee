import SwiftUI

// Hand-drawn look, from the logo: ink outlines that wobble a little, and a flat fill
// printed slightly off-register behind them.

/// Small deterministic noise in -1...1, so a shape wobbles the same way every frame.
private func jitter(_ seed: UInt64, _ i: Int) -> CGFloat {
    var x = seed &+ UInt64(i) &* 0x9E37_79B9_7F4A_7C15
    x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
    x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
    x ^= x >> 31
    return CGFloat(x % 2001) / 1000 - 1
}

enum SketchSeed {
    /// Stable per-setup seed, so each widget wobbles its own way.
    static func of(_ id: UUID) -> UInt64 { id.uuidString.utf8.reduce(1469598103934665603) { ($0 ^ UInt64($1)) &* 1099511628211 } }
    static func of(_ s: String) -> UInt64 { s.utf8.reduce(1469598103934665603) { ($0 ^ UInt64($1)) &* 1099511628211 } }
}

/// Rounded rectangle whose edges bow and whose corners drift slightly, like a marker drawing.
struct SketchRect: Shape {
    var radius: CGFloat = 18
    var wobble: CGFloat = 1.6
    var seed: UInt64 = 1

    func path(in r: CGRect) -> Path {
        let rad = min(radius, r.width / 2, r.height / 2)
        let w = wobble
        func j(_ i: Int) -> CGFloat { jitter(seed, i) * w }
        let (x0, x1, y0, y1) = (r.minX, r.maxX, r.minY, r.maxY)
        var p = Path()
        p.move(to: CGPoint(x: x0 + rad + j(0), y: y0 + j(1) * 0.5))
        // top edge, top-right corner
        p.addQuadCurve(to: CGPoint(x: x1 - rad, y: y0 + j(2) * 0.5), control: CGPoint(x: r.midX + j(3) * 4, y: y0 + j(4)))
        p.addQuadCurve(to: CGPoint(x: x1 + j(5) * 0.5, y: y0 + rad), control: CGPoint(x: x1 + j(6), y: y0 + j(7)))
        // right edge, bottom-right
        p.addQuadCurve(to: CGPoint(x: x1 + j(8) * 0.5, y: y1 - rad), control: CGPoint(x: x1 + j(9), y: r.midY + j(10) * 4))
        p.addQuadCurve(to: CGPoint(x: x1 - rad, y: y1 + j(11) * 0.5), control: CGPoint(x: x1 + j(12), y: y1 + j(13)))
        // bottom edge, bottom-left
        p.addQuadCurve(to: CGPoint(x: x0 + rad, y: y1 + j(14) * 0.5), control: CGPoint(x: r.midX + j(15) * 4, y: y1 + j(16)))
        p.addQuadCurve(to: CGPoint(x: x0 + j(17) * 0.5, y: y1 - rad), control: CGPoint(x: x0 + j(18), y: y1 + j(19)))
        // left edge, back to the start
        p.addQuadCurve(to: CGPoint(x: x0 + j(20) * 0.5, y: y0 + rad), control: CGPoint(x: x0 + j(21), y: r.midY + j(22) * 4))
        p.addQuadCurve(to: CGPoint(x: x0 + rad + j(0), y: y0 + j(1) * 0.5), control: CGPoint(x: x0 + j(23), y: y0 + j(24)))
        p.closeSubpath()
        return p
    }
}

/// A circle drawn by hand: eight wobbly points joined smoothly.
struct SketchCircle: Shape {
    var wobble: CGFloat = 0.05
    var seed: UInt64 = 2

    func path(in r: CGRect) -> Path {
        let n = 8
        let pts: [CGPoint] = (0..<n).map { i in
            let a = CGFloat(i) / CGFloat(n) * 2 * .pi - .pi / 2
            let k = 1 + jitter(seed, i) * wobble
            return CGPoint(x: r.midX + cos(a) * r.width / 2 * k, y: r.midY + sin(a) * r.height / 2 * k)
        }
        func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        var p = Path()
        p.move(to: mid(pts[n - 1], pts[0]))
        for i in 0..<n { p.addQuadCurve(to: mid(pts[i], pts[(i + 1) % n]), control: pts[i]) }
        p.closeSubpath()
        return p
    }
}

/// A loose wavy underline.
struct Squiggle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let waves = max(2, Int(r.width / 26))
        let w = r.width / CGFloat(waves)
        p.move(to: CGPoint(x: r.minX, y: r.midY))
        for k in 0..<waves {
            let x = r.minX + CGFloat(k) * w
            p.addQuadCurve(to: CGPoint(x: x + w, y: r.midY), control: CGPoint(x: x + w / 2, y: k.isMultiple(of: 2) ? r.minY : r.maxY))
        }
        return p
    }
}

extension View {
    /// White card with an ink outline and a soft fill printed off-register behind it.
    func sketchCard(fill: Color = Palette.surface, back: Color = Palette.bed, radius: CGFloat = 18,
                    seed: UInt64 = 1, line: CGFloat = 1.6, offset: CGSize = CGSize(width: 3, height: 4)) -> some View {
        background {
            ZStack {
                SketchRect(radius: radius, seed: seed &+ 7).fill(back).offset(offset)
                SketchRect(radius: radius, seed: seed).fill(fill)
                SketchRect(radius: radius, seed: seed).stroke(Palette.ink, style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
            }
        }
    }

    /// Ink ring that draws itself in when `on` turns true.
    func drawOnRing(_ on: Bool, radius: CGFloat, inset: CGFloat = -4, seed: UInt64 = 3) -> some View {
        overlay {
            SketchRect(radius: radius + 3, wobble: 1.8, seed: seed)
                .trim(from: 0, to: on ? 1 : 0)
                .stroke(Palette.ink, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                .padding(inset)
                .animation(on ? .easeOut(duration: 0.35) : .easeIn(duration: 0.12), value: on)
                .allowsHitTesting(false)
        }
    }
}

/// Primary button: honey fill sits off-register under an ink outline, and presses flat.
struct SketchButtonStyle: ButtonStyle {
    var fill: Color = Palette.honey
    var radius: CGFloat = 14
    var seed: UInt64 = 11

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .foregroundStyle(fill == Palette.honey ? Palette.onHoney : Palette.ink)
            .background {
                ZStack {
                    SketchRect(radius: radius, seed: seed &+ 5).fill(Palette.ink.opacity(0.9))
                        .offset(x: pressed ? 0 : 3, y: pressed ? 0 : 3.5)
                    SketchRect(radius: radius, seed: seed).fill(fill)
                    SketchRect(radius: radius, seed: seed).stroke(Palette.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                }
            }
            .offset(x: pressed ? 2 : 0, y: pressed ? 2.5 : 0)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: pressed)
    }
}

/// Lets cards and tiles squish a little under the finger.
struct SquishStyle: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

/// The logo bee (no background). Bobs gently unless Reduce Motion is on.
struct BeeMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var height: CGFloat = 40
    var bobbing = false
    @State private var up = false

    static let image: Image? = full.map { Image(decorative: $0, scale: 3) }

    private static let full: CGImage? = {
        guard let url = Bundle.main.url(forResource: "bee", withExtension: "png"),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }()

    /// Small copy of the logo bee: a widget holds hours of clock faces at once.
    static let small: Image? = {
        guard let full, let src = CGImageSourceCreateWithURL(Bundle.main.url(forResource: "bee", withExtension: "png")! as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 180 * max(full.width, full.height) / full.height,
              ] as CFDictionary) else { return nil }
        return Image(decorative: cg, scale: 1)
    }()

    var body: some View {
        Group {
            if let img = Self.image {
                img.resizable().scaledToFit()
            } else {
                Text("🐝").font(.system(size: height * 0.7))
            }
        }
        .frame(height: height)
        .rotationEffect(.degrees(bobbing && up ? -4 : 3), anchor: .bottom)
        .offset(y: bobbing && up ? -height * 0.06 : 0)
        .accessibilityHidden(true)
        .onAppear {
            guard bobbing, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { up = true }
        }
    }
}

/// Segmented control with a honey blob that slides to the selection.
struct SketchSegmented<T: Hashable>: View {
    let options: [T]
    @Binding var selection: T
    let label: (T) -> String
    var font: Font = AppFonts.hand(15, weight: 600)
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { o in
                let on = o == selection
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) { selection = o }
                } label: {
                    Text(label(o))
                        .font(font)
                        .foregroundStyle(on ? Palette.onHoney : Palette.ink2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background {
                            if on {
                                SketchRect(radius: 11, wobble: 1.2, seed: 21)
                                    .fill(Palette.honey)
                                    .overlay(SketchRect(radius: 11, wobble: 1.2, seed: 21).stroke(Palette.ink, lineWidth: 1.5))
                                    .matchedGeometryEffect(id: "blob", in: ns)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .sketchCard(fill: Palette.surface, radius: 14, seed: 19, line: 1.4, offset: .zero)
        .sensoryFeedback(.selection, trigger: selection)
    }
}
