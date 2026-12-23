import CoreGraphics
import PetCore

/// The rabbit's shapes and joints. Drawing and animation share the same transforms, so the pose sheet
/// shows exactly what Core Animation plays.
struct RabbitRig: Rig {
    let look: PetAppearance
    /// Room for every pose, in rig units.
    static let canvas = CGRect(x: -72, y: -22, width: 144, height: 150)
    /// The standing animal's height with upright ears.
    static let height: CGFloat = 96
    static let gait = Gait(stride: 24, duty: 0.6, lift: 3, takeoff: [0.5, 0.56, 0, 0.06], start: 0)

    private static let torsoPivot = CGPoint(x: -14, y: 12)
    private static let headPivot = CGPoint(x: 16, y: 42)
    private static let nearEarPivot = CGPoint(x: 19, y: 60), farEarPivot = CGPoint(x: 26, y: 61)

    /// The lower line of the body with the tail; a fat rabbit that sits up has to sit higher.
    private var keel: [CGPoint] = []
    init(_ look: PetAppearance) {
        self.look = look
        keel = Shape.lowerPoints(torsoPath) + [CGPoint(-38.5 + rear, 13), CGPoint(-44 + rear, 15)]
    }

    // MARK: Joints

    func transforms(_ p: RigPose) -> [PartID: CGAffineTransform] {
        // Upright ears are laid back by a movement; hanging ones only swing a little.
        let lift = look.ears == .upright ? 1 : -0.3
        // The stiff front legs reach a print by swinging from the shoulder.
        func step(_ paw: Paw, _ length: Double) -> Double { asin(max(-0.9, min(0.9, paw.x / length))) * 180 / .pi }
        let root = turn(0, about: .zero, sx: p.scaleX, sy: p.scaleY)
            .concatenating(turn(p.rootRot, about: CGPoint(x: -4, y: 20), dy: p.rootY))
        let upright = turn(p.torsoRot, about: Self.torsoPivot, dy: p.torsoY)
        let up = p.torsoRot > 0 && p.torsoY > 0 ? max(0, -2.6 - keel.reduce(0) { min($0, $1.applying(upright).y) }) : 0
        let torso = turn(p.torsoRot, about: Self.torsoPivot, dy: p.torsoY + up).concatenating(root)
        let head = turn(p.headRot, about: Self.headPivot, dx: p.headX, dy: p.headY).concatenating(torso)
        return [
            .torso: torso, .head: head,
            .tail: turn(p.tail, about: CGPoint(x: -36 + rear, y: 20)).concatenating(torso),
            .hat: head,
            .mouth: turn(0, about: CGPoint(43, 43), sy: max(0.001, p.mouth)).concatenating(head),
            // Between the head and the chest, so it follows the head half way.
            .neckwear: turn(p.headRot * 0.4, about: Self.headPivot, dx: p.headX * 0.85, dy: p.headY * 0.6).concatenating(torso),
            .earNear: turn(p.earNear * lift, about: Self.nearEarPivot).concatenating(head),
            .earFar: turn(p.earFar * lift, about: Self.farEarPivot).concatenating(head),
            .eye: turn(0, about: CGPoint(x: 31, y: 49.5), sy: p.eye < 0.2 ? 0.001 : p.eye).concatenating(head),
            .eyelid: turn(0, about: CGPoint(x: 31, y: 48), sy: p.eye < 0.2 ? 1 : 0.001).concatenating(head),
            .armNear: turn(p.armNear + step(p.foreNear, 20), about: CGPoint(x: 13, y: 20), dy: p.foreNear.y).concatenating(torso),
            .armFar: turn(p.armFar + step(p.foreFar, 20), about: CGPoint(x: 20, y: 20), dy: p.foreFar.y).concatenating(torso),
            .haunch: turn(p.haunch, about: CGPoint(x: -15, y: 18)).concatenating(root),
            .footNear: turn(p.footNear, about: CGPoint(x: -20, y: 6), dx: p.footX + p.hindNear.x, dy: p.hindNear.y).concatenating(root),
            .footFar: turn(p.footFar, about: CGPoint(x: -13, y: 6), dx: p.footX + p.hindFar.x, dy: p.hindFar.y).concatenating(root),
        ]
    }

    // MARK: Shapes

