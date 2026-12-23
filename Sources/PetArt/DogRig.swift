import CoreGraphics
import PetCore

/// The dog: a friendly mongrel with a deep chest, a clear snout and a tail that says everything.
struct DogRig: QuadRig {
    static let canvas = CGRect(x: -84, y: -14, width: 172, height: 142)
    static let wideCanvas = CGRect(x: -130, y: -24, width: 260, height: 159)
    static let height: CGFloat = 101.53
    static let gait = Gait(stride: 46, duty: 0.5, lift: 7, takeoff: [0.5, 0, 0, 0.5], start: 0)

    private nonisolated(unsafe) static let frame = Quad(
        shoulder: CGPoint(13, 40), hip: CGPoint(-24, 41), upper: 18, fore: 20, thigh: 18, shin: 18,
        stand: [12, 19, -28, -19], wrist: CGPoint(-0.5, 6), hock: CGPoint(-7, 13.5),
        neck: CGPoint(9, 45), head: CGPoint(25, 65), neckRadius: (12, 13),
        tailRoot: CGPoint(-31, 49.5), tailLength: 5.4, tailAngles: [142, -6, -10, -13, -14, -14, -10], tailRadius: (5.2, 4.6, 3.2),
        arm: (9.5, 5.6, 4.6), leg: (13.5, 6.4, 4.1), paw: (5.6, 9.4, 7.4),
        trunk: Shape.closed((-30, 29.5), [(-38, 33, -39.5, 47, -31, 53), (-23, 58, -12, 56.5, -3, 55.5), (5, 54.6, 12, 58.5, 19, 55.5),
                                          (28, 51, 29.5, 39, 24, 31), (20, 25.5, 11, 23.5, 3, 25.5), (-7, 28, -13, 32.5, -19, 32.5),
                                          (-24, 32.5, -26, 28, -30, 29.5)]), lying: 16)

    /// The body under the head, from what the owner chose. Long legs mean a tall dog: with a light build a greyhound,
    /// with a heavy one a mastiff.
    private static func proportions(_ l: PetAppearance) -> Proportions {
        let light = l.build == .slim, flat = l.shape.muzzle == .flat, far = l.shape.muzzle == .long
        var p = Proportions(neck: flat ? CGPoint(12, 21) : far ? CGPoint(15, 25) : CGPoint(12, 25))
        switch l.shape.legs {
        case .normal: if light { p.head = 1.12; p.neck = CGPoint(13, 26) }        // a toy dog: all head and ears
        case .short: p.legs = 0.6; p.span = 1.5; p.neck = CGPoint(16, 21); p.bone = 1.05; p.depth = 0.94
        case .long where light: p.legs = 1.32; p.span = 1.22; p.neck = CGPoint(18, 33); p.head = 0.84; p.chest = 5; p.tuck = 9
        case .long: p.legs = 1.22; p.span = 1.34; p.neck = CGPoint(18, 25); p.head = 0.84; p.bone = 1.2; p.depth = 1.16; p.chest = 4
        }
        switch l.build {
        case .slim: p.depth *= 0.8; p.bone *= 0.78; p.neckWidth = 0.8; p.tuck += 4
        case .normal: break
        case .chubby: p.depth *= 1.2; p.bone *= 1.14; p.neckWidth = 1.18; p.belly = 7
        case .round: p.depth *= 1.5; p.bone *= 1.26; p.neckWidth = 1.44; p.belly = 17; p.span *= 1.1; p.head *= 1.04
        }
        return p
    }

    private static func tail(_ l: PetAppearance) -> TailForm? {
        let curly = l.fur == .curly
        return switch l.shape.tail {
        case .normal where l.fur == .long && l.shape.muzzle == .long:       // a shepherd's sabre, hanging
            TailForm(angles: [228, 6, 2, -8, -12, -14, -14], length: 6, radius: (5.2, 5.6, 3.6), freedom: 0.1)
        case .normal: nil
        case .curled: TailForm(angles: [114, -14, -24, -32, -36, -38, -38, -34, -30], length: 4.9, radius: l.fur == .long ? (6, 8.6, 6.4) : (4.8, 4.4, 3.4), freedom: 0.45)
        case .short: TailForm(angles: [122, -6, -4], length: curly ? 5.6 : 4.4, radius: curly ? (3.2, 3.6, 7) : (4.8, 4.2, 3.2), freedom: 0.7)
        }
    }

    let look: PetAppearance, coat: QuadCoat, place: HeadPlace, size: Double
    private let form: Form

