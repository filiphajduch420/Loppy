import CoreGraphics
import PetCore

/// The cat: slender and low, a round head with triangular ears, and a long tail that is never quite still.
struct CatRig: QuadRig {
    static let canvas = CGRect(x: -98, y: -14, width: 180, height: 130)
    static let wideCanvas = CGRect(x: -128, y: -18, width: 214, height: 134)
    static let height: CGFloat = 84.52
    static let gait = Gait(stride: 36, duty: 0.62, lift: 5, takeoff: [0.25, 0.75, 0, 0.5], start: 0)

    private nonisolated(unsafe) static let frame = Quad(
        shoulder: CGPoint(13, 29), hip: CGPoint(-25, 30), upper: 13.5, fore: 14, thigh: 14, shin: 14,
        stand: [13, 19, -27, -18], wrist: CGPoint(-0.5, 5), hock: CGPoint(-6, 10.5),
        neck: CGPoint(9, 33), head: CGPoint(26, 50), neckRadius: (10, 12.5),
        tailRoot: CGPoint(-32, 36), tailLength: 6, tailAngles: [162, -4, -8, -11, -12, -11, -8, 2, 12, 16], tailRadius: (4.2, 3.6, 3),
        arm: (7.5, 4.8, 4), leg: (11, 5.4, 3.5), paw: (5, 8, 6.4),
        trunk: Shape.closed((-30, 20.5), [(-38, 24, -39.5, 36, -31, 41), (-24, 45, -14, 43.5, -4, 42.5), (4, 42, 12, 45.5, 18, 43),
                                          (25, 40, 27, 31, 22, 24.5), (18, 19.5, 10, 18, 2, 19), (-8, 20.5, -14, 23, -20, 23),
                                          (-24, 23, -26, 19.5, -30, 20.5)]), lying: 14)

    private static func proportions(_ l: PetAppearance) -> Proportions {
        let light = l.build == .slim, flat = l.shape.muzzle == .flat, far = l.shape.muzzle == .long
        var p = Proportions(neck: flat ? CGPoint(12, 18.5) : far ? CGPoint(15, 23) : CGPoint(13, 21))
        if flat { p.head = 1.1; p.bone = 1.1 }
        if far { p.head = 0.95 }
        switch l.shape.legs {
        case .normal: break
        case .short: p.legs = 0.62; p.span *= 1.16; p.bone *= 1.05; p.depth = 0.92
        case .long: p.legs = 1.22; p.span *= 1.08; p.neck = p.neck + CGPoint(1, light ? 4 : 2); p.head *= 0.94; p.tuck = 3
        }
        switch l.build {
        case .slim: p.depth *= 0.78; p.bone *= 0.82; p.neckWidth = 0.78; p.tuck += 3
        case .normal: break
        case .chubby: p.depth *= 1.24; p.bone *= 1.14; p.neckWidth = 1.16; p.belly = 5
        case .round: p.depth *= 1.62; p.bone *= 1.26; p.neckWidth = 1.44; p.belly = 13; p.span *= 1.1; p.head *= 1.04
        }
        return p
    }

    private static func tail(_ l: PetAppearance) -> TailForm? {
        switch l.shape.tail {
        case .normal: nil
        case .curled: TailForm(angles: [118, -10, -18, -28, -36, -40, -40, -36, -26, -16], length: 5.4, radius: (4.2, 3.8, 3.2), freedom: 0.5)
        case .short: TailForm(angles: [138, -8, -6], length: 4.2, radius: (4.6, 4.6, 3.8), freedom: 0.6)
        }
    }

    let look: PetAppearance, coat: QuadCoat, place: HeadPlace, size: Double
    private let form: Form

    init(_ look: PetAppearance) {
        self.look = look
        form = Form(look)
        var q = Self.frame.shaped(Self.proportions(look), tail: Self.tail(look))
        q.hair = look.fur == .long ? 3 : look.fur == .curly ? 1.5 : 0
        let ruff = look.shape.muzzle == .flat ? 1.5 : 1.0
        q.mane = look.fur == .long ? 4.5 * ruff : q.hair
        place = HeadPlace(from: Self.frame.head, to: q.head, size: Self.proportions(look).head)
        let top = Self.uprightEar(form.nearEar, near: true, form.upright).outer.boundingBoxOfPath
            .union(Self.uprightEar(form.farEar, near: false, form.upright).outer.boundingBoxOfPath).maxY
        size = Self.fit(&q, place, bite: form.bite, chin: 39.5, top: top, nibble: Self.nibble)
        coat = QuadCoat(look, q, sock: 11 * min(1, q.legs + 0.1), ruff: ruff)
    }

