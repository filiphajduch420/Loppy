import Foundation

/// The rhythm of a walk. A paw stands still in the world while the body moves over it, so its place under the
/// body follows from the distance alone – whatever the speed of the step.
struct Gait {
    /// Rig units from one print of a paw to its next one.
    var stride: Double
    /// Share of the stride for which a paw is on the ground.
    var duty: Double
    /// How high a paw is lifted.
    var lift: Double
    /// When each paw takes off, in the order of `RigPose.paws`, as a share of the stride.
    var takeoff: [Double]
    /// Where in the cycle an animal that stood still begins.
    var start: Double

    /// The paws after `strides` strides of a step that began with `from` at `phase`. A paw stays where it was until its
    /// first turn, so nothing slides at the start either.
    func paws(from: RigPose, phase: Double, strides c: Double) -> [Paw] {
        let swing = 1 - duty, reach = duty / 2 * stride, now = phase + c
        return zip(RigPose.paws, takeoff).map { path, take in
            let was = from[keyPath: path]
            // Its first turn in this step: under way already, or the next one – sooner if the leg would get too long.
            let since = phase - take, began = since.rounded(.down)
            let flying = since - began < swing * (was.y > 0.01 ? 1 : 0.4)
            let down = take + began + swing + (flying ? 0 : 1)
            let up = flying ? phase : min(down - swing, max(phase, phase + was.x / stride + 0.38))
            if now < up { return Paw(was.x - c * stride, was.y * max(0, 1 - c * 8), was.rot * max(0, 1 - c * 8)) }
            if now < down {
                let s = (now - up) / max(0.0001, down - up)
                return flight(s, from: was.x - (up - phase) * stride, y: flying ? was.y : 0, rot: flying ? was.rot : 0,
                              high: flying ? (down - up) / swing : 1)
            }
            // From now on the regular beat.
            let beat = now - take, f = beat - beat.rounded(.down)
            return f < swing ? flight(f / swing, from: -reach, y: 0, rot: 0, high: 1) : Paw(reach - (f - swing) * stride)
        }
    }

    private func flight(_ s: Double, from x: Double, y: Double, rot: Double, high: Double) -> Paw {
        let up = sin(s * .pi)
        return Paw(x + (duty / 2 * stride - x) * ease(s), y * (1 - s) + lift * up * high,
                   rot * (1 - s) + (s < 0.55 ? -34 * sin(s / 0.55 * .pi) : 14 * sin((s - 0.55) / 0.45 * .pi)) * high)
    }
}
