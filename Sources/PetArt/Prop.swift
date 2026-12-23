import CoreGraphics
import PetCore

/// Things on the desktop next to the animal.
public enum Prop {
    private static func picture(_ box: CGRect, unit: CGFloat, scale: CGFloat, _ draw: (CGContext) -> Void) -> (image: CGImage, size: CGSize)? {
        let k = unit * scale
        guard let c = PetRenderer.context(Int((box.width * k).rounded(.up)), Int((box.height * k).rounded(.up))) else { return nil }
        c.scaleBy(x: k, y: k); c.translateBy(x: -box.minX, y: -box.minY)
        PetRenderer.alone { draw(c) }
        return c.makeImage().map { ($0, CGSize(width: CGFloat(c.width) / scale, height: CGFloat(c.height) / scale)) }
    }

    /// In rig units.
    public static let ballRadius = 7.0

    /// The ball in the middle of the picture; it rolls around its center.
    public static func ball(unit: CGFloat, scale: CGFloat) -> (image: CGImage, size: CGSize)? {
        picture(CGRect(x: -9, y: -9, width: 18, height: 18), unit: unit, scale: scale) { c in
            let color = PetColor(0xE4574C), o = Shape.ellipse(.zero, ballRadius - 1, ballRadius - 1)
            c.addPath(o); c.setStrokeColor(color.contour.cg); c.setLineWidth(PetRenderer.outlineWidth); c.strokePath()
            Paint.fur(c, o, base: color, depth: 0, edge: 0.5) { c in
                c.setStrokeColor(PetColor(0xFFF3DC).cg); c.setLineWidth(2.1)
                c.addEllipse(in: CGRect(x: -13.6, y: -7, width: 14, height: 14)); c.strokePath()
                c.addEllipse(in: CGRect(x: -0.4, y: -7, width: 14, height: 14)); c.strokePath()
            }
        }
    }

    /// Something good, different for every species; it lies on the ground in the middle of the picture.
    public static func snack(_ s: Species, unit: CGFloat, scale: CGFloat) -> (image: CGImage, size: CGSize)? {
        picture(CGRect(x: -14, y: 0, width: 28, height: 16), unit: unit, scale: scale) { c in
            func piece(_ p: CGPath, _ color: PetColor, _ more: (CGContext) -> Void = { _ in }) {
                c.addPath(p); c.setStrokeColor(color.contour.cg); c.setLineWidth(PetRenderer.outlineWidth); c.setLineJoin(.round); c.strokePath()
                Paint.fur(c, p, base: color, depth: 0.9, edge: 0.6, coat: more)
            }
            switch s {
            case .dog:          // a bone
                let bone = [(-8.0, 7.6), (-8, 3.6), (8, 7.6), (8, 3.6)].reduce(Shape.limb(CGPoint(-7, 5.4), 2, CGPoint(7, 5.4), 2)) { $0.union(Shape.ellipse(CGPoint($1.0, $1.1), 2.6, 2.5)) }
                piece(bone, PetColor(0xF7EBD6))
            case .cat:          // a fish
                piece(Shape.closed((-5, 5), [(-8, 8.4, -11, 9.6, -12, 9.2), (-10.6, 6.6, -10.6, 3.6, -12, 1.4), (-11, 1, -8, 2, -5, 5)]), PetColor(0x6FA6CF))
                piece(Shape.closed((-7, 5), [(-4, 10.4, 5, 11, 11, 5.4), (6, 0.4, -4, 0.4, -7, 5)]), PetColor(0x86B9DD)) { c in
                    Paint.blob(c, PetColor(0xE9F4FB), center: CGPoint(2, 2), rx: 9, ry: 3.6, soft: 0.4)
                    c.setFillColor(PetColor(0x1D2A36).cg); c.fillEllipse(in: CGRect(x: 6, y: 5.8, width: 1.9, height: 1.9))
                }
            case .rabbit:       // a carrot
                for d in [28.0, 4, -18] { piece(Shape.moved(Shape.closed((0, -1), [(2, -2.6, 6, -1.8, 7.4, 0), (6, 1.8, 2, 2.6, 0, 1), (-0.4, 0.4, -0.4, -0.4, 0, -1)]), CGAffineTransform(translationX: 5.4, y: 5.4).rotated(by: d * .pi / 180)), PetColor(0x6DB052)) }
                piece(Shape.closed((-12, 3), [(-6, 7.6, 1, 9.6, 5, 8.6), (7.6, 7.6, 7.6, 3, 5, 1.9), (1, 0.8, -7, 1.4, -12, 3)]), PetColor(0xF08B3C)) { c in
                    c.setStrokeColor(PetColor(0xC96420).cg(0.7)); c.setLineWidth(0.9)
                    for x in [-5.0, -1, 2.6] { c.move(to: CGPoint(x, 7.6)); c.addLine(to: CGPoint(x + 0.6, 5)); c.strokePath() }
                }
            }
        }
    }

