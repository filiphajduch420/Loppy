import CoreGraphics
import PetCore

enum FacePaint {
    /// Wide open. `p` is the upper lip; it opens downwards.
    static func mouth(at p: CGPoint, width w: Double, height h: Double) -> RigPart {
        let o = Shape.closed((p.x - w / 2, p.y - h * 0.3), [(p.x - w / 2, p.y + h * 0.06, p.x + w / 2, p.y + h * 0.06, p.x + w / 2, p.y - h * 0.3),
                                                            (p.x + w / 2, p.y - h * 0.8, p.x + w * 0.3, p.y - h, p.x, p.y - h), (p.x - w * 0.3, p.y - h, p.x - w / 2, p.y - h * 0.8, p.x - w / 2, p.y - h * 0.3)])
        return RigPart(id: .mouth, path: o, outline: nil) { c in
            c.addPath(o); c.setFillColor(PetColor(0x6B2A33).cg); c.fillPath()
            c.saveGState(); c.addPath(o); c.clip()
            c.setFillColor(PetColor(0xF08A97).cg); c.fillEllipse(in: CGRect(x: p.x - w * 0.36, y: p.y - h * 1.15, width: w * 0.72, height: h * 0.62))
            c.restoreGState()
            c.addPath(o); c.setStrokeColor(PetColor(0x4A1C22).cg(0.8)); c.setLineWidth(1); c.strokePath()
        }
    }

    /// The closed eye: one content little arc. `f` is the color it lies on, which may be that of a mask or a patch.
    static func eyelid(at e: CGPoint, width w: Double, on f: PetColor) -> RigPart {
        RigPart(id: .eyelid, path: CGPath(rect: CGRect(x: e.x - w * 0.65, y: e.y - 6, width: w * 1.3, height: 9), transform: nil), outline: nil) { c in
            c.setStrokeColor((f.luma < 0.36 ? f.mixed(.white, 0.8) : f.mixed(PetColor(0x2A1510), 0.8)).cg)
            c.setLineWidth(1.9); c.setLineCap(.round)
            c.move(to: CGPoint(e.x - w / 2, e.y)); c.addQuadCurve(to: CGPoint(e.x + w / 2, e.y), control: CGPoint(e.x, e.y - 5.8)); c.strokePath()
        }
    }
}
