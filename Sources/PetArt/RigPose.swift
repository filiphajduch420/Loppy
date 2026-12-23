import CoreGraphics
import PetCore

/// Where a paw is, relative to its place while standing. `rot` tips it about the toes, in degrees.
public struct Paw: Equatable, Sendable {
    public var x = 0.0, y = 0.0, rot = 0.0
    public init(_ x: Double = 0, _ y: Double = 0, _ rot: Double = 0) { self.x = x; self.y = y; self.rot = rot }
}

/// Every joint of the animal at one moment; all zero is the standing animal of every species. Angles in degrees,
/// counter-clockwise (the animal faces right), lengths in rig units (an animal is about 90 units tall).
public struct RigPose: Equatable, Sendable {
    // All species.
    public var rootY = 0.0, rootRot = 0.0, scaleX = 1.0, scaleY = 1.0
    public var headX = 0.0, headY = 0.0, headRot = 0.0
    public var earNear = 0.0, earFar = 0.0
    public var tail = 0.0
    public var eye = 1.0                 // 1 open, 0 closed
    // The rabbit.
    public var torsoRot = 0.0, torsoY = 0.0
    public var armNear = 0.0, armFar = 0.0
    public var haunch = 0.0, footNear = 0.0, footFar = 0.0, footX = 0.0
    // Cat and dog: the trunk hangs between shoulders and hips, the legs reach for the paws.
    public var torsoX = 0.0, chest = 0.0, rump = 0.0
    public var foreNear = Paw(), foreFar = Paw(), hindNear = Paw(), hindFar = Paw()
    /// Bend added at every joint of the tail, and more of it towards the tip.
    public var tailCurl = 0.0, tailTip = 0.0
    public var tongue = 0.0
    /// Wide open in a yawn.
    public var mouth = 0.0
    /// 1: the mouth is in the bowl, or the chin on the ground, whatever the shape of the animal.
    public var graze = 0.0, chin = 0.0
    public init() {}

    nonisolated(unsafe) static let paws: [WritableKeyPath<RigPose, Paw>] = [\.foreNear, \.foreFar, \.hindNear, \.hindFar]

    private nonisolated(unsafe) static let fields: [WritableKeyPath<RigPose, Double>] = [
        \.rootY, \.rootRot, \.scaleX, \.scaleY, \.torsoRot, \.torsoY, \.headX, \.headY, \.headRot,
        \.earNear, \.earFar, \.armNear, \.armFar, \.haunch, \.footNear, \.footFar, \.footX, \.tail, \.eye,
        \.torsoX, \.chest, \.rump, \.tailCurl, \.tailTip, \.tongue, \.mouth, \.graze, \.chin,
        \.foreNear.x, \.foreNear.y, \.foreNear.rot, \.foreFar.x, \.foreFar.y, \.foreFar.rot,
        \.hindNear.x, \.hindNear.y, \.hindNear.rot, \.hindFar.x, \.hindFar.y, \.hindFar.rot,
    ]

    static func mix(_ a: RigPose, _ b: RigPose, _ t: Double) -> RigPose {
        if t <= 0 { return a }
        if t >= 1 { return b }
        var r = a
        for f in fields { r[keyPath: f] += (b[keyPath: f] - a[keyPath: f]) * t }
        return r
    }

    /// `other`'s deviation from standing, on top.
    func adding(_ other: RigPose, _ k: Double) -> RigPose {
        var r = self
        let stand = RigPose()
        for f in Self.fields { r[keyPath: f] += (other[keyPath: f] - stand[keyPath: f]) * k }
        return r
    }

    static func make(_ base: RigPose = RigPose(), _ change: (inout RigPose) -> Void) -> RigPose {
        var p = base; change(&p); return p
    }
}

/// A movement: key poses over 0...1, eased in between.
struct Clip {
    var keys: [(u: Double, pose: RigPose)]
    init(keys: [(u: Double, pose: RigPose)]) { self.keys = keys }
    init(_ still: RigPose) { keys = [(0, still)] }

    /// Head down, a few bites or laps, head up. Down at 0.5.
    static func meal(_ down: RigPose, lift: Double) -> Clip {
        var up = down
        up.headY += lift; up.headRot += lift * 1.5
        let bites = (0...10).map { i in (u: 0.15 + Double(i) * 0.07, pose: i % 2 == 0 ? up : down) }
        return Clip(keys: [(0, RigPose())] + bites + [(1, RigPose())])
    }

    func pose(at u: Double) -> RigPose {
        guard let first = keys.first, let last = keys.last else { return RigPose() }
        if u <= first.u { return first.pose }
        if u >= last.u { return last.pose }
        let i = keys.firstIndex { $0.u > u } ?? keys.count - 1
        let a = keys[i - 1], b = keys[i]
        let t = (u - a.u) / max(0.0001, b.u - a.u)
        return .mix(a.pose, b.pose, t * t * (3 - 2 * t))
    }
}

func ease(_ t: Double) -> Double { let k = min(1, max(0, t)); return k * k * (3 - 2 * k) }
/// A single smooth bump between `a` and `b`, 0 elsewhere.
func bump(_ t: Double, _ a: Double, _ b: Double) -> Double { t <= a || t >= b ? 0 : sin((t - a) / (b - a) * .pi) }
