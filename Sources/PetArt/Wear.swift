import CoreGraphics
import PetCore

/// Clothes. Each is one part of the animal, drawn on the standing body like everything else.
enum Wear {
    static let gold = PetColor(0xE8B640), cream = PetColor(0xFBF7F0)

    /// Several shapes that are one part: a common outline around them, then one after another.
    private static func part(_ id: PartID, _ shapes: [(path: CGPath, paint: (CGContext) -> Void)], outline: PetColor) -> RigPart? {
        guard var all = shapes.first?.path else { return nil }
        for s in shapes.dropFirst() { all = all.union(s.path) }
        return RigPart(id: id, path: all, outline: outline) { c in for s in shapes { s.paint(c) } }
    }

    private static func cloth(_ path: CGPath, _ color: PetColor, depth: Double = 0.9, _ more: @escaping (CGContext) -> Void = { _ in }) -> (path: CGPath, paint: (CGContext) -> Void) {
        (path, { Paint.fur($0, path, base: color, depth: depth, edge: 0.6) { c in c.saveGState(); more(c); c.restoreGState() } })
    }

    // MARK: Around the neck

    /// `nape` and `throat` are the two sides of the neck, `sag` is how far a loop hangs towards the body.
    static func neck(_ o: Outfit, nape: CGPoint, throat: CGPoint, sag: CGPoint, size k: Double, ends: Double = 1) -> RigPart? {
        guard o.neck != .none else { return nil }
        let color = o.neckColor, bend = (nape + throat) * 0.5 + sag * 2
        func along(_ t: Double) -> CGPoint { nape * ((1 - t) * (1 - t)) + bend * (2 * t * (1 - t)) + throat * (t * t) }
        func band(_ width: Double, from: Double = 0, to: Double = 1) -> CGPath {
            let p = CGMutablePath()
            p.move(to: along(from))
            for i in 1...16 { p.addLine(to: along(from + (to - from) * Double(i) / 16)) }
            return p.copy(strokingWithWidth: width * k, lineCap: .round, lineJoin: .round, miterLimit: 4)
        }
        func here(_ p: CGPath, _ at: CGPoint, _ deg: Double = 0) -> CGPath {
            Shape.moved(p, CGAffineTransform(translationX: at.x, y: at.y).rotated(by: deg * .pi / 180).scaledBy(x: k, y: k))
        }
        let front = along(0.8)
        switch o.neck {
        case .none: return nil
        case .collar:
            let disc = here(Shape.ellipse(CGPoint(0, -4.6), 3.5, 3.5), front)
            return part(.neckwear, [cloth(band(4), color), (disc, { c in
                Paint.fur(c, disc, base: gold, depth: 1.2, edge: 0.8)
                c.setFillColor(gold.shade.cg(0.5))          // a paw on it
                for (x, y, r) in [(0.0, -5.4, 1.1), (-1.5, -3.8, 0.55), (0, -3.2, 0.6), (1.5, -3.8, 0.55)] {
                    c.fillEllipse(in: CGRect(x: front.x + (x - r) * k, y: front.y + (y - r) * k, width: 2 * r * k, height: 2 * r * k))
                }
            })], outline: color.contour)
        case .scarf:
            let stripe = color.luma > 0.75 ? color.mixed(color.shade, 0.4) : color.mixed(.white, 0.55)
            func end(_ dx: Double, _ long: Double, _ deg: Double) -> (path: CGPath, paint: (CGContext) -> Void) {
                let at = along(0.7), p = here(Shape.closed((-3.2, 1), [(-3.4, -4, -4, -long * 0.7, -4.2, -long), (-2, -long - 0.8, 2, -long - 0.8, 4, -long),
                                                                        (3.8, -long * 0.7, 3.2, -4, 3.2, 1), (1, 2, -1, 2, -3.2, 1)]), at + CGPoint(dx * k, 0), deg)
                return cloth(p, color) { c in
                    c.translateBy(x: at.x + dx * k, y: at.y); c.rotate(by: deg * .pi / 180); c.scaleBy(x: k, y: k)
                    c.setFillColor(stripe.cg)
                    c.fill(CGRect(x: -8, y: -long + 3.4, width: 16, height: 1.5)); c.fill(CGRect(x: -8, y: -long + 6.4, width: 16, height: 1.5))
                    c.setStrokeColor(color.shade.cg(0.5)); c.setLineWidth(0.6)
                    for x in [-2.6, -0.9, 0.9, 2.6] { c.move(to: CGPoint(x, -long - 1)); c.addLine(to: CGPoint(x, -long + 2)); c.strokePath() }
                }
            }
            let knot = here(Shape.ellipse(.zero, 4.4, 4), along(0.7) + CGPoint(0, 0.6 * k))
            return part(.neckwear, [end(-2.4, 14 * ends, -16), end(1.6, 11.5 * ends, 10), cloth(band(7.4), color) { c in
                c.setStrokeColor(stripe.cg(0.9)); c.setLineWidth(1.4 * k)
                for t in [0.1, 0.24, 0.38, 0.52, 0.9] {
                    let a = along(t), d = along(t + 0.02) - a, n = CGPoint(-d.y, d.x) * (5 * k / d.length)
                    c.move(to: a - n); c.addLine(to: a + n); c.strokePath()
                }
            }, cloth(knot, color)], outline: color.contour)
        case .bandana:
            let a = along(0.28), b = along(0.98), tip = along(0.66) + CGPoint(-0.5, -13) * k
            let p = CGMutablePath()
            p.move(to: a); p.addQuadCurve(to: b, control: along(0.62) + (along(0.62) - (a + b) * 0.5) * 0.4)
            p.addQuadCurve(to: tip, control: (b + tip) * 0.5 + CGPoint(1.6, -1.2) * k); p.addQuadCurve(to: a, control: (a + tip) * 0.5 + CGPoint(-1.6, -1.2) * k); p.closeSubpath()
            return part(.neckwear, [cloth(p, color) { c in
                c.setFillColor((color.luma > 0.75 ? color.shade : PetColor.white).cg(0.85))
                for (i, t) in [(0.3, 0.2), (0.55, 0.2), (0.8, 0.2), (0.42, 0.5), (0.7, 0.5), (0.57, 0.76)].enumerated() {
                    let q = (a + (b - a) * t.0) * (1 - t.1) + tip * t.1 + CGPoint(0, i < 3 ? -1.5 * k : 0)
                    c.fillEllipse(in: CGRect(x: q.x - 0.8 * k, y: q.y - 0.8 * k, width: 1.6 * k, height: 1.6 * k))
                }
            }, cloth(band(4.2), color)], outline: color.contour)
        case .bowTie:
            func wing(_ s: Double) -> CGPath {
                here(Shape.closed((0, 0), [(s * 2.5, 3, s * 5.5, 5.4, s * 8, 4.8), (s * 9, 2, s * 9, -2, s * 8, -4.8), (s * 5.5, -5.4, s * 2.5, -3, 0, 0)]), front, -12)
            }
            return part(.neckwear, [cloth(band(3), color), cloth(wing(-1), color), cloth(wing(1), color),
                                    cloth(here(Shape.ellipse(.zero, 2.3, 2.6), front, -12), color.mixed(color.shade, 0.18))], outline: color.contour)
        }
    }