    init(_ look: PetAppearance) {
        self.look = look
        form = Form(look)
        var q = Self.frame.shaped(Self.proportions(look), tail: Self.tail(look))
        q.hair = look.fur == .long ? 3 : look.fur == .curly ? 2.6 : 0
        let ruff = look.shape.tail == .curled ? 1.6 : 1.15
        q.mane = look.fur == .long ? 4.5 * ruff : q.hair
        place = HeadPlace(from: Self.frame.head, to: q.head, size: Self.proportions(look).head)
        let top = Self.uprightEar(Self.nearEar, near: true, form.upright).outer.boundingBoxOfPath
            .union(Self.uprightEar(Self.farEar, near: false, form.upright).outer.boundingBoxOfPath).maxY
        size = Self.fit(&q, place, bite: form.bite, chin: 54, top: top, nibble: Self.nibble)
        coat = QuadCoat(look, q, sock: 14 * min(1, q.legs + 0.1), ruff: ruff)
    }

    private static let nearEar = CGPoint(20, 81), farEar = CGPoint(33, 83)
    var joints: HeadJoints { HeadJoints(earNear: Self.nearEar, earFar: Self.farEar, eye: form.eye, mouth: form.mouth,
                                         crown: CGPoint(27.5, skull.boundingBoxOfPath.maxY - 3), hatSize: 1.08, yawn: yawn) }
    private var yawn: CGPoint { CGPoint(form.smile.0.x - 6.5, form.smile.0.y - 2.4) }
    var bareHead: CGRect { form.skull.boundingBoxOfPath.union(look.ears == .upright ? ear(near: true).outer.boundingBoxOfPath.union(ear(near: false).outer.boundingBoxOfPath) : .null) }

    // MARK: Head

    /// What the length of the muzzle changes about a head.
    private struct Form {
        var skull: CGPath, eye = CGPoint(38.5, 74.5), eyeSize = 1.0
        /// How far the nose has moved from where it is on the standard head, and its size.
        var nose = CGPoint.zero, noseSize = 1.0
        var smile: (CGPoint, CGPoint, CGPoint, CGPoint)
        var muzzle: CGRect, mask: CGRect, dots = CGPoint.zero
        /// Where the tongue hangs, and the point that goes into the bowl.
        var mouth = CGPoint(47, 61), bite = CGPoint(57, 63)
        var upright = 1.0, floppy = 1.0
        var wrinkles = false, flews = false

