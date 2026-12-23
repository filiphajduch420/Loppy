import Foundation
import PetCore

/// One movement of one species as a function of time. It always begins with the pose the animal was in, eases over
/// into its own, and adds breath, blinks and the life of the tail.
struct Movement {
    let rig: any Rig.Type
    let pose: PetPose
    let from: RigPose
    let duration: Double
    /// Set while the animal walks on the ground: where in the stride it begins and how many strides it takes.
    var walk: (phase: Double, strides: Double)?
    /// On its way without strength: everything lower and slower.
    var tired = false
    /// Only the head turns: from one place to this one.
    var glance: RigPose?
    /// Reduce Motion: the pose alone.
    var still = false

    /// Resting poses only move at the start (settling, a breath, a blink), then nothing is redrawn.
    static let restMotion = 1.6
    static func isRest(_ p: PetPose) -> Bool { [.idle, .sit, .lie, .lounge, .sleep, .weak, .held, .dead].contains(p) }

    init(_ species: Species, _ pose: PetPose, from: RigPose, duration: Double, walk: (phase: Double, strides: Double)? = nil,
         tired: Bool = false, still: Bool = false) {
        rig = species.rig; self.pose = pose; self.from = from; self.duration = max(0.01, duration); self.walk = walk; self.tired = tired; self.still = still
    }

    /// How long the joints move.
    var length: Double { glance == nil && walk == nil && Self.isRest(pose) ? min(duration, Self.restMotion) : duration }

    /// The place in the stride after `t` seconds, so that the next step can go on from there.
    func phase(at t: Double) -> Double? { walk.map { $0.phase + $0.strides * min(1, max(0, t / duration)) } }

    func joints(at t: Double) -> RigPose {
        if let glance { return .mix(from, glance, ease(t / duration)) }
        if still { return rig.pose(pose, at: Self.isRest(pose) ? 0 : 0.5) }
        var target: RigPose
        if let walk {
            target = tired ? RigPose().adding(rig.pose(.weak, at: 0), 0.85) : RigPose()
            rig.sway(&target, phase: phase(at: t) ?? 0)
            var p = RigPose.mix(from, target, ease(t / 0.3))
            for (path, paw) in zip(RigPose.paws, rig.gait.paws(from: from, phase: walk.phase, strides: walk.strides * min(1, t / duration))) { p[keyPath: path] = paw }
            return p
        }
        if Self.isRest(pose) {
            target = rig.pose(pose, at: 0)
            if pose != .dead {      // one breath
                let b = bump(t, 0.35, 1.6)
                target.scaleY += 0.02 * b; target.scaleX -= 0.006 * b; target.headY += 0.8 * b
            }
        } else {
            target = rig.pose(pose, at: t / duration)
            if tired { target = RigPose.mix(RigPose(), target, 0.55).adding(rig.pose(.weak, at: 0), 0.8) }
        }
        rig.life(&target, pose, t: t)
        let k = ease(t / (Self.isRest(pose) ? 0.34 : 0.22))
        var p = RigPose.mix(from, target, k)
        for path in RigPose.paws {      // a paw that has to go elsewhere is lifted, not dragged
            let a = from[keyPath: path], b = target[keyPath: path]
            if a.y < 4.5, b.y < 4.5 { p[keyPath: path].y += min(5, abs(a.x - b.x) * 0.35) * 4 * k * (1 - k) }
        }
        return p
    }
}