    var joints: HeadJoints { HeadJoints(earNear: form.nearEar, earFar: form.farEar, eye: form.eye, mouth: form.bite, hanging: 0.3,
                                         crown: CGPoint((form.nearEar.x + form.farEar.x) / 2 + 0.5, form.skull.boundingBoxOfPath.maxY - 3), yawn: yawn) }
    private var yawn: CGPoint { CGPoint(46.6, 52) + form.nose }
    var bareHead: CGRect { form.skull.boundingBoxOfPath.union(ear(near: true).outer.boundingBoxOfPath).union(ear(near: false).outer.boundingBoxOfPath) }

    // MARK: Head

    /// What the length of the muzzle changes about a head.
    private struct Form {
        var skull: CGPath, eye = CGPoint(37, 56.5), eyeSize = 1.0
        var nearEar = CGPoint(22, 66), farEar = CGPoint(36, 67), upright = 1.0
        var nose = CGPoint.zero, mouth = CGPoint(42, 48.8)
        var muzzle = CGRect(x: 34.5, y: 40, width: 25, height: 17), mask = CGRect(x: 26, y: 38, width: 40, height: 32)
        var bite = CGPoint(47, 45)

        init(_ l: PetAppearance) {
            switch l.shape.muzzle {
            case .normal:
                skull = Shape.closed((12, 53), [(12.5, 64, 20, 71, 30, 71), (38, 71, 44, 66.5, 46.4, 60), (47.2, 57.6, 48.6, 56.8, 50, 55.6),
                                                (52.4, 53.4, 51.8, 48, 47.6, 45), (43, 41, 36, 39, 29, 39.4), (18, 40, 11.6, 44.5, 12, 53)])
            case .long:         // a wedge from the big ears to the nose
                skull = Shape.closed((13, 54), [(14, 63.5, 20, 69.8, 29, 69.8), (37, 69.8, 43.6, 65.6, 47, 60.4), (49.6, 57.6, 53.6, 56, 56.4, 53.2),
                                                (58.4, 50.2, 56.8, 46.2, 52, 44.4), (45, 41.8, 38, 40.6, 30, 41.2), (20, 42, 12.6, 46.4, 13, 54)])
                eye = CGPoint(37.4, 56); eyeSize = 0.92; upright = 1.24
                nose = CGPoint(5.4, -2); mouth = CGPoint(45.6, 47.6); bite = CGPoint(52, 45)
                muzzle = CGRect(x: 38, y: 39.4, width: 26, height: 17); mask = CGRect(x: 29, y: 37, width: 42, height: 31)
            case .flat:         // round as a ball, the nose between the eyes
                skull = Shape.closed((8, 54), [(8, 67.5, 17.6, 74, 29.6, 74), (40.4, 74, 47.4, 69, 48.8, 61.6), (49, 59, 49.8, 58, 50, 56),
                                               (50.4, 51, 50.6, 46, 46, 42), (41, 38, 34, 36.8, 27, 37.4), (15.4, 38.4, 8, 44, 8, 54)])
                eye = CGPoint(36, 56); eyeSize = 1.14; upright = 0.76
                nearEar = CGPoint(18, 67.4); farEar = CGPoint(37, 69.4)
                nose = CGPoint(-1.4, 2.4); mouth = CGPoint(39.6, 45.4); bite = CGPoint(51.5, 45)
                muzzle = CGRect(x: 34, y: 38, width: 25, height: 19); mask = CGRect(x: 26, y: 38, width: 38, height: 32)
            }
        }
    }

    private var skull: CGPath {
        switch look.fur {
        case .short: form.skull
        case .long: Shape.furry(form.skull, every: 5, lay: CGPoint(-0.9, -0.5)) { $0.y < 54 && $0.x < 36 ? 4.6 * coat.ruff : 0 }      // cheeks
        case .curly: Shape.furry(form.skull, every: 6.5, curls: true) { $0.y < 55 && $0.x < 36 ? 1.5 : 0 }
        }
    }

