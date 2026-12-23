import CoreGraphics
import Foundation
import PetCore

/// The skeleton shared by cat and dog: a trunk hung between shoulders and hips, legs of three pieces that reach for
/// their paws, a neck that follows the head and a tail of many joints. The species give the measures and the shapes.
struct Quad {
    var shoulder: CGPoint, hip: CGPoint
    /// Shoulder–elbow, elbow–wrist, hip–knee, knee–hock.
    var upper: Double, fore: Double, thigh: Double, shin: Double
    /// Where the paws stand, in the order of `RigPose.paws`.
    var stand: [Double]
    /// From the paw to the wrist and to the hock.
    var wrist: CGPoint, hock: CGPoint
    /// How much further ahead the far legs are fixed.
    var farShift = 4.0
    var neck: CGPoint, head: CGPoint
    var neckRadius: (Double, Double)
    var tailRoot: CGPoint, tailLength: Double
    /// Direction of the first piece of the tail, then the bend at each further joint.
    var tailAngles: [Double]
    var tailRadius: (root: Double, middle: Double, tip: Double)
    /// Thickness at shoulder, elbow, wrist; hip, knee, hock.
    var arm: (Double, Double, Double), leg: (Double, Double, Double)
    var paw: (back: Double, front: Double, height: Double)
    /// The trunk at normal build.
    var trunk: CGPath
    /// Height of the hips when the standard animal lies.
    var lying: Double

    // Set by `shaped`, which fits the poses made for the standard animal to other bodies.
    var legs = 1.0
    /// How far the body can go down, compared with the standard animal.
    var fold = 1.0
    var nod = 1.0
    var tailFreedom = 1.0
    /// The lower line of the trunk; it never sinks into the ground. `hair` is what hangs below it, `mane` below the neck.
    var keel: [CGPoint] = [], hair = 0.0, mane = 0.0
    /// Eating: where the mouth is, seen from the head's joint, and where it has to go.
    var mouth = CGPoint.zero, bowl = CGPoint.zero
    /// From the head's joint down to the chin.
    var chin = 0.0

    struct Leg { var top: CGPoint, bend: CGPoint, end: CGPoint, paw: CGPoint, rot: Double }
    struct Joints { var torso: CGAffineTransform; var legs: [Leg]; var neck: CGPoint, head: CGPoint; var tail: [CGPoint] }

    private static func reach(_ a: CGPoint, _ target: CGPoint, _ l1: Double, _ l2: Double, side: Double) -> (bend: CGPoint, end: CGPoint) {
        let d = target - a, far = min((l1 + l2) * 0.998, max(abs(l1 - l2) + 1, d.length))
        let dir = d.length < 0.001 ? -90 : d.angle
        let open = acos(max(-1, min(1, (l1 * l1 + far * far - l2 * l2) / (2 * l1 * far)))) * 180 / .pi
        return (a + CGPoint(l1, 0).turned(dir + side * open), a + CGPoint(far, 0).turned(dir))
    }