    /// Width and height of the body: a fat rabbit is a loaf that spreads backwards, its belly is on the ground anyway.
    private var girth: (wide: Double, high: Double) {
        switch look.build { case .slim: (0.93, 0.87); case .normal: (1, 1); case .chubby: (1.09, 1.08); case .round: (1.23, 1.17) }
    }
    /// The rear moves back with the girth, and the tail with it.
    private var rear: Double { -35 * (girth.wide - 1) }

    private var torsoPath: CGPath {
        let g = girth
        return Shape.warped(Shape.closed((-24, 3), [(-39, 3, -43, 17, -39, 30), (-35, 45, -20, 53, -4, 51), (6, 50, 12, 52, 20, 47),
                                                    (30, 41, 32, 27, 27, 16), (23, 7, 14, 3, 4, 3)])) { p in
            CGPoint(-4 + (p.x + 4) * (p.x < -4 ? g.wide : 1 + (g.wide - 1) * 0.6), 3 + (p.y - 3) * g.high)
        }
    }

    /// Cheeks and chin grow, the crown with the ears stays.
    private var headPath: CGPath {
        let k = look.build == .round ? 0.13 : look.build == .chubby ? 0.05 : look.build == .slim ? -0.05 : 0
        return Shape.warped(Self.headPath) { p in
            let low = min(1, max(0, (56 - p.y) / 18)) * min(1, max(0, (44 - p.x) / 10))
            return CGPoint(p.x + (p.x - 27) * k * low, p.y + (p.y - 46) * k * low)
        }
    }

    var body: CGRect {
        let b = torsoPath.boundingBoxOfPath
        return CGRect(x: b.minX, y: 0, width: 47 - b.minX, height: look.ears == .upright ? 96 : 68)
    }
    var bite: CGPoint { CGPoint(45, 40) }
    var pace: Double { 1 }

    private static var headPath: CGPath { Shape.closed((8, 44), [(7, 56, 15, 65, 26, 65), (36, 65, 42, 58, 45, 51), (48, 45, 47, 38, 41, 35),
                                                 (34, 31, 24, 30, 17, 33), (11, 35, 8, 39, 8, 44)]) }

    private static func earPath(_ style: EarStyle, at p: CGPoint, length: Double, lean: Double, wide: Double) -> CGPath {
        // Drawn upwards from its root, then leaned or let down.
        let w = wide
        let e = Shape.closed((-w * 0.32, -4), [(-w * 0.62, length * 0.25, -w * 0.66, length * 0.7, -w * 0.1, length),
                                        (w * 0.05, length + 1.6, w * 0.2, length + 1, w * 0.3, length * 0.97),
                                        (w * 0.72, length * 0.68, w * 0.6, length * 0.25, w * 0.34, -4)])
        var t = CGAffineTransform(translationX: p.x, y: p.y).rotated(by: lean * .pi / 180)
        return e.copy(using: &t) ?? e
    }

    private static func ear(_ look: PetAppearance, near: Bool) -> (outer: CGPath, inner: CGPath?) {
        let e = ear(look.ears, near: near)
        guard look.fur == .long, look.ears == .floppy else { return e }
        return (Shape.furry(e.outer, every: 5, lay: CGPoint(0, -0.8)) { $0.y < 45 ? 3 : 0 }, e.inner)       // a fringe
    }

    private static func ear(_ style: EarStyle, near: Bool) -> (outer: CGPath, inner: CGPath?) {
        let p = near ? nearEarPivot : farEarPivot
        if style == .upright {
            return (earPath(style, at: p, length: 35, lean: near ? 16 : 2, wide: 12.5),
                    earPath(style, at: CGPoint(x: p.x + (near ? -0.6 : 0.4), y: p.y + 3), length: 26, lean: near ? 16 : 2, wide: 6.6))
        }
        return (lopEar(at: near ? CGPoint(x: p.x - 1, y: p.y) : CGPoint(x: p.x + 1, y: p.y + 0.5), tilt: near ? 0 : 14), nil)
    }

    /// A hanging ear: a rounded fold at the crown, widest near the tip.
    private static func lopEar(at p: CGPoint, tilt: Double) -> CGPath {
        let e = Shape.closed((6, 3), [(4, 7.5, -6, 7, -9, -3), (-12, -13, -14, -24, -10, -31), (-7, -36, 1, -36, 4, -30),
                               (8, -21, 9, -4, 6, 3)])
        var t = CGAffineTransform(translationX: p.x, y: p.y).rotated(by: tilt * .pi / 180)
        return e.copy(using: &t) ?? e
    }

