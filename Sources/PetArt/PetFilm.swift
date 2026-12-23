import CoreGraphics
import PetCore

/// Single frames of the real movements, for pictures and films about the app. The app itself plays whole steps (`PetLayer`).
public struct PetFilm {
    /// Rig units from one print of a paw to its next one.
    public static func stride(_ look: PetAppearance) -> Double { look.species.rig.gait.stride * look.rig.pace }

    /// In the middle of a walk, `strides` further. The pictures repeat after two strides (the tail takes that long).
    public static func walk(_ look: PetAppearance, strides: Double, pixelHeight: Int) -> CGImage? {
        let rig = look.species.rig, whole = strides - 2 * (strides / 2).rounded(.down)
        let move = Movement(look.species, .walk, from: RigPose(), duration: 6, walk: (rig.gait.start, 6))
        return PetRenderer.image(look, rig: move.joints(at: 2 + whole), pixelHeight: pixelHeight)
    }

    // MARK: One animal's part

    private let look: PetAppearance
    private let scenes: [(start: Double, step: PetStep, move: Movement)]
    /// Seconds.
    public let length: Double

    /// Steps one after the other, each beginning with the pose in which the one before ended. `height` is the size in points.
    public init(_ look: PetAppearance, height: Double, steps: [PetStep]) {
        self.look = look
        let rig = look.species.rig, unit = height / rig.height
        var pose = RigPose(), phase: Double?, t = 0.0, all: [(start: Double, step: PetStep, move: Movement)] = []
        for s in steps {
            let strides = abs(s.to.x - s.from.x) / unit / Self.stride(look), onFoot = s.pose == .walk && s.apex == 0 && strides > 0
            let move = Movement(look.species, s.pose, from: pose, duration: s.duration, walk: onFoot ? (phase ?? rig.gait.start, strides) : nil)
            all.append((t, s, move))
            pose = move.joints(at: move.length); phase = move.phase(at: move.length); t += s.duration
        }
        scenes = all; length = t
    }

    /// The animal at a moment and where its feet are.
    public func frame(at t: Double, pixelHeight: Int) -> (image: CGImage, feet: CGPoint, facingRight: Bool)? {
        guard t < length, let s = scenes.last(where: { $0.start <= t }) else { return nil }
        let u = (t - s.start) / s.step.duration
        return PetRenderer.image(look, rig: s.move.joints(at: min(t - s.start, s.move.length)), pixelHeight: pixelHeight)
            .map { ($0, s.step.position(at: u), s.step.facingRight) }
    }
}
