import CoreGraphics
import PetCore

extension PetColor {
    var cg: CGColor { cg(1) }
    func cg(_ a: Double) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
    func mixed(_ o: PetColor, _ t: Double) -> PetColor {
        PetColor(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t)
    }
    var luma: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
    static let white = PetColor(r: 1, g: 1, b: 1), black = PetColor(r: 0, g: 0, b: 0)
    /// A soft contour in the coat's own hue: darker around light fur, lighter around dark fur.
    var contour: PetColor {
        let k = luma > 0.75 ? 0.62 : 0.5, dark = min(1, max(0, (0.25 - luma) / 0.09))
        return PetColor(r: r * k, g: g * k * 0.97, b: b * k * 0.96).mixed(mixed(PetColor(0x9BA1B3), 0.82), dark)
    }
    var shade: PetColor {
        if luma < 0.16 { return .black }
        // Warm coats get a warm shadow, blue-grey ones a cool one.
        return mixed(PetColor(0x2A1510).mixed(PetColor(0x171A26), min(1, max(0, (b - r) * 12))), 0.6)
    }
}

/// Small deterministic generator, so patches look the same after every launch.
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum Paint {
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    static func linear(_ c: CGContext, _ colors: [CGColor], _ at: [CGFloat], from: CGPoint, to: CGPoint) {
        guard let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: at) else { return }
        c.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    static func blob(_ c: CGContext, _ color: PetColor, center: CGPoint, rx: CGFloat, ry: CGFloat, soft: CGFloat = 0.72,
                     alpha: Double = 1) {
        c.saveGState()
        c.translateBy(x: center.x, y: center.y)
        c.scaleBy(x: rx, y: ry)
        if let g = CGGradient(colorsSpace: space, colors: [color.cg(alpha), color.cg(alpha), color.cg(0)] as CFArray,
                              locations: [0, soft, 1]) {
            c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
        }
        c.restoreGState()
    }

    static func blob(_ c: CGContext, _ color: PetColor, in r: CGRect, soft: CGFloat) {
        blob(c, color, center: CGPoint(r.midX, r.midY), rx: r.width / 2, ry: r.height / 2, soft: soft)
    }

    /// Small arcs scattered over a curly coat; always the same ones.
    static func curls(_ c: CGContext, _ box: CGRect, on base: PetColor, soft: Bool) {
        let step = soft ? 8.5 : 6.2, dark = base.luma < 0.16
        var rng = SeededRandom(11)
        c.setLineCap(.round); c.setLineWidth(soft ? 1.1 : 1.2)
        for row in 0..<min(30, Int(box.height / step) + 2) { for k in 0..<min(40, Int(box.width / step) + 2) {
            func some(_ r: Double) -> Double { Double.random(in: -r...r, using: &rng) }
            let x = box.minX + (Double(k) + (row % 2 == 0 ? 0 : 0.5)) * step + some(step * 0.3), y = box.minY + Double(row) * step + some(step * 0.3)
            let r = step * (0.3 + some(0.07)), from = soft ? 0.5 + some(0.4) : some(.pi)
            c.setStrokeColor(dark ? PetColor(0x9AA0B4).cg(soft ? 0.16 : 0.26) : base.shade.cg(soft ? 0.1 : 0.16))
            c.addArc(center: CGPoint(x, y), radius: soft ? r * 1.4 : r, startAngle: from, endAngle: from + .pi * (soft ? 0.7 : 1.25), clockwise: false)
            c.strokePath()
        } }
    }

    /// Where a piece joins the next one.
    struct Joint { var at: CGPoint, r: CGFloat; init(_ at: CGPoint, _ r: CGFloat) { self.at = at; self.r = r } }

    /// Takes away what the current transparency layer has painted around the joints.
    private static func fade(_ c: CGContext, _ joints: [Joint], soft: CGFloat) {
        c.setBlendMode(.destinationOut)
        for j in joints { blob(c, .black, center: j.at, rx: j.r, ry: j.r, soft: soft) }
        c.setBlendMode(.normal)
    }

    /// Fills `path` with `base`, lets `coat` paint markings, then models it with light from above and a
    /// soft inner contour that separates it from parts of the same color behind it.
    /// `open`: joints without that contour, so that a limb of several pieces looks like one.
    /// `melt`: joints where the piece dissolves into the part behind it.
    static func fur(_ c: CGContext, _ path: CGPath, base: PetColor, depth: Double = 1, edge: Double = 1, open: [Joint] = [],
                    melt: [Joint] = [], coat: (CGContext) -> Void = { _ in }) {
        let b = path.boundingBoxOfPath.insetBy(dx: -1, dy: -1)
        c.saveGState()
        c.beginTransparencyLayer(in: b, auxiliaryInfo: nil)
        c.setFillColor(base.cg); c.fill(b)
        coat(c)
        let dark = base.luma < 0.16
        if depth > 0 {
            linear(c, [PetColor.white.cg((dark ? 0.15 : 0.2) * depth), PetColor.white.cg(0), base.shade.cg(0),
                       base.shade.cg(0.26 * depth)],
                   [0, 0.42, 0.5, 1], from: CGPoint(x: b.midX + b.width * 0.12, y: b.maxY), to: CGPoint(x: b.midX, y: b.minY))
        }
        if !open.isEmpty { c.beginTransparencyLayer(in: b, auxiliaryInfo: nil) }
        for i in 0..<9 {        // many faint strokes: a smooth falloff instead of visible rings
            c.addPath(path)
            // Black fur gets its light at the very edge, where it shows on a dark desktop without turning the coat gray.
            c.setStrokeColor(dark ? PetColor(0xA4ABC2).cg((i > 5 ? 0.07 : 0.03) * edge) : base.shade.cg(0.032 * edge))
            c.setLineWidth(6.6 - 0.7 * Double(i)); c.strokePath()
        }
        if !open.isEmpty { fade(c, open, soft: 0.6); c.endTransparencyLayer() }
        if !melt.isEmpty { fade(c, melt, soft: 0.45) }
        // Cut out once at the end: clipping every coat on its own would leave a line of the base color along the edge.
        c.setBlendMode(.destinationOut)
        c.addRect(b.insetBy(dx: -300, dy: -300)); c.addPath(path)       // a turned layer is larger than b
        c.setFillColor(PetColor.black.cg); c.fillPath(using: .evenOdd)
        c.endTransparencyLayer()
        c.restoreGState()
    }
}
