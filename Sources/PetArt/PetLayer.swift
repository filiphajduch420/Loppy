import PetCore
import QuartzCore

/// The animal as Core Animation layers. A step is handed over as keyframes; the window server plays them
/// and this process sleeps until the step ends.
@MainActor
public final class PetLayer {
    /// Add this to a layer tree. Its position is the place between the feet.
    public let root = CALayer()
    private let flip = CALayer()
    private let tag = CALayer()
    /// A picture of the pose before, for crossfades.
    private let ghost = CALayer()
    private var parts: [(id: PartID, layer: CALayer)] = []
    private var look: PetAppearance?
    private var rig: any Rig = Samples.agouti.rig
    private var species = Species.rabbit
    private var unit: CGFloat = 0.75, scale: CGFloat = 2
    /// The pose shown when nothing plays; the next movement starts from it.
    private var current = RigPose()
    /// The same without the head following something.
    private var ahead = RigPose()
    private var running: (move: Movement, start: CFTimeInterval)?
    /// A ball in its mouth.
    private let toy = CALayer()
    /// Where in its stride a walk has ended.
    private var phase: Double?
    private var right = true, shownRight = true
    public var maxFPS: Float = 60

    /// Boxes of the parts that carry the name.
    private var boxes: [PartID: CGRect] = [:]

    public init() {
        flip.allowsGroupOpacity = true; root.allowsGroupOpacity = true
        root.addSublayer(flip)
        ghost.opacity = 0; toy.isHidden = true
        root.addSublayer(ghost)
        tag.isHidden = true
        tag.anchorPoint = CGPoint(x: 0.5, y: 0)
        root.addSublayer(tag)
    }

    // MARK: Name