        init(_ l: PetAppearance) {
            let light = l.build == .slim, heavy = l.build == .chubby || l.build == .round
            switch l.shape.muzzle {
            case .normal:
                skull = Shape.closed((10, 69), [(10.5, 80, 18, 87, 28, 87), (36, 87, 41.5, 83.5, 43.6, 78.2), (44.6, 75.8, 47, 75.4, 50, 75),
                                                (54, 74.6, 58.5, 74, 60, 71), (61.4, 67, 58.5, 62, 53, 60.6), (47, 59.2, 44, 58.4, 41, 56.8),
                                                (36, 54, 30, 53.4, 25, 54), (16, 55, 9.8, 60, 10, 69)])
                smile = (CGPoint(57.4, 67.6), CGPoint(56, 62.6), CGPoint(47, 60.6), CGPoint(41.6, 65.4))
                muzzle = CGRect(x: 37, y: 56.5, width: 32, height: 19); mask = CGRect(x: 34, y: 54.5, width: 42, height: 28)
                if l.shape.legs == .long, heavy {       // hanging lips
                    flews = true; noseSize = 1.12
                    skull = Shape.closed((10, 69), [(10.5, 80, 18, 87, 28, 87), (36, 87, 41.5, 83.5, 44, 78.8), (45.4, 76.6, 48, 76.6, 51, 76.4),
                                                    (56, 76, 60.6, 75, 61.6, 71), (62.6, 65.6, 61, 58, 54.6, 55.4), (50, 53.6, 46.4, 55.6, 42.6, 55),
                                                    (37, 52.6, 30, 52.6, 25, 53.4), (16, 55, 9.8, 60, 10, 69)])
                    smile = (CGPoint(58.6, 68), CGPoint(57.6, 61.6), CGPoint(49, 57.4), CGPoint(42.4, 63.6))
                    muzzle = CGRect(x: 36, y: 53, width: 34, height: 23)
                }
            case .long:
                skull = Shape.closed((10, 69), [(10.5, 79, 17, 85.4, 26, 85.4), (34, 85.4, 40, 82, 43.6, 78.6), (49, 76.4, 57, 75.8, 63, 74.8),
                                                (68, 74, 71.8, 72.8, 72.2, 69.2), (72.4, 65.4, 68.4, 62.4, 62, 61.4), (54, 60, 47, 58.4, 41, 56.8),
                                                (36, 54, 30, 53.4, 25, 54), (16, 55, 9.8, 60, 10, 69)])
                nose = CGPoint(11, -0.6); noseSize = 0.95; dots = CGPoint(9, -1)
                smile = (CGPoint(68.4, 66.8), CGPoint(66, 62), CGPoint(53, 60.6), CGPoint(43.6, 65))
                muzzle = CGRect(x: 38, y: 56, width: 42, height: 18); mask = CGRect(x: 36, y: 54.5, width: 50, height: 25)
                mouth = CGPoint(54, 61.4); bite = CGPoint(67, 63.4)
            case .flat:
                skull = Shape.closed((7.5, 70), [(8, 83, 17, 89, 28.5, 89), (39, 89, 46.6, 84, 48, 77.6), (48.6, 75, 51, 74, 52.6, 71.4),
                                                 (55, 67, 55.4, 59.6, 51.6, 56), (48, 52.8, 42, 52.2, 36, 52.4), (30, 51.6, 24, 51.6, 19, 53.4),
                                                 (10.4, 57, 7, 62, 7.5, 70)])
                eye = CGPoint(37.6, 73); eyeSize = 1.18
                nose = CGPoint(-6.6, -1.4); noseSize = 0.92; dots = CGPoint(-4.4, -3.6)
                smile = (CGPoint(51.2, 66), CGPoint(50.8, 61.4), CGPoint(42.4, 67), CGPoint(37.4, 59))
                muzzle = CGRect(x: 36, y: 53, width: 28, height: 21); mask = CGRect(x: 26, y: 50, width: 44, height: 34)
                mouth = CGPoint(46, 60.6); bite = CGPoint(52.4, 60); wrinkles = true
            }
            floppy = l.shape.muzzle == .flat ? 0.66 : l.shape.legs == .long && light ? 0.72 : l.shape.legs == .short ? 1.14 : flews ? 0.92 : light ? 0.8 : 1
            upright = l.shape.tail == .curled ? 0.84 : l.shape.legs == .normal && light ? 1.28 : l.shape.muzzle == .long ? 1.1 : 1
        }
    }

    private var skull: CGPath {
        let p = form.skull
        switch look.fur {
        case .short: return p
        case .long: return Shape.furry(p, every: 5.5, lay: CGPoint(-0.7, -0.7)) { $0.y < 72 && $0.x < 36 ? 5 * coat.ruff : 0 }
        case .curly:        // a topknot
            return Shape.furry(p.union(Shape.ellipse(CGPoint(25, 83), 15.5, 10)), every: 6, curls: true) { $0.x < 41 || $0.y < 58 ? 2.7 : 0 }
        }
    }

    private static func uprightEar(_ p: CGPoint, near: Bool, _ size: Double) -> (outer: CGPath, inner: CGPath?) {
        let t = CGAffineTransform(translationX: p.x, y: p.y).rotated(by: (near ? 14 : -4) * .pi / 180).scaledBy(x: (1 + size) / 2, y: size)
        return (Shape.moved(Shape.closed((-8, -7), [(-9.5, 2, -7.6, 11.4, -3, 17.4), (-1.8, 19, 0.4, 18.8, 1.6, 17.2), (6, 11, 9, 3.4, 8.6, -5),
                                                    (5, -8, -4, -9, -8, -7)]), t),
                Shape.moved(Shape.closed((-4.4, -3), [(-5, 3, -3.6, 9, -1.4, 13.2), (2.6, 9, 5, 3.4, 5, -3), (3, -4.5, -2, -4.5, -4.4, -3)]), t))
    }

    private func ear(near: Bool) -> (outer: CGPath, inner: CGPath?) {
        let p = near ? Self.nearEar : Self.farEar
        guard look.ears == .floppy else { return Self.uprightEar(p, near: near, form.upright) }
        let flap = Shape.closed((9, 3), [(5, 8.5, -7, 7.5, -10, -1), (-12.5, -9, -13, -20, -8, -25.5), (-4, -29.5, 3, -27, 6, -20), (9, -13, 11.5, -4, 9, 3)])
        // A greyhound lays them back.
        let back = look.shape.legs == .long && look.build == .slim ? -34.0 : 0
        return (Shape.moved(flap, CGAffineTransform(translationX: p.x + (near ? -1 : 1), y: p.y - 1).rotated(by: ((near ? -4 : 16) + back) * .pi / 180)
            .scaledBy(x: form.floppy, y: form.floppy)), nil)
    }