    private static func uprightEar(_ p: CGPoint, near: Bool, _ size: Double) -> (outer: CGPath, inner: CGPath) {
        let t = CGAffineTransform(translationX: p.x, y: p.y).rotated(by: (near ? 14 : -9) * .pi / 180).scaledBy(x: (1 + size) / 2, y: size)
        return (Shape.moved(Shape.closed((-8.5, -7), [(-8.5, 2, -6, 11, -2.6, 16.4), (-1.6, 18, 0.2, 18, 1.2, 16.4), (4.6, 11, 8, 4, 9, -5),
                                                      (5, -8, -4, -9, -8.5, -7)]), t),
                Shape.moved(Shape.closed((-4.6, -3), [(-4.6, 3, -3, 9, -1, 13), (2, 9, 4.8, 3, 5.4, -3), (3, -4.5, -2, -4.5, -4.6, -3)]), t))
    }

    private func ear(near: Bool) -> (outer: CGPath, inner: CGPath) {
        let p = near ? form.nearEar : form.farEar
        let t = CGAffineTransform(translationX: p.x, y: p.y).rotated(by: (near ? 14 : -9) * .pi / 180)
        if look.ears == .floppy {       // a Scottish Fold: small caps bent forward
            return (Shape.moved(Shape.closed((-8.5, -6), [(-9.5, 1, -7, 6, -2, 6.6), (3, 6.8, 8, 3, 10.4, -3), (10.6, -4.8, 8.6, -5.6, 7, -4.4), (3, -7, -4, -9, -8.5, -6)]), t),
                    Shape.moved(Shape.closed((-3, -5), [(-1, -1, 4, 0.4, 9.6, -3.4), (6, -6.6, 0, -7.6, -3, -5)]), t))
        }
        return Self.uprightEar(p, near: near, form.upright)
    }

    private func headCoat(_ c: CGContext) {
        let second = look.patternColor
        Paint.blob(c, look[.muzzle], in: form.muzzle, soft: 0.55)
        switch look.pattern {
        case .solid: break
        case .points: Paint.blob(c, second, in: form.mask, soft: 0.42)
        case .bicolor:      // a white muzzle running up between the eyes
            c.addPath(Shape.closed((43.5, 74), [(43, 66, 43.5, 62, 43.4, 58), (43, 52, 36, 50, 31, 45), (28, 41, 28, 37, 30, 34),
                                                (62, 34, 62, 74, 43.5, 74)]))
            c.setFillColor(second.cg); c.fillPath()
        case .patches:
            Paint.blob(c, second, center: CGPoint(25, 64), rx: 14, ry: 12, soft: 0.88)
            Paint.blob(c, second, center: CGPoint(33, 68), rx: 9, ry: 7, soft: 0.86)
        case .tabby:
            c.setStrokeColor(second.cg(0.66)); c.setLineCap(.round); c.setLineWidth(2.1)
            for (a, b, m) in [(CGPoint(41, 70), CGPoint(41.5, 64), CGPoint(42.4, 67)), (CGPoint(35.5, 72), CGPoint(36.5, 65.4), CGPoint(37, 69)),
                              (CGPoint(30, 72), CGPoint(30.5, 66), CGPoint(31.4, 69)),
                              (CGPoint(29.5, 54.5), CGPoint(15, 57), CGPoint(22, 53.4)), (CGPoint(30, 49), CGPoint(17, 48), CGPoint(24, 46.6))] {
                c.move(to: a); c.addQuadCurve(to: b, control: m); c.strokePath()
            }
        }
    }

    private func face(_ c: CGContext) {
        let muzzle = coat.white ?? coat.points ?? look[.muzzle]
        let ink = muzzle.luma < 0.2 ? muzzle.mixed(.white, 0.4) : muzzle.mixed(PetColor(0x3A2320), 0.7)
        Paint.blob(c, PetColor(0xF08C8C), center: CGPoint(32, 47), rx: 5, ry: 3.2, soft: 0.1, alpha: 0.3)
        let n = form.nose
        c.addPath(Shape.moved(Shape.closed((47.2, 56.6), [(49, 57.6, 51.6, 56.6, 51.6, 55), (51.4, 53.4, 50, 52.2, 49, 52.2),
                                                          (47.8, 52.6, 46.4, 55, 47.2, 56.6)]), CGAffineTransform(translationX: n.x, y: n.y)))
        c.setFillColor(look[.nose].cg); c.fillPath()
        c.setStrokeColor(ink.cg(0.8)); c.setLineWidth(1.05); c.setLineCap(.round)
        let from = CGPoint(49, 52.2) + n, to = form.mouth
        c.move(to: from)
        if look.shape.muzzle == .flat {     // down first, then a short, slightly offended curve
            c.addCurve(to: to, control1: from + CGPoint(-0.4, -5), control2: to + CGPoint(4, 2.6))
        } else {
            c.addQuadCurve(to: to, control: CGPoint(from.x - 1.4, to.y - 1.2))
        }
        c.strokePath()
        c.setStrokeColor(ink.cg(0.42)); c.setLineWidth(0.65)
        for (y, e, m) in [(51.4, 53.6, 53.6), (49.8, 48.6, 50.2), (48.2, 43.8, 46.8)] {
            let d = (to.y - 48.8) * 0.8
            c.move(to: CGPoint(41.5, y + d)); c.addQuadCurve(to: CGPoint(23, e + d), control: CGPoint(32, m + d)); c.strokePath()
        }
    }