    func joints(_ p: RigPose) -> Joints {
        var p = p
        func drop(_ v: Double) -> Double { v * (v < 0 ? fold : self.legs) }
        p.chest = drop(p.chest); p.rump = drop(p.rump); p.torsoX *= self.legs
        p.headX *= nod; p.headY *= nod
        for path in RigPose.paws { p[keyPath: path].x *= self.legs; p[keyPath: path].y *= self.legs }
        if p.graze > 0 {        // a long body steps back from the bowl, one with short reach comes closer
            let s = stepBack * p.graze, up = min(5, abs(stepBack) * 0.4) * 4 * p.graze * (1 - p.graze)
            p.torsoX += s
            for path in RigPose.paws { p[keyPath: path].x += s; p[keyPath: path].y += up }
        }
        let span = shoulder - hip, mid = (shoulder + hip) * 0.5
        let lean = asin(max(-0.95, min(0.95, (p.chest - p.rump) / span.length))) * 180 / .pi
        func trunk(_ up: Double, _ flat: Double) -> CGAffineTransform {
            turn(lean, about: mid, dx: p.torsoX, dy: (p.chest + p.rump) / 2 + up, sx: p.scaleX * (2 - flat), sy: p.scaleY * flat)
        }
        func sunk(_ t: CGAffineTransform) -> Double {
            max(0, 1 + hair - keel.reduce(hip.applying(t).y - leg.0 * 0.96) { min($0, $1.applying(t).y) })
        }
        // What would sink into the ground spreads a little; the rest lifts the animal.
        var torso = trunk(0, 1)
        let deep = sunk(torso)
        if deep > 0 {
            let flat = 1 - min(0.1, deep * 0.012)
            torso = trunk(sunk(trunk(0, flat)), flat)
        }
        let legs = RigPose.paws.indices.map { i -> Leg in
            let paw = p[keyPath: RigPose.paws[i]], front = i < 2, far = i % 2 == 1
            let top = ((front ? shoulder : hip) + CGPoint(far ? farShift : 0, 0)).applying(torso)
            let ground = CGPoint(stand[i] + paw.x, paw.y), ball = CGPoint(4, 1)
            let ankle = ground + ball + ((front ? wrist : hock) - ball).turned(paw.rot)
            let r = front ? Self.reach(top, ankle, upper, fore, side: -1) : Self.reach(top, ankle, thigh, shin, side: 1)
            return Leg(top: top, bend: r.bend, end: r.end, paw: ground + (r.end - ankle), rot: paw.rot)
        }
        var head = self.head.applying(torso) + CGPoint(p.headX, p.headY)
        if p.chin > 0 { head.y += (max(chin + mane * 0.6 + paw.height * 0.55, neckRadius.1 + mane + 0.5) - head.y) * p.chin }
        if p.graze > 0 { head = head + (bowl + CGPoint(0, p.headY) - mouth.turned(p.headRot) - head) * p.graze }
        var tail = [tailRoot.applying(torso)], a = tailAngles[0] + p.tail * tailFreedom + lean * 0.4
        for i in tailAngles.indices {
            if i > 0 { a += tailAngles[i] + p.tailCurl + p.tailTip * Double(i) / Double(tailAngles.count - 1) }
            var next = tail[i] + CGPoint(tailLength, 0).turned(a)
            let ground = tailThickness(Double(i + 1) / Double(tailAngles.count)) + hair
            if next.y < ground {        // it lies on the ground instead of going through it
                let dy = max(-tailLength * 0.98, min(tailLength * 0.98, ground - tail[i].y))
                next = tail[i] + CGPoint((next.x < tail[i].x || a > 180 ? -1 : 1) * (tailLength * tailLength - dy * dy).squareRoot(), dy)
            }
            tail.append(next)
        }
        return Joints(torso: torso, legs: legs, neck: neck.applying(torso), head: head, tail: tail)
    }

    /// How far the whole animal has to go so that its neck reaches the bowl without being stretched or folded up.
    var stepBack = 0.0
    mutating func fitBowl(_ down: RigPose) {
        stepBack = 0
        let j = joints(down), d = j.head - j.neck, rest = (head - neck).length
        func across(_ l: Double) -> Double { max(4, max(0, l * l - d.y * d.y).squareRoot()) }
        if d.x < across(rest * 0.7) { stepBack = d.x - across(rest * 0.7) } else if d.x > across(rest * 1.12) { stepBack = d.x - across(rest * 1.12) }
    }

    /// Moves a piece from the bone it was drawn on to where that bone is now.
    private static func carry(_ a: CGPoint, _ b: CGPoint, to c: CGPoint, _ d: CGPoint, stretch: Bool = false) -> CGAffineTransform {
        let from = b - a, to = d - c, k = stretch ? to.length / max(0.001, from.length) : 1
        return CGAffineTransform(translationX: -a.x, y: -a.y)
            .concatenating(CGAffineTransform(rotationAngle: -from.angle * .pi / 180))
            .concatenating(CGAffineTransform(scaleX: k, y: 1))
            .concatenating(CGAffineTransform(rotationAngle: to.angle * .pi / 180))
            .concatenating(CGAffineTransform(translationX: c.x, y: c.y))
    }