    /// A bowl with its bottom centre at the bottom centre of the picture; `size` in points for the given unit.
    public static func bowl(_ t: Treat, unit: CGFloat, scale: CGFloat) -> (image: CGImage, size: CGSize)? {
        let box = CGRect(x: -20, y: 0, width: 40, height: 24), k = unit * scale
        guard let c = PetRenderer.context(Int((box.width * k).rounded(.up)), Int((box.height * k).rounded(.up))) else { return nil }
        c.scaleBy(x: k, y: k); c.translateBy(x: -box.minX, y: -box.minY)
        PetRenderer.alone { draw(t, c) }
        return c.makeImage().map { ($0, CGSize(width: CGFloat(c.width) / scale, height: CGFloat(c.height) / scale)) }
    }

    static func draw(_ t: Treat, _ c: CGContext) {
        let clay = PetColor(t == .food ? 0xE58B6B : 0x6FB4E3), line = clay.contour
        let rim = Shape.ellipse(CGPoint(0, 12.2), 15.6, 3.6), inside = Shape.ellipse(CGPoint(0, 12.2), 13.2, 2.5)
        let bowl = Shape.closed((-15.6, 12.2), [(-15.4, 8, -16.6, 3, -17.6, 2), (-17.8, 1.2, -17, 1.3, -16, 1.3), (-6, 1.3, 6, 1.3, 16, 1.3),
                                                (17, 1.3, 17.8, 1.2, 17.6, 2), (16.6, 3, 15.4, 8, 15.6, 12.2), (12, 9, -12, 9, -15.6, 12.2)])
        var filling: [(CGPath, PetColor)] = []
        if t == .food {     // a heap of kibble
            for (x, y, r) in [(-8.5, 13, 3), (8.3, 13, 3), (-3.6, 13.6, 3.3), (3.6, 13.6, 3.3), (-6, 15.4, 2.8), (6, 15.3, 2.8), (0, 15.8, 3.2), (-2.6, 18, 2.6), (3, 17.8, 2.6)] {
                filling.append((Shape.ellipse(CGPoint(x, y), r, r * 0.88), PetColor(filling.count % 2 == 0 ? 0xB87443 : 0xA3622F)))
            }
        } else {
            filling = [(Shape.ellipse(CGPoint(0, 12.3), 12.6, 2.2), PetColor(0xBFE6FA))]
        }
        for p in [bowl, rim] + (t == .food ? filling.map(\.0) : []) {
            c.addPath(p); c.setStrokeColor(line.cg); c.setLineWidth(PetRenderer.outlineWidth); c.setLineJoin(.round); c.strokePath()
        }
        c.addPath(rim); c.setFillColor(clay.mixed(.white, 0.35).cg); c.fillPath()
        c.addPath(inside); c.setFillColor(clay.mixed(clay.shade, 0.45).cg); c.fillPath()
        for (p, color) in filling { Paint.fur(c, p, base: color, depth: t == .food ? 1 : 0.3, edge: t == .food ? 0.7 : 0.3) }
        if t == .water {
            c.setFillColor(PetColor.white.cg(0.85)); c.fillEllipse(in: CGRect(x: -8, y: 12.4, width: 6, height: 1))
        }
        // The front wall covers what is in the bowl.
        Paint.fur(c, bowl, base: clay, depth: 1, edge: 0.8) { c in
            Paint.linear(c, [PetColor.white.cg(0.32), PetColor.white.cg(0)], [0, 1], from: CGPoint(-11, 0), to: CGPoint(-4, 0))
            // A paw print.
            c.setFillColor(PetColor.white.cg(0.85))
            for (x, y, rx, ry) in [(0.0, 3.8, 2.1, 1.5), (-2.7, 5.4, 0.9, 1.1), (-0.95, 6.5, 0.9, 1.1), (0.95, 6.5, 0.9, 1.1), (2.7, 5.4, 0.9, 1.1)] {
                c.fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
            }
        }
        // The lip.
        c.addPath(Shape.closed((-15.6, 12.2), [(-12, 7.6, 12, 7.6, 15.6, 12.2), (12, 9.4, -12, 9.4, -15.6, 12.2)]))
        c.setFillColor(clay.mixed(.white, 0.5).cg); c.fillPath()
    }
}