    /// The name above the animal; nil hides it. It never turns or tilts with the animal.
    public func setTag(_ image: CGImage?, size: CGSize) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        tag.isHidden = image == nil
        tag.contents = image
        tag.contentsScale = 2
        tag.bounds = CGRect(origin: .zero, size: size)
        CATransaction.commit()
    }

    /// Moves the name sideways so that it stays on screen next to an edge.
    public func shiftTag(_ dx: CGFloat) {
        guard !tag.isHidden, tag.position.x != dx else { return }
        moveTag(CGPoint(x: dx, y: tag.position.y))
    }

    /// Keeps the name just above the highest point of a movement.
    private func raiseTag(over samples: [[PartID: CGAffineTransform]]) {
        guard !tag.isHidden else { return }
        var top: CGFloat = 0
        for t in samples { for (id, box) in boxes { if let m = t[id] { top = max(top, box.applying(m).maxY) } } }
        let y = (top * unit + 5).rounded()
        guard abs(tag.position.y - y) > 1.5 else { return }
        moveTag(CGPoint(x: tag.position.x, y: y))
    }

    private func moveTag(_ p: CGPoint) {
        let hidden = root.animation(forKey: "fade")?.duration
        CATransaction.begin()
        if let hidden {     // jumps while the animal is invisible
            CATransaction.setDisableActions(true)
            let old = tag.animation(forKey: "jump").flatMap { ($0 as? CAKeyframeAnimation)?.values?.first as? NSValue }
            let a = CAKeyframeAnimation(keyPath: "position")
            a.values = [old ?? NSValue(point: tag.position), NSValue(point: p)]
            Self.halfway(a, hidden)
            tag.add(a, forKey: "jump")
        } else if tag.position.y == 0 {
            CATransaction.setDisableActions(true)       // shown for the first time
        } else {
            CATransaction.setAnimationDuration(0.25)
        }
        tag.position = p
        CATransaction.commit()
    }

    // MARK: Building

    public func show(_ look: PetAppearance, unit: CGFloat, scale: CGFloat) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        if look.species != species { current = RigPose(); running = nil; phase = nil }
        self.look = look; self.unit = unit; self.scale = scale
        rig = look.rig; species = look.species
        boxes = Dictionary(uniqueKeysWithValues: rig.parts().filter { [.head, .earNear, .earFar, .torso].contains($0.id) }
            .map { ($0.id, $0.path.boundingBoxOfPath) })
        flip.sublayers?.forEach { $0.removeFromSuperlayer() }
        parts = PetRenderer.layers(look, unit: unit, scale: scale).map { p in
            let l = CALayer()
            l.contents = p.image
            l.contentsScale = scale
            // Anchored at the origin of the rig (between the feet), so a joint transform applies directly.
            l.anchorPoint = CGPoint(x: -p.frame.minX / p.frame.width, y: -p.frame.minY / p.frame.height)
            l.bounds = CGRect(x: 0, y: 0, width: p.frame.width * unit, height: p.frame.height * unit)
            l.position = .zero
            l.allowsEdgeAntialiasing = true
            flip.addSublayer(l)
            return (p.id, l)
        }
        if let t = Prop.ball(unit: unit, scale: scale) {
            toy.contents = t.image; toy.contentsScale = scale
            toy.bounds = CGRect(origin: .zero, size: t.size)
            let b = rig.bite
            toy.anchorPoint = CGPoint(x: 0.5 - b.x * unit / t.size.width, y: 0.5 - b.y * unit / t.size.height)
            toy.position = .zero
            flip.addSublayer(toy)
        }
        apply(rig.transforms(current))
        // New layers in the middle of a movement (the owner tries colors): they play the rest of it.
        if let r = running, !r.move.still {
            let t = max(0, CACurrentMediaTime() - r.start), rest = r.move.length - t
            if rest > 0.05 { animate(samples(r.move, from: t), rest) }
        }
        CATransaction.commit()
    }

    public func face(right: Bool) {
        self.right = right
        CATransaction.begin(); CATransaction.setDisableActions(true)
        flip.transform = CATransform3DMakeScale(right ? 1 : -1, 1, 1)
        CATransaction.commit()
    }

    private func matrix(_ m: CGAffineTransform) -> CATransform3D {
        CATransform3DMakeAffineTransform(CGAffineTransform(a: m.a, b: m.b, c: m.c, d: m.d, tx: m.tx * unit, ty: m.ty * unit))
    }

    private func apply(_ t: [PartID: CGAffineTransform]) {
        for (id, l) in parts { if let m = t[id] { l.transform = matrix(m) } }
        if let m = t[.head] { toy.transform = matrix(m) }
    }

    // MARK: Playing

    private var now: RigPose {
        guard let r = running else { return current }
        let t = CACurrentMediaTime() - r.start
        return t >= r.move.length ? current : r.move.joints(at: max(0, t))
    }

    /// Plays the movement of a step (not its way across the screen, see `travel`).
    public func play(_ s: PetStep) {
        if s.fades { return fade(s) }
        let way = abs(s.to.x - s.from.x) / unit, gait = species.rig.gait, strides = way / (gait.stride * rig.pace)
        let onFoot = s.apex == 0 && way > 0.5 && (s.pose == .walk || s.pose == .weak)
        // Only a weak animal is that slow.
        let tired = onFoot ? way / gait.stride / s.duration < 1.2 : s.pose == .walk && s.duration > 0.65
        play(Movement(species, s.pose, from: now, duration: s.duration,
                      walk: onFoot ? (stride ?? gait.start, strides) : nil, tired: tired))
    }

    public func play(_ pose: PetPose, duration: Double) {
        play(Movement(species, pose, from: now, duration: duration))
    }

    /// Turns the head up by so many degrees, or back to where it was. Only for a resting animal; nothing happens while
    /// it still settles down, or when the difference would hardly show.
    public func glance(_ degrees: Double) {
        guard running.map({ CACurrentMediaTime() - $0.start > $0.move.length }) ?? true else { return }
        var p = ahead
        p.headRot += degrees
        if degrees != 0 { p.headX += 0.8; p.eye = max(p.eye, 0.9) }
        guard abs(p.headRot - current.headRot) > 3 || degrees == 0 && p != current else { return }
        var m = Movement(species, .idle, from: current, duration: 0.35)
        m.glance = p
        play(m)
    }

    /// Carries the ball in its mouth.
    public func hold(_ on: Bool) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        toy.isHidden = !on
        CATransaction.commit()
    }

    /// Where in its stride the animal is, if it is walking.
    private var stride: Double? {
        guard let r = running, let p = r.move.phase(at: CACurrentMediaTime() - r.start) else { return phase }
        return p
    }

    private func play(_ move: Movement) {
        let samples = samples(move), end = samples[samples.count - 1]
        start(move)
        raiseTag(over: move.walk == nil && Movement.isRest(move.pose) ? [end] : samples)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        apply(end)
        animate(samples, move.length)
        CATransaction.commit()
        shownRight = right
    }

    private func samples(_ move: Movement, from t: Double = 0) -> [[PartID: CGAffineTransform]] {
        let rest = move.length - t, n = max(2, Int(rest * 40))
        return (0...n).map { rig.transforms(move.joints(at: t + Double($0) / Double(n) * rest)) }
    }

    private func animate(_ samples: [[PartID: CGAffineTransform]], _ duration: Double) {
        for (id, l) in parts + [(.head, toy)] {
            let m = samples.compactMap { $0[id] }
            guard m.contains(where: { $0 != m[0] }) else { continue }
            let a = CAKeyframeAnimation(keyPath: "transform")
            a.values = m.map { NSValue(caTransform3D: matrix($0)) }
            a.duration = duration
            a.calculationMode = .linear
            a.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: maxFPS, preferred: maxFPS)
            l.add(a, forKey: "pose")
        }
    }

    /// Ends what was playing and remembers where the new movement leads.
    private func start(_ move: Movement) {
        current = move.joints(at: move.length)
        if move.glance == nil { ahead = current }
        phase = move.phase(at: move.length)
        running = (move, CACurrentMediaTime())
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for l in parts.map(\.layer) + [toy] { l.removeAnimation(forKey: "pose") }
        for l in [root, ghost, tag, flip] { l.removeAnimation(forKey: "fade"); l.removeAnimation(forKey: "jump") }
        ghost.contents = nil
        let o = move.pose == .dead ? Float(PetRenderer.deadOpacity) : 1
        if flip.opacity != o {
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = flip.presentation()?.opacity ?? flip.opacity
            a.duration = 0.8
            flip.add(a, forKey: "pale")
            flip.opacity = o
        }
        CATransaction.commit()
    }

    // MARK: Reduce Motion

    private static func halfway(_ a: CAKeyframeAnimation, _ duration: Double) {
        a.keyTimes = [0, 0.5, 1]; a.calculationMode = .discrete; a.duration = duration
    }

    /// Nothing moves: to another place the animal fades out and in again, in place one pose dissolves into the next.
    private func fade(_ s: PetStep) {
        let before = now, wasRight = shownRight, old = rig.transforms(before), pale = flip.opacity
        let move = Movement(species, s.pose, from: before, duration: s.duration, still: true)
        let new = rig.transforms(move.joints(at: 0))
        start(move)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit(); shownRight = right }
        apply(new)
        guard s.from != s.to else {
            if new != old || wasRight != right, let look, let img = PetRenderer.image(look, rig: before, pixelHeight: Int(PetShape.canvas(look).height * unit * scale)) {
                let box = PetShape.canvas(look)
                ghost.contents = img
                ghost.anchorPoint = CGPoint(x: -box.minX / box.width, y: -box.minY / box.height)
                ghost.bounds = CGRect(x: 0, y: 0, width: box.width * unit, height: box.height * unit)
                ghost.transform = CATransform3DMakeScale(wasRight ? 1 : -1, 1, 1)
                let d = min(0.5, s.duration)
                dissolve(ghost, [pale, 0], [0, 1], d)
                dissolve(flip, [0, flip.opacity, flip.opacity], [0, 0.6, 1], d)
            }
            raiseTag(over: [new])
            return
        }
        let mid = 0.5, edge = min(0.45, 0.4 / s.duration)
        dissolve(root, [1, 1, 0, 0, 1, 1], [0, mid - edge, mid - 0.04, mid + 0.04, mid + edge, 1], s.duration)
        for (id, l) in parts {
            guard let a = old[id], let b = new[id], a != b else { continue }
            let k = CAKeyframeAnimation(keyPath: "transform")
            k.values = [NSValue(caTransform3D: matrix(a)), NSValue(caTransform3D: matrix(b))]
            Self.halfway(k, s.duration)
            l.add(k, forKey: "pose")
        }
        if wasRight != right {
            let k = CAKeyframeAnimation(keyPath: "transform")
            k.values = [wasRight, right].map { NSValue(caTransform3D: CATransform3DMakeScale($0 ? 1 : -1, 1, 1)) }
            Self.halfway(k, s.duration)
            flip.add(k, forKey: "jump")
        }
        raiseTag(over: [new])
    }

    private func dissolve(_ l: CALayer, _ values: [Float], _ times: [Double], _ duration: Double) {
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = values; a.keyTimes = times.map { NSNumber(value: $0) }; a.duration = duration
        l.add(a, forKey: "fade")
    }

    // MARK: The way across the screen

    /// Moves the animal along the step's path.
    public func travel(_ s: PetStep, origin: CGPoint) {
        func local(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x - origin.x, y: p.y - origin.y) }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        root.removeAnimation(forKey: "path")
        root.position = local(s.to)
        if s.from != s.to || s.apex > 0 {
            let a = CAKeyframeAnimation(keyPath: "position")
            if s.fades {
                a.values = [NSValue(point: local(s.from)), NSValue(point: local(s.to))]
                Self.halfway(a, s.duration)
            } else {
                let n = max(2, Int(s.duration * 60))
                a.values = (0...n).map { NSValue(point: local(s.position(at: Double($0) / Double(n)))) }
                a.duration = s.duration
                a.calculationMode = .linear
                a.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: maxFPS, preferred: maxFPS)
            }
            root.add(a, forKey: "path")
        }
        CATransaction.commit()
    }

    public func place(_ p: CGPoint, origin: CGPoint) {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        root.removeAnimation(forKey: "path")
        root.position = CGPoint(x: p.x - origin.x, y: p.y - origin.y)
        CATransaction.commit()
    }
}
