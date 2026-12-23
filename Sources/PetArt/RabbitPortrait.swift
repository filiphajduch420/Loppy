import CoreGraphics
import PetCore

/// The rabbit of the app's icon, seen from the front: silver-gray, with a darker face, hanging ears, and its paws on a
/// glass ledge. About 100 units wide, x = 0 in the middle.
enum RabbitPortrait {
    private static let silver = PetColor(0xDEDCDD), brown = PetColor(0x8E7B71), ears = PetColor(0x76635A), cream = PetColor(0xFFF7EB)

    /// The left half of a symmetric outline, from the middle of the top to the middle of the bottom, and its mirror image.
    private static func both(_ start: (Double, Double), _ half: [Shape.Curve]) -> CGPath {
        let starts = [start] + half.dropLast().map { ($0.4, $0.5) }
        return Shape.closed(start, half + zip(half, starts).reversed().map { c, s in (-c.2, c.3, -c.0, c.1, -s.0, s.1) })
    }
    private static func mirrored(_ p: CGPath) -> CGPath { Shape.moved(p, CGAffineTransform(scaleX: -1, y: 1)) }

    private static var head: CGPath { both((0, 84), [(-13, 84, -22, 77, -25, 66), (-27.5, 57, -32.5, 51, -31, 42.5), (-29, 33, -14, 29.5, 0, 29.5)]) }
    private static var ear: CGPath {
        Shape.closed((-7.5, 80), [(-9, 88, -19, 91, -28, 85), (-38, 78, -46.5, 60, -47, 43), (-47, 31, -40.5, 25.5, -34.5, 28),
                                  (-28.5, 30.5, -26, 40, -25, 50), (-24, 61, -20.5, 67.5, -14.5, 71.5), (-10.5, 74.5, -7.5, 76.5, -7.5, 80)])
    }
    private static var chest: CGPath { both((0, 44), [(-14, 44, -23, 38, -27, 26), (-30, 16, -31, 5, -31, -8), (-20, -8, -10, -8, 0, -8)]) }
    private static var paw: CGPath {
        Shape.closed((-21, 20), [(-21, 25.5, -9.5, 25.5, -9.5, 20), (-9, 16, -7.4, 13.6, -7.4, 10.4), (-7.4, 5.2, -23.6, 5.2, -23.6, 10.4), (-23.6, 13.6, -21.5, 16, -21, 20)])
    }

    /// `pixels` per unit. `simple` leaves out what only blurs a very small icon.
    static func draw(_ c: CGContext, pixels k: CGFloat, simple: Bool) {
        func cast(_ p: CGPath, _ y: CGFloat, _ blur: CGFloat, _ a: Double, _ color: PetColor) {
            c.saveGState()
            // Shadows ignore the scale of the context.
            c.setShadow(offset: CGSize(width: 0, height: y * k), blur: blur * k, color: PetColor(0x5A2412).cg(a))
            c.addPath(p); c.setFillColor(color.cg); c.fillPath()
            c.restoreGState()
        }
        let head = simple ? Shape.moved(head, CGAffineTransform(scaleX: 1.2, y: 1)) : head, chest = chest
        cast(chest, -1, 5, 0.35, silver)
        Paint.fur(c, chest, base: silver, edge: 0.6) { c in
            Paint.blob(c, cream, center: CGPoint(0, 14), rx: 21, ry: 30, soft: 0.5)
            Paint.blob(c, brown.shade, center: CGPoint(0, 32), rx: 30, ry: 11, soft: 0.2, alpha: 0.3)
        }
        cast(head, -1.4, 5, 0.4, silver)
        Paint.fur(c, head, base: silver, depth: 0.8, edge: 0.6) { simple ? () : mask($0) }
        simple ? smallFace(c) : face(c)
        let near = simple ? Shape.moved(ear, CGAffineTransform(translationX: -3.5, y: 0)) : ear
        for (side, e) in [(1.0, near), (-1, mirrored(near))] {
            cast(e, -1.2, 4, 0.42, ears)
            Paint.fur(c, e, base: ears, depth: 1.1, edge: 0.8) { c in
                Paint.blob(c, .white, center: CGPoint(-32 * side, 74), rx: 13, ry: 11, soft: 0, alpha: 0.26)
                // Light from below, thrown back by the glass.
                Paint.blob(c, PetColor(0xFFC9A0), center: CGPoint(-40 * side, 25), rx: 11, ry: 9, soft: 0, alpha: 0.3)
            }
        }
        if simple { return }
        ledge(c)
        for (x, p) in [(-15.5, paw), (15.5, mirrored(paw))] {
            cast(p, -0.8, 2.6, 0.4, ears)
            Paint.fur(c, p, base: brown, depth: 1.1, edge: 0.7) { c in
                Paint.linear(c, [silver.cg(0), silver.cg(1)], [0, 1], from: CGPoint(0, 14.5), to: CGPoint(0, 23))
            }
            c.setStrokeColor(ears.mixed(ears.shade, 0.4).cg(0.65)); c.setLineWidth(1); c.setLineCap(.round)
            for dx in [-2.8, 2.8] { c.move(to: CGPoint(x + dx, 7.7)); c.addLine(to: CGPoint(x + dx, 10.6)) }
            c.strokePath()
        }
    }