    /// Where on the neck something is worn, seen from the shoulder.
    static let collarAt = 0.4

    static let legParts: [(PartID, PartID, PartID)] = [(.armNear, .armNearLower, .armNearPaw), (.armFar, .armFarLower, .armFarPaw),
                                                       (.haunch, .shinNear, .footNear), (.haunchFar, .shinFar, .footFar)]

    /// `rest` are the joints of the standing animal, on which everything is drawn.
    func transforms(_ p: RigPose, rest: Joints) -> [PartID: CGAffineTransform] {
        let j = joints(p)
        let root = turn(p.rootRot, about: CGPoint((shoulder.x + hip.x) / 2, shoulder.y), dy: p.rootY)
        var t: [PartID: CGAffineTransform] = [.torso: j.torso.concatenating(root)]
        for (i, id) in Self.legParts.enumerated() {
            let r = rest.legs[i], l = j.legs[i]
            t[id.0] = Self.carry(r.top, r.bend, to: l.top, l.bend).concatenating(root)
            t[id.1] = Self.carry(r.bend, r.end, to: l.bend, l.end).concatenating(root)
            t[id.2] = turn(l.rot, about: r.paw + CGPoint(4, 1), dx: l.paw.x - r.paw.x, dy: l.paw.y - r.paw.y).concatenating(root)
        }
        t[.neck] = Self.carry(rest.neck, rest.head, to: j.neck, j.head, stretch: true).concatenating(root)
        t[.neckBack] = t[.neck]
        // Turns with the neck and slides along it, but is not stretched with it.
        func ring(_ j: Joints) -> CGPoint { j.neck + (j.head - j.neck) * Self.collarAt }
        t[.neckwear] = Self.carry(ring(rest), rest.head, to: ring(j), j.head).concatenating(root)
        t[.head] = turn(p.headRot, about: rest.head, dx: j.head.x - rest.head.x, dy: j.head.y - rest.head.y).concatenating(root)
        for i in tailAngles.indices {
            t[PartID.tails[i]] = Self.carry(rest.tail[i], rest.tail[i + 1], to: j.tail[i], j.tail[i + 1]).concatenating(root)
        }
        return t
    }

    // MARK: Shapes

    /// Drawn around the point under the wrist or hock.
    func pawPath(_ g: CGPoint, ankle: CGPoint, radius: Double) -> CGPath {
        let b = paw.back, f = paw.front, h = paw.height
        let p = CGMutablePath()
        p.addPath(Shape.closed((g.x - b, g.y + h * 0.42), [
            (g.x - b, g.y + 0.4, g.x - b * 0.6, g.y, g.x, g.y), (g.x + f * 0.6, g.y, g.x + f, g.y, g.x + f, g.y + h * 0.42),
            (g.x + f, g.y + h * 0.85, g.x + f * 0.6, g.y + h, g.x + f * 0.2, g.y + h),
            (g.x - b * 0.5, g.y + h * 1.05, g.x - b, g.y + h * 0.9, g.x - b, g.y + h * 0.42)]))
        return p.union(Shape.limb(ankle, radius, CGPoint(g.x + min(0, ankle.x - g.x) * 0.25, g.y + h * 0.5), radius * 0.96))
    }

    /// The tail's thickness along its length (0...1).
    func tailThickness(_ u: Double) -> Double {
        u < 0.5 ? tailRadius.root + (tailRadius.middle - tailRadius.root) * u * 2
            : tailRadius.middle + (tailRadius.tip - tailRadius.middle) * (u - 0.5) * 2
    }
}
