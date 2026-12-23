import CoreGraphics
import Foundation
import PetCore

/// Every piece an animal can have. The drawing order comes from `Rig.parts()`.
public enum PartID: Int, CaseIterable, Sendable {
    case earFar, footFar, armFar, tail, torso, haunch, footNear, armNear, head, eye, eyelid, earNear        // all, the rabbit
    case neckBack, neck, tongue                                                                                       // cat and dog
    case armNearLower, armNearPaw, armFarLower, armFarPaw
    case haunchFar, shinNear, shinFar
    case tail1, tail2, tail3, tail4, tail5, tail6, tail7, tail8, tail9
    case mouth
    case neckwear, hat                                                                                               // see `Wear`

    static let tails: [PartID] = [.tail, .tail1, .tail2, .tail3, .tail4, .tail5, .tail6, .tail7, .tail8, .tail9]
}

/// One movable piece: its silhouette and how to paint it, in rig units with the feet at y = 0.
struct RigPart {
    let id: PartID
    let path: CGPath
    let outline: PetColor?
    /// Room around the path for things painted outside of it (whiskers).
    var margin: CGFloat = 3
    let paint: (CGContext) -> Void
}

/// A species: its shapes, joints and movements. Painting, layers and the pose sheet only know this.
/// Drawing and animation share the same transforms, so the sheet shows exactly what Core Animation plays.
protocol Rig {
    /// Room for every pose of the standard body, in rig units, and of the longest and widest ones.
    static var canvas: CGRect { get }
    static var wideCanvas: CGRect { get }
    /// The standing animal's height with upright ears; the size setting refers to it.
    static var height: CGFloat { get }
    /// How it goes when a step has no arc.
    static var gait: Gait { get }
    static func clip(_ pose: PetPose) -> Clip
    /// What moves on its own while a pose is held: breath, ears, tail. `t` in seconds.
    static func life(_ p: inout RigPose, _ pose: PetPose, t: Double)
    /// How the body goes along with the legs; `phase` counts whole strides.
    static func sway(_ p: inout RigPose, phase: Double)

    init(_ look: PetAppearance)
    /// Back to front.
    func parts() -> [RigPart]
    func transforms(_ p: RigPose) -> [PartID: CGAffineTransform]
    /// What can be clicked: the standing animal without its tail.
    var body: CGRect { get }
    /// Where the standing animal holds something in its mouth.
    var bite: CGPoint { get }
    /// Length of its strides compared with `gait`: short legs take short, quick steps.
    var pace: Double { get }
}

extension Rig {
    static func pose(_ pose: PetPose, at u: Double) -> RigPose { clip(pose).pose(at: u) }
    static var wideCanvas: CGRect { canvas }
}

extension Species {
    var rig: any Rig.Type {
        switch self { case .rabbit: RabbitRig.self; case .cat: CatRig.self; case .dog: DogRig.self }
    }
}

extension PetAppearance {
    var rig: any Rig { species.rig.init(self) }
}

// MARK: Geometry

func turn(_ deg: Double, about p: CGPoint, dx: Double = 0, dy: Double = 0, sx: Double = 1, sy: Double = 1) -> CGAffineTransform {
    CGAffineTransform(translationX: -p.x, y: -p.y)
        .concatenating(CGAffineTransform(scaleX: sx, y: sy))
        .concatenating(CGAffineTransform(rotationAngle: deg * .pi / 180))
        .concatenating(CGAffineTransform(translationX: p.x + dx, y: p.y + dy))
}

extension CGPoint {
    init(_ x: Double, _ y: Double) { self.init(x: x, y: y) }
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: CGPoint, k: Double) -> CGPoint { CGPoint(x: a.x * k, y: a.y * k) }
    var length: Double { (x * x + y * y).squareRoot() }
    /// Direction in degrees.
    var angle: Double { atan2(y, x) * 180 / .pi }
    func turned(_ deg: Double) -> CGPoint { applying(CGAffineTransform(rotationAngle: deg * .pi / 180)) }
}

enum Shape {
    typealias Curve = (Double, Double, Double, Double, Double, Double)