    private static func leg(x: Double, top: Double, width w: Double, paw: Double) -> CGPath {
        Shape.closed((x - w / 2, top), [(x - w * 0.6, top * 0.5, x - w * 0.5, 3, x - w * 0.42, 2.4),
                                 (x - w * 0.2, -0.4, x + paw * 0.7, -0.4, x + paw, 1.6),
                                 (x + paw * 1.15, 4.6, x + w * 0.62, 6, x + w * 0.52, 8),
                                 (x + w * 0.62, top * 0.6, x + w * 0.6, top, x + w / 2, top),
                                 (x + w * 0.2, top + 4, x - w * 0.3, top + 4, x - w / 2, top)])
    }

    private static func foot(dx: Double) -> CGPath {
        Shape.closed((-27 + dx, 4), [(-28 + dx, 0.5, -24 + dx, 0, -20 + dx, 0), (-10 + dx, 0, -2 + dx, -0.2, 4 + dx, 0),
                              (10 + dx, 0.4, 10 + dx, 6.6, 3 + dx, 7.4), (-8 + dx, 9, -20 + dx, 11, -25 + dx, 9),
                              (-27 + dx, 8, -27 + dx, 6, -27 + dx, 4)])
    }

    // MARK: Coat

    /// Markings on the torso and haunch share rig coordinates, so they run across the seam.
    private func markings(_ c: CGContext, haunch: Bool) {
        let second = look.patternColor
        switch look.pattern {
        case .solid, .points: break
        case .bicolor:      // Dutch: a colored rear, everything ahead of the saddle in the second color
            if !haunch {
                Paint.linear(c, [second.cg(0), second.cg(1)], [0, 1], from: CGPoint(x: -3, y: 26), to: CGPoint(x: 1.5, y: 27))
            }
        case .patches:
            var rng = SeededRandom(look.patternSeed)
            for i in 0..<5 {
                let x = -34 + Double(i) * 13 + Double.random(in: -4...4, using: &rng)
                let y = Double.random(in: 17...46, using: &rng), r = Double.random(in: 5...10.5, using: &rng)
                for _ in 0..<3 {
                    let ox = Double.random(in: -0.6...0.6, using: &rng) * r, oy = Double.random(in: -0.5...0.5, using: &rng) * r
                    Paint.blob(c, second, center: CGPoint(x: x + ox, y: y + oy), rx: r, ry: r * 0.8, soft: 0.86)
                }
            }
        case .tabby:
            c.setLineCap(.round)
            for i in 0..<6 {
                let x = -33 + Double(i) * 9.5
                c.move(to: CGPoint(x: x, y: 54)); c.addQuadCurve(to: CGPoint(x: x - 5, y: 25), control: CGPoint(x: x + 4, y: 40))
                c.setStrokeColor(second.cg(0.6)); c.setLineWidth(3.4); c.strokePath()
            }
        }
    }

    private func headMarkings(_ c: CGContext) {
        let second = look.patternColor
        Paint.blob(c, look[.muzzle], center: CGPoint(x: 42, y: 38), rx: 13, ry: 10.5, soft: 0.5)
        switch look.pattern {
        case .solid, .tabby: break
        case .points:
            Paint.blob(c, second, center: CGPoint(x: 43, y: 42), rx: 19, ry: 14, soft: 0.42)
        case .bicolor:      // the blaze: forehead to nose, and the muzzle
            let blaze = Shape.closed((27, 68), [(33, 63, 37, 57, 38, 52), (38, 46, 32, 42, 26, 38), (22, 34, 24, 29, 28, 28),
                                              (60, 26, 60, 66, 27, 68)])
            c.addPath(blaze); c.setFillColor(second.cg); c.fillPath()
        case .patches:
            Paint.blob(c, second, center: CGPoint(x: 29, y: 54), rx: 11, ry: 11, soft: 0.86)
        }
    }

    // MARK: Parts

