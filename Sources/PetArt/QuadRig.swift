import CoreGraphics
import PetCore

/// Cat or dog: a dressed skeleton with a head on it. The head is drawn in its own coordinates and put in place, and in
/// the end every animal is scaled so that it stands exactly as high as its species should.
protocol QuadRig: Rig {
    var look: PetAppearance { get }
    var coat: QuadCoat { get }
    var place: HeadPlace { get }
    var size: Double { get }
    /// Joints and outline of the head, in head coordinates.
    var joints: HeadJoints { get }
    var bareHead: CGRect { get }
    func head() -> (behind: [RigPart], front: [RigPart])
}

struct HeadJoints {
    var earNear: CGPoint, earFar: CGPoint, eye: CGPoint, mouth: CGPoint; var hanging = -0.35
    /// The crown, where a hat sits, and how large one fits.
    var crown: CGPoint, hatSize = 1.0
    /// The upper lip of a yawning animal.
    var yawn: CGPoint
}

extension QuadRig {
    /// Fits the skeleton to its head: how it eats and lies, and the scale that gives it its height.
    static func fit(_ q: inout Quad, _ place: HeadPlace, bite: CGPoint, chin: Double, top: Double, nibble: RigPose) -> Double {
        let k = height / place(CGPoint(0, top)).y
        q.mouth = place(bite) - q.head
        q.chin = q.head.y - place(CGPoint(0, chin)).y
        q.bowl = CGPoint(40 * height / 72 + 3, 7) * (1 / k)
        q.fitBowl(nibble)
        return k
    }

    func transforms(_ p: RigPose) -> [PartID: CGAffineTransform] {
        var t = coat.q.transforms(p, rest: coat.rest)
        let head = t[.head] ?? .identity, lift = look.ears == .upright ? 1 : joints.hanging, j = joints
        t[.earNear] = turn(p.earNear * lift, about: place(j.earNear)).concatenating(head)
        t[.earFar] = turn(p.earFar * lift, about: place(j.earFar)).concatenating(head)
        t[.hat] = head
        t[.mouth] = turn(0, about: place(j.yawn), sy: max(0.001, p.mouth)).concatenating(head)
        t[.eye] = turn(0, about: place(j.eye), sy: p.eye < 0.2 ? 0.001 : p.eye).concatenating(head)
        t[.eyelid] = turn(0, about: place(j.eye), sy: p.eye < 0.2 ? 1 : 0.001).concatenating(head)
        t[.tongue] = turn(0, about: place(j.mouth), sy: max(0.001, p.tongue)).concatenating(head)
        return t.mapValues { CGAffineTransform(a: $0.a, b: $0.b, c: $0.c, d: $0.d, tx: $0.tx * size, ty: $0.ty * size) }
    }

    func parts() -> [RigPart] {
        let whole = CGAffineTransform(scaleX: size, y: size), onNeck = place.map.concatenating(whole), h = head()
        var front = h.front
        // Upright ears stand on both sides of a cap, hanging ones come out from under it.
        let between = look.ears == .upright && Wear.sitsBetweenEars(look.outfit)
        if let hat = Wear.hat(look.outfit, at: joints.crown + CGPoint(between || look.ears == .floppy ? 0 : -1.5, 0), size: joints.hatSize, tilt: 3) {
            front.insert(hat, at: between ? front.firstIndex { $0.id == .earNear } ?? front.count : front.count)
        }
        return h.behind.map { $0.mapped(onNeck) } + coat.body().map { $0.mapped(whole) } + front.map { $0.mapped(onNeck) }
    }

    var body: CGRect {
        let b = coat.q.trunk.boundingBoxOfPath.union(bareHead.applying(place.map))
        return CGRect(x: b.minX * size, y: 0, width: b.width * size, height: b.maxY * size)
    }

    var bite: CGPoint { let p = place(joints.yawn); return CGPoint(p.x * size, p.y * size) }
    var pace: Double { coat.q.legs * size }
}