    /// The dark face runs out into the silver of the cheeks and the crown.
    private static func mask(_ c: CGContext) {
        Paint.blob(c, brown, center: CGPoint(0, 55), rx: 30, ry: 29, soft: 0.4)
        Paint.blob(c, silver, center: CGPoint(0, 82), rx: 10, ry: 19, soft: 0.05, alpha: 0.85)
    }

    private static func face(_ c: CGContext) {
        // Muzzle: two soft pads and the chin.
        for x in [-6.2, 6.2] { Paint.blob(c, cream, center: CGPoint(x, 41.5), rx: 12, ry: 9.5, soft: 0.45, alpha: 0.95) }
        Paint.blob(c, cream, center: CGPoint(0, 35.5), rx: 9.5, ry: 6, soft: 0.4, alpha: 0.9)
        for x in [-22.0, 22] { Paint.blob(c, PetColor(0xF58A80), center: CGPoint(x, 42.5), rx: 6, ry: 4.2, soft: 0.1, alpha: 0.6) }
        for x in [-14.6, 14.6] { eye(c, x) }
        nose(c, size: 1)
        c.setStrokeColor(PetColor(0x5B4238).cg(0.85)); c.setLineWidth(1.2); c.setLineCap(.round)
        c.move(to: CGPoint(0, 45)); c.addLine(to: CGPoint(0, 41.2))
        c.move(to: CGPoint(-6.6, 41.2)); c.addQuadCurve(to: CGPoint(0, 41.2), control: CGPoint(-3.6, 35.8))
        c.addQuadCurve(to: CGPoint(6.6, 41.2), control: CGPoint(3.6, 35.8))
        c.strokePath()
        c.setStrokeColor(PetColor(0x5B4238).cg(0.3)); c.setLineWidth(0.6)
        for s in [-1.0, 1] {
            for (y, x, e) in [(43.4, 26.5, 46.2), (41.0, 27.5, 41.4), (38.6, 26, 36.6)] {
                c.move(to: CGPoint(12.5 * s, y)); c.addQuadCurve(to: CGPoint(x * s, e), control: CGPoint(20 * s, y + (e - y) * 0.2 + 0.7))
            }
        }
        c.strokePath()
    }

    /// Two eyes, a nose, a bright muzzle: all that is left at the size of a list.
    private static func smallFace(_ c: CGContext) {
        Paint.blob(c, brown, center: CGPoint(0, 72), rx: 27, ry: 12, soft: 0.2, alpha: 0.4)
        Paint.blob(c, cream, center: CGPoint(0, 38), rx: 24, ry: 12, soft: 0.6)
        c.setFillColor(PetColor(0x1E0F0A).cg)
        for x in [-14.0, 14] { c.fillEllipse(in: CGRect(x: x - 6.6, y: 48, width: 13.2, height: 17)) }
        c.setFillColor(PetColor.white.cg)
        for x in [-14.0, 14] { c.fillEllipse(in: CGRect(x: x - 0.5, y: 57, width: 5.5, height: 6)) }
        nose(c, size: 1.7)
    }

    private static func nose(_ c: CGContext, size: Double) {
        let n = both((0, 3), [(-1.4, 3.7, -4.6, 3.8, -4.6, 1.6), (-4.6, -0.4, -1.4, -2.6, 0, -2.9)])
        c.addPath(Shape.moved(n, CGAffineTransform(translationX: 0, y: 47).scaledBy(x: size, y: size)))
        c.setFillColor(PetColor(0xEB7F88).cg); c.fillPath()
        if size == 1 { Paint.blob(c, .white, center: CGPoint(-1.2, 48.9), rx: 2, ry: 0.9, soft: 0.2, alpha: 0.6) }
    }

    private static func eye(_ c: CGContext, _ x: Double) {
        let e = CGPoint(x, 56.5)
        Paint.blob(c, cream, center: e, rx: 8.8, ry: 9.8, soft: 0.6, alpha: 0.55)
        c.addPath(Shape.ellipse(e, 6.3, 7.5)); c.setFillColor(PetColor(0x2E1A12).cg); c.fillPath()
        c.saveGState()
        c.addPath(Shape.ellipse(e, 5.6, 6.8)); c.clip()
        Paint.linear(c, [PetColor(0x3A2116).cg, PetColor(0xA9652F).cg], [0.35, 1], from: CGPoint(x, 63.5), to: CGPoint(x, 50))
        c.addPath(Shape.ellipse(CGPoint(x, 57.2), 3.9, 4.9)); c.setFillColor(PetColor(0x140B08).cg); c.fillPath()
        c.restoreGState()
        c.setFillColor(PetColor.white.cg); c.fillEllipse(in: CGRect(x: x - 0.1, y: 58.1, width: 4.2, height: 4.5))
        c.setFillColor(PetColor.white.cg(0.75)); c.fillEllipse(in: CGRect(x: x - 3.5, y: 52.2, width: 2, height: 2))
    }

    /// A pane of glass, the edge of a desktop to look over.
    private static func ledge(_ c: CGContext) {
        c.saveGState()
        c.clip(to: CGRect(x: -80, y: -60, width: 160, height: 72))
        Paint.linear(c, [PetColor.white.cg(0.75), PetColor(0xFFE3D2).cg(0.5)], [0, 1], from: CGPoint(0, 12), to: CGPoint(0, -5))
        c.restoreGState()
        c.setFillColor(PetColor.white.cg(0.95)); c.fill(CGRect(x: -80, y: 11.2, width: 160, height: 0.8))
    }
}
