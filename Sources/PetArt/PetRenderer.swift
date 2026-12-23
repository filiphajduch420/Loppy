import CoreGraphics
import Foundation
import PetCore

/// Paints the animal into bitmaps: single parts for the layers on the desktop, whole poses for previews.
public enum PetRenderer {
    static let outlineWidth: CGFloat = 2.6
    /// A dead animal is only half there.
    static let deadOpacity: CGFloat = 0.4

    /// Pictures drawn on several threads at once now and then differed in a few pixels; drawn one at a time they never did.
    /// The cause inside Quartz is not known (no path or colour of ours is shared in a way that explains it), so all drawing
    /// takes its turn here.
    private static let turn = NSRecursiveLock()
    static func alone<T>(_ draw: () -> T) -> T { turn.withLock(draw) }

    static func context(_ w: Int, _ h: Int) -> CGContext? {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: Paint.space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    }

    /// Draws one pose with the feet at the current origin. One rig unit = `unit` points.
    static func draw(_ look: PetAppearance, _ pose: RigPose, in c: CGContext, unit: CGFloat, facingRight: Bool = true,
                     opacity: CGFloat = 1) {
        alone { drawAlone(look, pose, in: c, unit: unit, facingRight: facingRight, opacity: opacity) }
    }

    private static func drawAlone(_ look: PetAppearance, _ pose: RigPose, in c: CGContext, unit: CGFloat, facingRight: Bool, opacity: CGFloat) {
        let rig = look.rig, parts = rig.parts(), t = rig.transforms(pose)
        c.saveGState()
        c.scaleBy(x: facingRight ? unit : -unit, y: unit)
        if opacity < 1 { c.setAlpha(opacity); c.beginTransparencyLayer(auxiliaryInfo: nil) }
        defer { if opacity < 1 { c.endTransparencyLayer() }; c.restoreGState() }
        for p in parts {
            guard let color = p.outline, let m = t[p.id] else { continue }
            c.saveGState(); c.concatenate(m); outline(p, color, c); c.restoreGState()
        }
        for p in parts {
            guard let m = t[p.id] else { continue }
            c.saveGState(); c.concatenate(m); p.paint(c); c.restoreGState()
        }
    }

    static func outline(_ p: RigPart, _ color: PetColor, _ c: CGContext) {
        c.addPath(p.path); c.setStrokeColor(color.cg); c.setLineWidth(outlineWidth); c.setLineJoin(.round); c.strokePath()
    }

    /// One part as a bitmap plus its frame in rig units.
    struct PartImage { let id: PartID; let image: CGImage; let frame: CGRect; let isOutline: Bool }

    /// Outlines first, then the painted parts – both back to front.
    static func layers(_ look: PetAppearance, unit: CGFloat, scale: CGFloat) -> [PartImage] {
        let parts = look.rig.parts(), k = unit * scale
        func render(_ p: RigPart, outline color: PetColor?) -> PartImage? {
            let f = p.path.boundingBoxOfPath.insetBy(dx: -p.margin, dy: -p.margin)
            guard let c = context(Int((f.width * k).rounded(.up)), Int((f.height * k).rounded(.up))) else { return nil }
            c.scaleBy(x: k, y: k); c.translateBy(x: -f.minX, y: -f.minY)
            if let color { outline(p, color, c) } else { p.paint(c) }
            guard let img = c.makeImage() else { return nil }
            let exact = CGRect(x: f.minX, y: f.minY, width: CGFloat(c.width) / k, height: CGFloat(c.height) / k)
            return PartImage(id: p.id, image: img, frame: exact, isOutline: color != nil)
        }
        return alone { parts.compactMap { p in p.outline.flatMap { render(p, outline: $0) } } + parts.compactMap { render($0, outline: nil) } }
    }

    /// The animal in a pose, `u` (0...1) into its movement.
    public static func image(_ look: PetAppearance, pose: PetPose = .idle, at u: Double = 0, pixelHeight: Int = 480) -> CGImage? {
        image(look, rig: look.species.rig.pose(pose, at: u), pixelHeight: pixelHeight, opacity: pose == .dead ? deadOpacity : 1)
    }

    static func image(_ look: PetAppearance, rig pose: RigPose, pixelHeight: Int, opacity: CGFloat = 1) -> CGImage? {
        let box = PetShape.canvas(look), k = CGFloat(pixelHeight) / box.height
        guard let c = context(Int(box.width * k), pixelHeight) else { return nil }
        c.translateBy(x: -box.minX * k, y: -box.minY * k)
        draw(look, pose, in: c, unit: k, opacity: opacity)
        return c.makeImage()
    }
}