    func parts() -> [RigPart] {
        let L = look
        let back = L[.back], line = back.contour
        let rearPaw = L[.paws], frontPaw = L[.paws]
        let chest = L.pattern == .bicolor ? L.patternColor : back
        let extremities = L.pattern == .points ? L.patternColor : nil
        let earColor = extremities ?? L[.ears]
        func far(_ c: PetColor) -> PetColor { c.mixed(c.shade, 0.3) }
        func pawFade(_ c: CGContext, _ paw: PetColor, top: Double) {
            Paint.linear(c, [paw.cg(1), paw.cg(1), paw.cg(0)], [0, 0.45, 1], from: CGPoint(x: 0, y: 0), to: CGPoint(x: 0, y: top))
        }
        let nearEar = Self.ear(L, near: true), farEar = Self.ear(L, near: false)
        func paintEar(_ e: (outer: CGPath, inner: CGPath?), _ color: PetColor, _ c: CGContext) {
            Paint.fur(c, e.outer, base: color, depth: 0.8) { c in
                if let inner = e.inner {
                    c.addPath(inner); c.setFillColor(L[.innerEars].mixed(color, 0.12).cg(0.9)); c.fillPath()
                }
            }
        }
        let long = L.fur == .long, curly = L.fur == .curly
        func waved(_ p: CGPath, _ on: (CGPoint) -> Bool) -> CGPath { curly ? Shape.furry(p, every: 7, curls: true) { on($0) ? 1.5 : 0 } : p }
        // Long hair: a ruff under the cheeks, a skirt around the belly, a powder puff of a tail.
        let headPath = long ? Shape.furry(headPath, every: 5, lay: CGPoint(-0.7, -0.7)) { $0.y < 45 && $0.x < 32 ? 4.4 : 0 } : waved(headPath) { $0.y < 45 && $0.x < 34 }
        let torso = long ? Shape.furry(torsoPath, every: 5.5) { $0.x < -20 + rear && $0.y > 14 && $0.y < 44 ? 3 : $0.x > 21 ? 4 : $0.y < 14 && $0.x > -20 ? 2 : 0 } : waved(torsoPath) { $0.y > 9 }
        let haunchRound = CGPath(ellipseIn: CGRect(x: -33 + rear * 0.8, y: 2, width: 35 * girth.wide, height: 35 * girth.high), transform: nil)
        let haunchPath = long ? Shape.furry(haunchRound, every: 5.5, lay: CGPoint(-0.6, -0.5)) { $0.y > 7 && $0.y < 22 && $0.x < -22 + rear ? 3.4 : 0 } : haunchRound
        let tailRound = CGPath(ellipseIn: CGRect(x: -47 + rear, y: 13, width: 17, height: 17), transform: nil)
        let tailPath = long ? Shape.furry(tailRound, every: 5, lay: CGPoint(-0.4, -0.2)) { $0.x < -34 + rear && $0.y > 18 ? 3.6 : 0 } : waved(tailRound) { _ in true }
        let nearArm = Self.leg(x: 13, top: 20, width: 9.5, paw: 8), farArm = Self.leg(x: 20, top: 20, width: 9, paw: 8)
        let nearFoot = Self.foot(dx: 0), farFoot = Self.foot(dx: 7)

        let wide = (girth.wide - 1) * 14
        let neckwear = Wear.neck(L.outfit, nape: CGPoint(4 - wide * 0.3, 45), throat: CGPoint(34 + wide * 0.4, 31), sag: CGPoint(-4, -13 - wide * 0.5), size: 1, ends: 0.74)
        let hat = Wear.hat(L.outfit, at: CGPoint(26, 62.4), size: L.ears == .upright ? 0.9 : 1, tilt: L.ears == .upright ? -4 : 4)
        let nearEarPart = RigPart(id: .earNear, path: nearEar.outer, outline: earColor.contour) { paintEar(nearEar, earColor, $0) }

        return [
            RigPart(id: .earFar, path: farEar.outer, outline: earColor.contour) { paintEar(farEar, far(earColor), $0) },
            RigPart(id: .footFar, path: farFoot, outline: line) {
                Paint.fur($0, farFoot, base: far(extremities ?? rearPaw), depth: 0.8)
            },
            RigPart(id: .armFar, path: farArm, outline: chest.contour) {
                Paint.fur($0, farArm, base: far(chest), depth: 0.8) { pawFade($0, far(extremities ?? frontPaw), top: 16) }
            },
            RigPart(id: .tail, path: tailPath, outline: line) {
                Paint.fur($0, tailPath, base: extremities ?? L[.tail])
            },
            RigPart(id: .torso, path: torso, outline: line) {
                Paint.fur($0, torso, base: back) { c in
                    Paint.linear(c, [L[.belly].cg(1), L[.belly].cg(0.9), L[.belly].cg(0)], [0, 0.35, 1],
                                 from: CGPoint(x: 2, y: 2), to: CGPoint(x: 0, y: 24))
                    markings(c, haunch: false)
                    if curly { Paint.curls(c, torso.boundingBoxOfPath, on: back, soft: true) }
                }
            },
            RigPart(id: .haunch, path: haunchPath, outline: nil) {
                Paint.fur($0, haunchPath, base: back, depth: 0.7, edge: 0.62) { c in
                    markings(c, haunch: true)
                    if curly { Paint.curls(c, torso.boundingBoxOfPath, on: back, soft: true) }
                }
            },
            RigPart(id: .footNear, path: nearFoot, outline: line) {
                Paint.fur($0, nearFoot, base: extremities ?? rearPaw)
            },
            RigPart(id: .armNear, path: nearArm, outline: chest.contour) {
                Paint.fur($0, nearArm, base: chest) { pawFade($0, extremities ?? frontPaw, top: 16) }
            },
        ] + [neckwear].compactMap { $0 } + [
            RigPart(id: .head, path: headPath, outline: L[.face].contour) { c in
                Paint.fur(c, headPath, base: L[.face]) { headMarkings($0) }
                face(c)
            },
            RigPart(id: .eye, path: CGPath(ellipseIn: CGRect(x: 26.4, y: 44, width: 9.2, height: 11), transform: nil), outline: nil) {
                eye($0)
            },
            FacePaint.mouth(at: CGPoint(43, 43), width: 6, height: 8.4),
            FacePaint.eyelid(at: CGPoint(31, 48.6), width: 8.8, on: L.pattern == .patches ? L.patternColor : L[.face]),
        ] + [nearEarPart, hat].compactMap { $0 }
    }

