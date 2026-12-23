import CoreGraphics
import PetCore

/// How a body differs from the standard one of its species, below the head. Factors unless noted.
struct Proportions {
    var legs = 1.0, span = 1.0, bone = 1.0
    /// Thickness of the trunk; mostly downwards.
    var depth = 1.0
    /// Units by which the lower line hangs under the chest and in the middle, and is drawn up before the thigh.
    var chest = 0.0, belly = 0.0, tuck = 0.0
    /// From the shoulder to the point where the head is fixed, and the size of the head.
    var neck: CGPoint, neckWidth = 1.0, head = 1.0
}

/// The tail as `Quad` wants it.
struct TailForm { var angles: [Double], length: Double, radius: (root: Double, middle: Double, tip: Double), freedom = 1.0 }

extension Quad {
    /// The same skeleton with other proportions. Everything is still in the units of the standard animal.
    func shaped(_ f: Proportions, tail: TailForm? = nil) -> Quad {
        var q = self
        let mid = (shoulder.x + hip.x) / 2, half = (shoulder.x - hip.x) / 2 * f.span, wide = 1 + (f.depth - 1) * 0.75
        q.shoulder = CGPoint(mid + half, shoulder.y * f.legs); q.hip = CGPoint(mid - half, hip.y * f.legs)
        let old = self, new = q, high = trunk.boundingBoxOfPath.maxY - shoulder.y
        func place(_ p: CGPoint) -> CGPoint {
            let u = (p.x - old.hip.x) / (old.shoulder.x - old.hip.x), r = p.y - old.shoulder.y
            let x = u < 0 ? new.hip.x + (p.x - old.hip.x) * wide : u > 1 ? new.shoulder.x + (p.x - old.shoulder.x) * wide
                : new.hip.x + u * (new.shoulder.x - new.hip.x)
            let low = min(1, max(0, (high - r) / (2 * high)))        // 0 along the back, 1 along the belly
            func hump(_ at: Double, _ w: Double) -> Double { let d = min(1, abs(u - at) / w); return (1 - d * d) * (1 - d * d) }
            let y = new.shoulder.y + r * (r > 0 ? 1 + (f.depth - 1) * 0.5 : f.depth)
                - low * low * (f.belly * hump(0.45, 1.15) + f.chest * hump(0.95, 0.7) - f.tuck * hump(0.2, 0.6))
            return CGPoint(x, max(y, min(4, new.shoulder.y)))        // the fattest belly just clears the ground
        }
        q.trunk = Shape.warped(trunk, place)
        let limb = f.legs * (f.legs < 1 ? 1.06 : 1)      // short legs keep more in reserve, or they would not reach their prints
        q.upper *= limb; q.fore *= limb; q.thigh *= limb; q.shin *= limb
        q.wrist = CGPoint(wrist.x, wrist.y * min(1, f.legs)); q.hock = CGPoint(hock.x * min(1, f.legs), hock.y * f.legs)
        q.stand = stand.enumerated().map { i, x in
            i < 2 ? new.shoulder.x + (x - old.shoulder.x) * f.legs : new.hip.x + (x - old.hip.x) * f.legs
        }
        q.neck = new.shoulder + (neck - old.shoulder)
        q.head = new.shoulder + f.neck
        q.neckRadius = (neckRadius.0 * f.neckWidth, neckRadius.1 * min(f.neckWidth, 1.2) * f.head)
        q.tailRoot = place(tailRoot)
        q.arm = (arm.0 * f.bone, arm.1 * f.bone, arm.2 * f.bone); q.leg = (leg.0 * f.bone, leg.1 * f.bone, leg.2 * f.bone)
        q.paw = (paw.back * (1 + f.bone) / 2, paw.front * (1 + f.bone) / 2, paw.height * (1 + f.bone) / 2)
        q.legs = f.legs
        let down = lying * max(f.depth, f.legs)       // long legs need room to fold
        q.fold = max(0.12, (new.hip.y - down) / (old.hip.y - lying))
        q.nod = min(1, q.head.y / head.y)
        q.keel = Shape.lowerPoints(q.trunk)
        if let tail { q.tailAngles = tail.angles; q.tailLength = tail.length; q.tailRadius = tail.radius; q.tailFreedom = tail.freedom }
        return q
    }
}

extension RigPart {
    /// The same piece drawn in other coordinates.
    func mapped(_ m: CGAffineTransform) -> RigPart {
        RigPart(id: id, path: Shape.moved(path, m), outline: outline, margin: margin * hypot(m.a, m.b)) { c in c.concatenate(m); paint(c) }
    }
}

/// Head coordinates (those of the standard animal) to the place and size of this animal's head.
struct HeadPlace {
    let map: CGAffineTransform
    init(from old: CGPoint, to new: CGPoint, size: Double) {
        map = CGAffineTransform(translationX: -old.x, y: -old.y).concatenating(CGAffineTransform(scaleX: size, y: size))
            .concatenating(CGAffineTransform(translationX: new.x, y: new.y))
    }
    func callAsFunction(_ p: CGPoint) -> CGPoint { p.applying(map) }
}

extension Shape {
    /// Bends an outline by moving its points.
    static func warped(_ path: CGPath, _ f: (CGPoint) -> CGPoint) -> CGPath {
        let out = CGMutablePath()
        path.applyWithBlock { e in
            let p = e.pointee.points
            switch e.pointee.type {
            case .moveToPoint: out.move(to: f(p[0]))
            case .addLineToPoint: out.addLine(to: f(p[0]))
            case .addQuadCurveToPoint: out.addQuadCurve(to: f(p[1]), control: f(p[0]))
            case .addCurveToPoint: out.addCurve(to: f(p[2]), control1: f(p[0]), control2: f(p[1]))
            case .closeSubpath: out.closeSubpath()
            @unknown default: break
            }
        }
        return out
    }

    /// Points along the lower half of an outline.
    static func lowerPoints(_ path: CGPath) -> [CGPoint] {
        var pts: [CGPoint] = []
        let mid = path.boundingBoxOfPath.midY
        path.flattened(threshold: 0.8).applyWithBlock { e in
            if e.pointee.type == .moveToPoint || e.pointee.type == .addLineToPoint, e.pointee.points[0].y < mid { pts.append(e.pointee.points[0]) }
        }
        return pts
    }
}
