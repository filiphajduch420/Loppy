import CoreGraphics
import PetCore

/// Things on the desktop next to the animal.
public enum Prop {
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