    private func face(_ c: CGContext) {
        let muzzle = look.pattern == .bicolor || look.pattern == .points ? look.patternColor : look[.muzzle]
        let ink = muzzle.luma < 0.2 ? muzzle.mixed(.white, 0.35) : muzzle.mixed(PetColor(0x3A2320), 0.7)
        // Cheek blush.
        Paint.blob(c, PetColor(0xF08C8C), center: CGPoint(x: 26, y: 40), rx: 5, ry: 3.4, soft: 0.1, alpha: 0.34)
        // Nose and the little split below it.
        let nose = Shape.closed((42.6, 47.2), [(44.5, 48.4, 47.4, 47.6, 47.2, 46), (47, 44.4, 45.6, 43.4, 44.6, 43.4),
                                             (43.4, 43.6, 41.8, 46, 42.6, 47.2)])
        c.addPath(nose); c.setFillColor(look[.nose].cg); c.fillPath()
        c.setStrokeColor(ink.cg(0.75)); c.setLineWidth(1); c.setLineCap(.round)
        c.move(to: CGPoint(x: 44.4, y: 43.4))
        c.addQuadCurve(to: CGPoint(x: 38.4, y: 40.2), control: CGPoint(x: 43, y: 39.8)); c.strokePath()
        // Whiskers.
        c.setStrokeColor(ink.cg(0.35)); c.setLineWidth(0.6)
        for (y, e) in [(42.5, 44.5), (41, 40.6), (39.6, 36.8)] {
            c.move(to: CGPoint(x: 36.5, y: y)); c.addLine(to: CGPoint(x: 25, y: e)); c.strokePath()
        }
    }

    private func eye(_ c: CGContext) {
        let r = CGRect(x: 26.4, y: 44, width: 9.2, height: 11)
        let iris = look[.eyes]
        c.setFillColor(look[.face].luma < 0.3 ? look[.face].mixed(.white, 0.5).cg : look[.face].mixed(PetColor(0x2A1510), 0.45).cg)
        c.fillEllipse(in: r.insetBy(dx: -0.8, dy: -0.8))
        c.setFillColor(iris.mixed(.black, 0.62).cg); c.fillEllipse(in: r)
        Paint.blob(c, iris, center: CGPoint(x: 31.4, y: 46.6), rx: 4, ry: 3, soft: 0.2, alpha: 0.95)
        c.setFillColor(PetColor(0x120C0C).cg); c.fillEllipse(in: CGRect(x: 28.4, y: 46.6, width: 5.8, height: 7))
        c.setFillColor(PetColor.white.cg); c.fillEllipse(in: CGRect(x: 31.6, y: 50.4, width: 2.9, height: 3.2))
        c.setFillColor(PetColor.white.cg(0.7)); c.fillEllipse(in: CGRect(x: 28.8, y: 46.4, width: 1.5, height: 1.5))
    }
}
