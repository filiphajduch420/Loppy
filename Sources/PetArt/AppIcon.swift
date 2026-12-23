import CoreGraphics
import PetCore

/// The app's icon: a lop-eared rabbit looking over a glass ledge, in the shape macOS 26 gives its icons.
public enum AppIcon {
    public static func image(pixels: Int) -> CGImage? { PetRenderer.alone { draw(pixels) } }

    /// Apple's grid: a body of 824 points in the middle of 1024.
    private static let body = CGRect(x: 100, y: 100, width: 824, height: 824)

    private static func draw(_ pixels: Int) -> CGImage? {
        guard pixels > 0, let c = PetRenderer.context(pixels, pixels) else { return nil }
        let k = CGFloat(pixels) / 1024
        c.scaleBy(x: k, y: k)
        let square = squircle(body, radius: 214)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -10 * k), blur: 22 * k, color: PetColor.black.cg(0.28))
        c.addPath(square); c.setFillColor(PetColor(0xFFB45E).cg); c.fillPath()
        c.restoreGState()

        c.saveGState()
        c.addPath(square); c.clip()
        Paint.linear(c, [PetColor(0xFFDD8A).cg, PetColor(0xFFB765).cg, PetColor(0xF9855A).cg], [0, 0.5, 1], from: CGPoint(512, 924), to: CGPoint(512, 100))
        Paint.blob(c, PetColor(0xFFF3C9), center: CGPoint(512, 640), rx: 430, ry: 400, soft: 0.1, alpha: 0.75)

        // Very small icons show the head alone: at 16 pixels every one of them counts.
        let small = pixels <= 32
        let unit = 8.0
        c.saveGState()
        c.translateBy(x: 512, y: small ? 66 : 142)
        c.scaleBy(x: unit, y: unit)
        RabbitPortrait.draw(c, pixels: k * unit, simple: small)
        c.restoreGState()
        c.restoreGState()

        rim(c, square)
        return c.makeImage()
    }

    /// Light that runs along the edge of glass: bright at the top, faint at the sides, a glint at the bottom.
    private static func rim(_ c: CGContext, _ square: CGPath) {
        c.saveGState()
        c.addPath(square); c.clip()
        c.addPath(square); c.setLineWidth(11); c.replacePathWithStrokedPath(); c.clip()
        Paint.linear(c, [PetColor.white.cg(0.75), PetColor.white.cg(0.12), PetColor.white.cg(0.12), PetColor.white.cg(0.45)], [0, 0.35, 0.7, 1],
                     from: CGPoint(420, 924), to: CGPoint(604, 100))
        c.restoreGState()
    }

    /// A rectangle whose corners turn gradually, like those of the system's icons.
    static func squircle(_ r: CGRect, radius: CGFloat) -> CGPath {
        // How a corner runs from one side (along x) to the other (along y), in radii.
        let corner: [CGPoint] = [
            CGPoint(1.52866, 0), CGPoint(1.08849, 0), CGPoint(0.86841, 0), CGPoint(0.63149, 0.07491),
            CGPoint(0.37282, 0.16906), CGPoint(0.16906, 0.37282), CGPoint(0.07491, 0.63149),
            CGPoint(0, 0.86841), CGPoint(0, 1.08849), CGPoint(0, 1.52866),
        ]
        let p = CGMutablePath()
        // Top left, bottom left, bottom right, top right; every other one runs backwards.
        let corners: [(x: CGFloat, y: CGFloat, sx: CGFloat, sy: CGFloat, back: Bool)] = [
            (r.minX, r.maxY, 1, -1, false), (r.minX, r.minY, 1, 1, true), (r.maxX, r.minY, -1, 1, false), (r.maxX, r.maxY, -1, -1, true),
        ]
        for (i, k) in corners.enumerated() {
            let pts = (k.back ? corner.reversed() : corner).map { CGPoint(x: k.x + $0.x * radius * k.sx, y: k.y + $0.y * radius * k.sy) }
            if i == 0 { p.move(to: pts[0]) } else { p.addLine(to: pts[0]) }
            for j in stride(from: 1, to: 10, by: 3) { p.addCurve(to: pts[j + 2], control1: pts[j], control2: pts[j + 1]) }
        }
        p.closeSubpath()
        return p
    }
}