    private var eyeBox: CGRect { CGRect(x: form.eye.x - 5.2, y: form.eye.y - 5.9, width: 10.4, height: 11.8) }

    private func eye(_ c: CGContext) {
        c.translateBy(x: form.eye.x, y: form.eye.y); c.scaleBy(x: form.eyeSize, y: form.eyeSize); c.translateBy(x: -form.eye.x, y: -form.eye.y)
        let r = eyeBox, iris = look[.eyes], face = look[.face]
        c.setFillColor(face.luma < 0.3 ? face.mixed(.white, 0.35).cg : face.mixed(PetColor(0x2A1510), 0.6).cg)
        c.fillEllipse(in: r.insetBy(dx: -0.9, dy: -0.9))
        c.saveGState()
        c.addEllipse(in: r); c.clip()
        c.setFillColor(iris.mixed(.black, 0.1).cg); c.fill(r)
        Paint.linear(c, [iris.mixed(.black, 0.55).cg(0.9), iris.cg(0), iris.mixed(.white, 0.5).cg(0.7)], [0, 0.5, 1],
                     from: CGPoint(r.midX, r.maxY), to: CGPoint(r.midX, r.minY))
        c.restoreGState()
        c.setFillColor(PetColor(0x120C0C).cg); c.fillEllipse(in: CGRect(x: r.midX - 2.2, y: r.minY + 1.3, width: 5.4, height: 9.4))
        c.setFillColor(PetColor.white.cg); c.fillEllipse(in: CGRect(x: r.midX + 0.6, y: r.maxY - 5, width: 3, height: 3.4))
        c.setFillColor(PetColor.white.cg(0.75)); c.fillEllipse(in: CGRect(x: r.midX - 2.8, y: r.minY + 2, width: 1.7, height: 1.7))
    }

    func head() -> (behind: [RigPart], front: [RigPart]) {
        let L = look, earColor = coat.points ?? (L.pattern == .patches ? L.patternColor : L[.ears]), skull = skull
        func ear(_ near: Bool) -> RigPart {
            let e = self.ear(near: near), color = near ? (L.ears == .floppy ? earColor.mixed(earColor.shade, 0.16) : earColor) : QuadCoat.far(earColor)
            return RigPart(id: near ? .earNear : .earFar, path: e.outer, outline: earColor.contour) { c in
                Paint.fur(c, e.outer, base: color, depth: 0.8, melt: near ? [.init(form.nearEar + CGPoint(2, -8), 9)] : []) { c in
                    c.addPath(e.inner)
                    c.setFillColor(L[.innerEars].mixed(color, L.ears == .floppy ? 0.6 : 0.12).cg(0.9)); c.fillPath()
                }
            }
        }
        let lid = coat.points.map { L[.face].mixed($0, 0.95) } ?? L[.face]
        return ([ear(false)], [
            RigPart(id: .head, path: skull, outline: L[.face].contour) { c in
                Paint.fur(c, skull, base: L[.face]) { headCoat($0) }
                face(c)
            },
            RigPart(id: .eye, path: CGPath(ellipseIn: eyeBox.insetBy(dx: -1.4, dy: -1.4), transform: nil), outline: nil) { eye($0) },
            FacePaint.mouth(at: yawn, width: 7.4, height: 10),
            FacePaint.eyelid(at: form.eye, width: 10.4 * form.eyeSize, on: lid),
            ear(true),
        ])
    }
}