    private func headCoat(_ c: CGContext) {
        let second = look.patternColor
        Paint.blob(c, look[.muzzle], in: form.muzzle, soft: form.wrinkles ? 0.7 : 0.6)
        switch look.pattern {
        case .solid: break
        case .points: Paint.blob(c, second, in: form.mask, soft: 0.45)
        case .bicolor:      // a blaze over the forehead and a white muzzle
            c.addPath(Shape.closed((35, 90), [(40, 86, 43, 82, 44.6, 77), (45, 71.5, 40, 68, 33, 64), (27, 60, 25, 54, 27, 50), (90, 46, 90, 90, 35, 90)]))
            c.setFillColor(second.cg); c.fillPath()
        case .patches:
            Paint.blob(c, second, center: CGPoint(33, 77.5), rx: 14, ry: 13, soft: 0.9)
        case .tabby:
            c.setStrokeColor(second.cg(0.55)); c.setLineCap(.round); c.setLineWidth(2.3)
            for (a, b, m) in [(CGPoint(35, 88), CGPoint(37, 82), CGPoint(37.4, 85)), (CGPoint(29, 88), CGPoint(30, 81.5), CGPoint(31, 85)),
                              (CGPoint(31, 65), CGPoint(16, 68), CGPoint(24, 63)), (CGPoint(32, 59.6), CGPoint(18, 60), CGPoint(26, 57))] {
                c.move(to: a); c.addQuadCurve(to: b, control: m); c.strokePath()
            }
        }
        // A light spot over the eye where muzzle and face differ a lot (black and tan).
        let f = look[.face], m = look[.muzzle]
        if look.pattern != .bicolor, look.pattern != .points, f.luma < 0.3, m.luma - f.luma > 0.15 {
            Paint.blob(c, m, center: form.eye + CGPoint(1, 7.5), rx: 3.8, ry: 2.8, soft: 0.5)
        }
        if coat.curly { Paint.curls(c, CGRect(x: 6, y: 52, width: 33, height: 44), on: look[.face], soft: false) }
    }

    private func face(_ c: CGContext) {
        let muzzle = coat.white ?? coat.points ?? look[.muzzle]
        let ink = muzzle.luma < 0.2 ? muzzle.mixed(.white, 0.4) : muzzle.mixed(PetColor(0x2A1510), 0.78)
        Paint.blob(c, PetColor(0xF08C8C), center: CGPoint(36, 64), rx: 5.4, ry: 3.4, soft: 0.1, alpha: 0.26)
        if form.wrinkles {      // folds on the forehead and beside the nose
            c.setStrokeColor((look[.face].luma < 0.2 ? PetColor(0x9AA0B4) : look[.face].shade).cg(0.5)); c.setLineWidth(1.3); c.setLineCap(.round)
            for (a, b, m) in [(CGPoint(33, 84), CGPoint(44, 81.4), CGPoint(39, 86.4)), (CGPoint(36, 87), CGPoint(43, 85.2), CGPoint(40, 88)),
                              (CGPoint(47.6, 76.4), CGPoint(41, 65), CGPoint(43.4, 72))] {
                c.move(to: a); c.addQuadCurve(to: b, control: m); c.strokePath()
            }
        }
        // The smile.
        let m = form.smile
        c.setStrokeColor(ink.cg(0.85)); c.setLineWidth(1.25); c.setLineCap(.round)
        c.move(to: m.0); c.addCurve(to: m.3, control1: m.1, control2: m.2); c.strokePath()
        c.setFillColor(ink.cg(0.35))
        for p in [CGPoint(50.6, 68.4), CGPoint(48, 66.8), CGPoint(51.6, 66.2)] {
            c.fillEllipse(in: CGRect(x: p.x + form.dots.x - 0.5, y: p.y + form.dots.y - 0.5, width: 1, height: 1))
        }
        // The nose, large and shiny.
        c.saveGState(); defer { c.restoreGState() }
        c.translateBy(x: 57 + form.nose.x, y: 72.4 + form.nose.y); c.scaleBy(x: form.noseSize, y: form.noseSize); c.translateBy(x: -57, y: -72.4)
        let nose = Shape.closed((53.4, 74.6), [(55, 77, 60.4, 76.6, 61.4, 73.4), (62, 70.6, 59.4, 68, 57.2, 68.2), (54.6, 68.6, 52, 72, 53.4, 74.6)])
        c.addPath(nose); c.setFillColor(look[.nose].cg); c.fillPath()
        if look[.nose].luma < 0.2, muzzle.luma < 0.25 {
            c.addPath(nose); c.setStrokeColor(PetColor(0x9AA0B4).cg(0.5)); c.setLineWidth(0.6); c.strokePath()
        }
        c.setFillColor(PetColor.white.cg(0.5)); c.fillEllipse(in: CGRect(x: 56, y: 73.2, width: 3, height: 1.7))
    }

