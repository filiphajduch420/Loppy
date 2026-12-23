import CoreGraphics
import PetCore

enum FacePaint {
    /// The closed eye: one content little arc. `f` is the color it lies on, which may be that of a mask or a patch.
    static func eyelid(at e: CGPoint, width w: Double, on f: PetColor) -> RigPart {
        RigPart(id: .eyelid, path: CGPath(rect: CGRect(x: e.x - w * 0.65, y: e.y - 6, width: w * 1.3, height: 9), transform: nil), outline: nil) { c in
            c.setStrokeColor((f.luma < 0.36 ? f.mixed(.white, 0.8) : f.mixed(PetColor(0x2A1510), 0.8)).cg)
            c.setLineWidth(1.9); c.setLineCap(.round)
            c.move(to: CGPoint(e.x - w / 2, e.y)); c.addQuadCurve(to: CGPoint(e.x + w / 2, e.y), control: CGPoint(e.x, e.y - 5.8)); c.strokePath()
        }
    }
}