    static func closed(_ start: (Double, Double), _ curves: [Curve]) -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: start.0, y: start.1))
        for c in curves {
            p.addCurve(to: CGPoint(x: c.4, y: c.5), control1: CGPoint(x: c.0, y: c.1), control2: CGPoint(x: c.2, y: c.3))
        }
        p.closeSubpath()
        return p
    }

    static func ellipse(_ c: CGPoint, _ rx: Double, _ ry: Double) -> CGPath {
        CGPath(ellipseIn: CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2), transform: nil)
    }

    /// A limb: round at both ends, `ra` thick at `a` and `rb` at `b`.
    static func limb(_ a: CGPoint, _ ra: Double, _ b: CGPoint, _ rb: Double) -> CGPath {
        let p = CGMutablePath(), d = b - a, dir = atan2(d.y, d.x)
        let lean = acos(max(-1, min(1, (ra - rb) / max(0.001, d.length))))       // where the common tangents touch
        p.addArc(center: a, radius: ra, startAngle: dir + lean, endAngle: dir - lean, clockwise: false)
        p.addArc(center: b, radius: rb, startAngle: dir - lean, endAngle: dir + lean, clockwise: false)
        p.closeSubpath()
        return p
    }

    static func moved(_ p: CGPath, _ t: CGAffineTransform) -> CGPath { var t = t; return p.copy(using: &t) ?? p }

    /// Long fur: the outline broken into pointed locks. `lock` says how long they are at a point of the outline
    /// (0 leaves it smooth), `lay` is the direction in which the hair lies.
    /// `curls`: round tufts instead.
    static func furry(_ path: CGPath, every step: Double = 5, lay: CGPoint = CGPoint(-0.35, -0.6), curls: Bool = false, lock: (CGPoint) -> Double) -> CGPath {
        var pts: [CGPoint] = []
        path.flattened(threshold: 0.2).applyWithBlock { e in
            if e.pointee.type == .moveToPoint || e.pointee.type == .addLineToPoint { pts.append(e.pointee.points[0]) }
        }
        guard pts.count > 2 else { return path }
        if (pts[0] - pts[pts.count - 1]).length < 0.01 { pts.removeLast() }
        pts.append(pts[0])
        // Evenly spaced points along the outline.
        var total = 0.0, area = 0.0
        for (a, b) in zip(pts, pts.dropFirst()) { total += (b - a).length; area += a.x * b.y - b.x * a.y }
        let n = min(200, max(6, Int((total / step).rounded())))
        var even: [CGPoint] = [], walked = 0.0
        for (a, b) in zip(pts, pts.dropFirst()) {
            let l = (b - a).length
            while even.count < n, Double(even.count) * total / Double(n) <= walked + l {
                even.append(a + (b - a) * ((Double(even.count) * total / Double(n) - walked) / max(l, 0.0001)))
            }
            walked += l
        }
        guard even.count > 5 else { return path }
        let out = CGMutablePath(), m = even.count, side = area > 0 ? 1.0 : -1.0
        out.move(to: even[0])
        for i in 0..<m {
            let a = even[i], b = even[(i + 1) % m], prev = even[(i + m - 1) % m], next = even[(i + 2) % m]
            let mid = (a + b) * 0.5, d = b - a
            let long = lock(mid) * (i % 3 == 1 ? 1.25 : i % 3 == 2 ? 0.85 : 1)     // uneven, but always the same
            if long < 0.3 {
                out.addCurve(to: b, control1: a + (b - prev) * (1.0 / 6), control2: b - (next - a) * (1.0 / 6))
                continue
            }
            let normal = CGPoint(d.y, -d.x) * (side / max(0.001, d.length))
            if curls {
                out.addCurve(to: b, control1: a + normal * (long * 1.35) - d * 0.12, control2: b + normal * (long * 1.35) + d * 0.12)
                continue
            }
            let along = lay - normal * (lay.x * normal.x + lay.y * normal.y)
            let tip = mid + normal * long + along * long
            out.addQuadCurve(to: tip, control: a + normal * (long * 0.75) + along * (long * 0.1))
            out.addQuadCurve(to: b, control: b + normal * (long * 0.3) + along * (long * 0.3))
        }
        out.closeSubpath()
        return out.normalized(using: .winding)
    }
}