    private var eyeBox: CGRect { CGRect(x: form.eye.x - 4.5, y: form.eye.y - 5.3, width: 9, height: 10.6) }

    private func eye(_ c: CGContext) {
        c.translateBy(x: form.eye.x, y: form.eye.y); c.scaleBy(x: form.eyeSize, y: form.eyeSize); c.translateBy(x: -form.eye.x, y: -form.eye.y)
        let r = eyeBox, iris = look[.eyes], face = look[.face]
        c.setFillColor(face.luma < 0.3 ? face.mixed(.white, 0.42).cg : face.mixed(PetColor(0x2A1510), 0.5).cg)
        c.fillEllipse(in: r.insetBy(dx: -0.8, dy: -0.8))
        c.setFillColor(iris.mixed(.black, 0.5).cg); c.fillEllipse(in: r)
        Paint.blob(c, iris, center: CGPoint(r.midX + 0.3, r.minY + 2.8), rx: 4.2, ry: 3.2, soft: 0.2, alpha: 0.95)
        c.setFillColor(PetColor(0x120C0C).cg); c.fillEllipse(in: CGRect(x: r.midX - 2.7, y: r.minY + 2.4, width: 6, height: 7))
        c.setFillColor(PetColor.white.cg); c.fillEllipse(in: CGRect(x: r.midX + 0.4, y: r.maxY - 4.6, width: 2.9, height: 3.2))
        c.setFillColor(PetColor.white.cg(0.7)); c.fillEllipse(in: CGRect(x: r.midX - 2.4, y: r.minY + 2.2, width: 1.5, height: 1.5))
    }

    func head() -> (behind: [RigPart], front: [RigPart]) {
        let L = look, skull = skull
        let earColor = coat.points ?? (L.pattern == .patches ? L.patternColor : L[.ears])
        func ear(_ near: Bool) -> RigPart {
            var e = self.ear(near: near)
            let color = near ? earColor : QuadCoat.far(earColor), hangs = L.ears == .floppy
            if L.fur == .long, hangs { e.outer = Shape.furry(e.outer, every: 5, lay: CGPoint(0, -0.8)) { $0.y < 81 - 15 * form.floppy ? 4 : 0 } }
            if L.fur == .curly, hangs { e.outer = Shape.furry(e.outer, every: 5.5, curls: true) { _ in 2.6 } }
            let outer = e.outer
            return RigPart(id: near ? .earNear : .earFar, path: outer, outline: earColor.contour) { c in
                Paint.fur(c, outer, base: color, depth: 0.8, melt: near && !hangs ? [.init(Self.nearEar + CGPoint(2, -9), 10)] : []) { c in
                    if let inner = e.inner { c.addPath(inner); c.setFillColor(L[.innerEars].mixed(color, 0.2).cg(0.9)); c.fillPath() }
                }
            }
        }
        let tongue = Shape.closed((-3.6, 1.6), [(-4.2, -4, -3.4, -9, 0, -9), (3.4, -9, 4.2, -4, 3.6, 1.6), (2, 2.4, -2, 2.4, -3.6, 1.6)])
        let hanging = Shape.moved(tongue, CGAffineTransform(translationX: form.mouth.x, y: form.mouth.y))
        let lid = coat.points.map { L[.face].mixed($0, 0.6) } ?? (L.pattern == .patches ? L.patternColor : L[.face])
        return ([ear(false)], [
            RigPart(id: .tongue, path: hanging, outline: PetColor(0xC25A66)) { Paint.fur($0, hanging, base: PetColor(0xF28C98), depth: 0.6, edge: 0.7) },
            RigPart(id: .head, path: skull, outline: L[.face].contour) { c in
                Paint.fur(c, skull, base: L[.face]) { headCoat($0) }
                face(c)
            },
            RigPart(id: .eye, path: CGPath(ellipseIn: eyeBox.insetBy(dx: -1, dy: -1), transform: nil), outline: nil) { eye($0) },
            FacePaint.mouth(at: yawn, width: 11, height: 11),
            FacePaint.eyelid(at: form.eye, width: 9 * form.eyeSize, on: lid),
            ear(true),
        ])
    }
}