    // MARK: On the head

    /// `at` is the middle of the hat's brim. `stands`: between upright ears, so its tip nods over the ear instead of lying on it.
    static func hat(_ o: Outfit, at p: CGPoint, size k: Double, tilt: Double, stands: Bool = false) -> RigPart? {
        let color = o.hatColor
        func here(_ path: CGPath) -> CGPath { Shape.moved(path, CGAffineTransform(translationX: p.x, y: p.y).rotated(by: tilt * .pi / 180).scaledBy(x: k, y: k)) }
        func inside(_ c: CGContext) { c.translateBy(x: p.x, y: p.y); c.rotate(by: tilt * .pi / 180); c.scaleBy(x: k, y: k) }
        func puff(_ at: CGPoint, _ r: Double, _ color: PetColor) -> (path: CGPath, paint: (CGContext) -> Void) {
            cloth(here(Shape.furry(Shape.ellipse(at, r, r), every: 3, curls: true) { _ in 0.7 }), color, depth: 0.7)
        }
        func brim(_ color: PetColor, _ w: Double, _ h: Double) -> CGPath {
            let r = CGRect(x: -w, y: -h, width: 2 * w, height: 2 * h)
            return CGPath(roundedRect: r, cornerWidth: h, cornerHeight: h, transform: nil)
        }
        switch o.hat {
        case .none: return nil
        case .santa:
            let cone = here(Shape.closed((-9.4, 0), [(-9.6, 4, -9.2, 7.4, -11.2, 9), (-12, 9.6, -15.6, 10, -16.4, 11), (-15.4, 17.6, -7, 22.4, 1, 20.4),
                                                     (7, 17.6, 9.6, 8, 9.4, 0), (4, -1.6, -4, -1.6, -9.4, 0)]))
            let tall = here(Shape.closed((-9.2, 0), [(-9.2, 6, -7.6, 11.4, -7, 15.6), (-8.4, 17.6, -11.6, 17.4, -13.6, 17.6), (-13.4, 23.4, -5, 27.8, 1.4, 23.6),
                                                     (7, 19.6, 9.4, 9, 9.2, 0), (4, -1.6, -4, -1.6, -9.2, 0)]))
            let fluff = here(Shape.furry(brim(cream, stands ? 10.6 : 11.4, 3.1), every: 3.6, curls: true) { _ in 0.8 })
            return part(.hat, [cloth(stands ? tall : cone, color) { c in
                inside(c)
                c.setStrokeColor(color.shade.cg(0.35)); c.setLineWidth(1); c.setLineCap(.round)       // a fold
                if stands { c.move(to: CGPoint(-7, 15.6)); c.addQuadCurve(to: CGPoint(0.6, 19.4), control: CGPoint(-4.4, 19.6)) }
                else { c.move(to: CGPoint(-10, 9.4)); c.addQuadCurve(to: CGPoint(1.6, 15.6), control: CGPoint(-6.4, 16)) }
                c.strokePath()
            }, puff(stands ? CGPoint(-13.8, 16.4) : CGPoint(-14.8, 9.6), 3.4, cream), cloth(fluff, cream, depth: 0.6)], outline: color.contour)
        case .beanie:
            let cap = here(Shape.closed((-9.8, 0), [(-10.4, 9, -6, 15, 0, 15), (6, 15, 10.4, 9, 9.8, 0), (4, -1.6, -4, -1.6, -9.8, 0)]))
            let light = color.luma > 0.75 ? color.mixed(color.shade, 0.35) : color.mixed(.white, 0.5)
            return part(.hat, [puff(CGPoint(0, 16.4), 3.9, light), cloth(cap, color) { c in
                inside(c)
                c.setStrokeColor(light.cg); c.setLineWidth(1.7); c.setLineJoin(.round)
                c.move(to: CGPoint(-12, 5))
                for i in 0..<12 { c.addLine(to: CGPoint(-10.5 + Double(i) * 2, i % 2 == 0 ? 8 : 5)) }
                c.strokePath()
            }, cloth(here(brim(color, 10.8, 2.9)), light) { c in
                inside(c)
                c.setStrokeColor(light.shade.cg(0.25)); c.setLineWidth(0.7)
                for i in 0..<9 { let x = -8.8 + Double(i) * 2.2; c.move(to: CGPoint(x, -2.4)); c.addLine(to: CGPoint(x, 2.4)); c.strokePath() }
            }], outline: color.contour)
        case .party:
            let cone = here(Shape.closed((-7.6, -0.6), [(-5, 7, -2, 15, -0.6, 19.6), (-0.2, 20.4, 0.2, 20.4, 0.6, 19.6), (2, 15, 5, 7, 7.6, -0.6), (3, -2.6, -3, -2.6, -7.6, -0.6)]))
            let light = color.luma > 0.75 ? Outfit.blue : gold
            return part(.hat, [cloth(cone, color) { c in
                inside(c)
                c.setFillColor(light.cg)
                for y in [2.0, 8.4, 14.8] { c.addPath(Shape.closed((-9, y - 2), [(-3, y, 3, y + 2, 9, y + 3), (9, y + 4, 9, y + 5, 9, y + 5.6), (3, y + 4.6, -3, y + 2.6, -9, y + 0.6), (-9, y, -9, y - 1, -9, y - 2)])); c.fillPath() }
            }, puff(CGPoint(0, 20.4), 3, light)], outline: color.contour)
        case .bow:
            func wing(_ s: Double) -> CGPath { here(Shape.closed((0, 3), [(s * 3, 7.4, s * 7, 9.6, s * 9.4, 8.4), (s * 11, 5, s * 10.6, 0, s * 9, -2), (s * 6, -2.6, s * 3, -0.4, 0, 3)])) }
            return part(.hat, [cloth(wing(-1), color), cloth(wing(1), color), cloth(here(Shape.ellipse(CGPoint(0, 3), 2.6, 3.1)), color.mixed(color.shade, 0.18))], outline: color.contour)
        case .flower:
            let petals = (0..<5).map { i in here(Shape.ellipse(CGPoint(0, 3.4) + CGPoint(0, 4.3).turned(Double(i) * 72), 3.5, 3.5)) }
            let leaf = here(Shape.closed((2, 0), [(6, -2.6, 10, -2, 12, 0.6), (9, 3.4, 5, 3.4, 2, 0)]))
            let heart = color.luma > 0.6 && color.r > color.b + 0.3 ? PetColor(0xB5673A) : gold
            return part(.hat, [cloth(leaf, PetColor(0x6FAE5C))] + petals.map { cloth($0, color, depth: 0.7) } + [cloth(here(Shape.ellipse(CGPoint(0, 3.4), 2.7, 2.7)), heart)],
                        outline: color.contour)
        }
    }
}
