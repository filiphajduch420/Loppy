import CoreGraphics
import Foundation

/// Decides what the animal does next, one whole step at a time. Knows nothing about windows or clocks.
public struct PetBrain<R: RandomNumberGenerator> {
    /// For measuring only.
    public enum Mode: Sendable { case normal, alwaysMoving, alwaysResting }

    public private(set) var world: PetWorld { didSet { land = Ground(world, half: half) } }
    /// The feet. After `next()` this is where the planned step ends.
    public private(set) var position: CGPoint
    public private(set) var facingRight = true
    public var mode = Mode.normal
    public let species: Species
    public var activity = Activity.normal
    /// Slow, never jumps; stays on the surface it is on unless the world changes under it.
    public var isWeak = false { didSet { if isWeak != oldValue { outing = 0; owed = 0 } } }
    /// Reduce Motion: no hops or jumps, only fades (`PetStep.fades`).
    public var reduceMotion = false { didSet { if reduceMotion != oldValue { outing = 0; owed = 0 } } }
    /// Half the animal's width in points; it keeps this far from screen and Dock edges.
    public let half: CGFloat
    private let scale: CGFloat
    private var rng: R
    private var land: Ground
    private var pace: Pace { .of(species) }
    private var temper: Temper { .of(activity) }

    /// Hops or walks left of the current outing.
    private var outing = 0
    /// It has rested since the last outing.
    private var rested = false
    /// Rest it still owes for the motion so far, in seconds. Negative after a long sleep: then the rests are short.
    private var owed = 3.0
    /// Seconds since somebody last paid attention to it.
    private var quiet = 0.0
    private var napNext = false
    private var errands: [Errand] = []
    /// The last planned step was a walk (not a hop) along the ground, so all of the way has to stay good, not just its end.
    private var onFoot = false

    /// Somewhere to go: a bowl, or where the owner called it.
    private struct Errand { var x: CGFloat; var treat: Treat?; var steps: Int }

    public init(world: PetWorld, species: Species, scale: CGFloat = 1, x: CGFloat? = nil, rng: R) {
        self.world = world; self.species = species; self.scale = scale; self.rng = rng
        half = 30 * scale
        land = Ground(world, half: half)
        position = land.place(x ?? world.screen.midX)
    }

    // MARK: Ground

    /// Height of the ground under `x`.
    public func ground(at x: CGFloat) -> CGFloat { land.height(at: x) }

    /// The nearest standing place at or around `x`: on the Dock or beside it, never half over its edge.
    public func place(_ x: CGFloat) -> CGPoint { land.place(x) }

    // MARK: Planning

    public mutating func next() -> PetStep {
        let s = plan()
        if s.pose != .sleep { quiet += s.duration }
        let moves = s.from != s.to || s.apex > 0 || s.pose == .special
        owed += moves ? s.duration * (1 - temper.motion) / temper.motion : -s.duration
        owed = min(180, max(-240, owed))
        return s
    }

    private mutating func plan() -> PetStep {
        if let s = runErrand() { return s }
        switch mode {
        case .alwaysMoving: return roam()
        case .alwaysResting: return rest(.idle, 4...8)
        case .normal: break
        }
        if outing > 0 { outing -= 1; return roam() }
        if isWeak { return planWeak() }
        if napNext { napNext = false; return rest(.sleep, 20...45) }
        if rested, reduceMotion, chance(temper.relocates) { rested = false; return roam() }
        if rested, owed <= 0, !reduceMotion {
            rested = false
            if chance(0.12) { return special() }
            if chance(0.4) { facingRight.toggle() }
            outing = Int.random(in: pace.hops ? temper.hops : temper.walks, using: &rng) - 1
            return roam()
        }
        rested = true
        if quiet > temper.quiet { quiet = 0; return rest(.sleep, temper.longSleep) }
        if owed <= 0, !reduceMotion { return rest(chance(0.6) ? .idle : .sit, 2...4.5) }        // just catching its breath
        switch Double.random(in: 0..<1, using: &rng) {
        case ..<0.55: return rest(.idle, 2.5...6)
        case ..<0.8: return rest(.sit, 3...7)
        case ..<0.95:
            napNext = chance(0.18)              // sometimes it dozes off lying down
            return rest(.lie, 6...13)
        default: return rest(.sleep, temper.nap)
        }
    }

    private mutating func planWeak() -> PetStep {
        napNext = false
        switch Double.random(in: 0..<1, using: &rng) {
        case ..<0.12:
            outing = pace.hops && !reduceMotion ? Int.random(in: 1...3, using: &rng) : 0
            if chance(0.4) { facingRight.toggle() }
            return roam()
        case ..<0.25: return rest(.lie, 6...12)
        case ..<0.32: return rest(.sleep, 15...30)
        default: return rest(.weak, 8...20)
        }
    }

    private mutating func chance(_ p: Double) -> Bool { Double.random(in: 0..<1, using: &rng) < p }

    private mutating func rest(_ pose: PetPose, _ range: ClosedRange<Double>) -> PetStep {
        onFoot = false
        return stay(pose, Double.random(in: range, using: &rng))
    }

    private mutating func special() -> PetStep {
        onFoot = false
        return PetStep(pose: .special, from: position, to: position, apex: pace.specialApex * scale, duration: pace.specialDuration, facingRight: facingRight)
    }

    // MARK: Getting about

    /// Somewhere else, no matter where: ahead, or back when there is no way ahead.
    private mutating func roam() -> PetStep {
        if reduceMotion {
            let s = isWeak ? land.stretch(at: position.x) : world.screen.minX...max(world.screen.minX, world.screen.maxX)
            let p = place(CGFloat.random(in: s, using: &rng))
            return p == position ? rest(.idle, 2.5...6) : fade(from: position, to: p)
        }
        for _ in 0..<2 {
            if let s = move(right: facingRight) { return s }
            facingRight.toggle()
        }
        return rest(isWeak ? .weak : .idle, 2.5...6)
    }

    /// One step in that direction, up to `goal` when there is one; nil when there is no way.
    private mutating func move(right: Bool, goal: CGFloat? = nil) -> PetStep? {
        let dir: CGFloat = right ? 1 : -1, foot = land.stretch(at: position.x)
        let edge = right ? foot.upperBound : foot.lowerBound
        let room = (edge - position.x) * dir
        // A last bit so short that it would look like a twitch belongs to the jump over the edge.
        let twitch = pace.hops ? half * 0.6 : speed * 0.5
        var end = edge, left = room
        if let goal, foot.contains(goal) { end = goal; left = (goal - position.x) * dir }
        else if room < twitch { return cross(dir, room: room, goal: goal) }
        guard left > 0 else { return nil }
        var length = strideLength()
        // The same goes for the last step before the goal: share the way between the last two.
        if left > length, left < length * 1.5 { length = left / 2 }
        return go(to: CGPoint(x: left <= length ? end : position.x + dir * length, y: position.y))
    }

    /// Jumps over the Dock's edge ahead, up or down.
    private mutating func cross(_ dir: CGFloat, room: CGFloat, goal: CGFloat?) -> PetStep? {
        guard !isWeak else { return nil }
        var x = position.x + dir * max(half * 2.4, room + half * 1.8)
        if let goal, (x - goal) * dir > 0 { x = goal }
        let target = place(x)
        guard (target.x - position.x) * dir > max(half * 0.3, room), target.y != position.y else { return nil }
        return jump(from: position, to: target)
    }

    private var speed: CGFloat { pace.speed * scale * (isWeak ? Pace.weakSpeed : 1) }

    private mutating func strideLength() -> CGFloat {
        if pace.hops { return CGFloat.random(in: isWeak ? Pace.weakHop : Pace.hop, using: &rng) * scale }
        return speed * CGFloat(Double.random(in: isWeak ? Pace.weakWalk : Pace.walk, using: &rng))
    }

    /// A hop or a walk over level ground.
    private mutating func go(to p: CGPoint) -> PetStep {
        let from = position
        if p.x != from.x { facingRight = p.x > from.x }
        position = p
        onFoot = !pace.hops
        if pace.hops {
            let apex = isWeak ? 5 : CGFloat.random(in: 11...16, using: &rng)
            return PetStep(pose: .walk, from: from, to: p, apex: apex * scale, duration: isWeak ? Pace.weakHopTime : Pace.hopTime, facingRight: facingRight)
        }
        return PetStep(pose: .walk, from: from, to: p, apex: 0, duration: max(0.1, Double(abs(p.x - from.x) / speed)), facingRight: facingRight)
    }

    private mutating func jump(from: CGPoint, to p: CGPoint) -> PetStep {
        if p.x != from.x { facingRight = p.x > from.x }
        position = p
        onFoot = false
        return PetStep(pose: .jump, from: from, to: p, apex: CGFloat.random(in: 21...26, using: &rng) * scale,
                       duration: 0.5 + Double(abs(p.y - from.y)) * 0.0035, facingRight: facingRight)
    }

    private mutating func fall(from: CGPoint, to: CGPoint) -> PetStep {
        position = to
        onFoot = false
        let h = Double(max(1, from.y - to.y))
        return PetStep(pose: .fall, from: from, to: to, apex: 0, duration: max(0.12, (2 * h / 2600).squareRoot()), facingRight: facingRight)
    }

    private mutating func fade(from: CGPoint, to p: CGPoint) -> PetStep {
        if p.x != from.x { facingRight = p.x > from.x }
        position = p
        onFoot = false
        return PetStep(pose: isWeak ? .weak : .idle, from: from, to: p, apex: 0, duration: Pace.fade, facingRight: facingRight, fades: true)
    }

    // MARK: Interruptions

    /// The Dock or the screen changed while the animal was at `now`. Returns a step when what it does cannot go on.
    /// Errands continue afterwards.
    public mutating func update(world w: PetWorld, now: CGPoint) -> PetStep? {
        guard w != world else { return nil }
        world = w
        if place(position.x) == position {                              // the end of the step is still good ...
            if now == position || !onFoot { return nil }
            // ... but on foot the Dock may have come up in between.
            if place(now.x) == now, land.stretch(at: now.x).contains(position.x) { return nil }
        }
        return settle(from: now)
    }

    /// Let go at `p` (after being carried).
    public mutating func drop(at p: CGPoint) -> PetStep {
        quiet = 0
        return settle(from: p)
    }

    /// To the nearest standing place, from anywhere.
    private mutating func settle(from p: CGPoint) -> PetStep {
        outing = 0; napNext = false
        let target = place(p.x)
        if target == p {
            position = p; onFoot = false
            return stay(isWeak ? .weak : .idle, 0.6)
        }
        if reduceMotion { return fade(from: p, to: target) }
        if target.y == p.y { position = p; return go(to: target) }      // only a step aside
        return target.y >= p.y - 1 ? jump(from: p, to: target) : fall(from: p, to: target)
    }

    // MARK: Attention

    /// How far from the middle of a bowl it stands to eat.
    public var bowlDistance: CGFloat { 40 * scale }

    /// A free place for a bowl a short way from the animal, on the same surface.
    public mutating func bowlSpot() -> CGPoint {
        let foot = land.stretch(at: position.x), d = CGFloat.random(in: 75...130, using: &rng) * scale
        let ahead = position.x + (facingRight ? d : -d), behind = position.x + (facingRight ? -d : d)
        if foot.contains(ahead) { return place(ahead) }
        if foot.contains(behind) { return place(behind) }
        // Little room: at the farther end.
        return place(position.x - foot.lowerBound > foot.upperBound - position.x ? foot.lowerBound : foot.upperBound)
    }

    /// Goes to the bowl at `p` with the next steps, then plans one `.eat` or `.drink` step facing it.
    /// Food and water can wait for each other; another bowl of the same kind replaces the first.
    public mutating func visit(bowl p: CGPoint, _ t: Treat) {
        attend()
        let e = Errand(x: p.x, treat: t, steps: patience)
        if let i = errands.firstIndex(where: { $0.treat == t }) { errands[i] = e } else { errands.append(e) }
    }

    /// Comes to `x` with the next steps, as far as the ground allows. Bowls wait until it has been there.
    public mutating func summon(to x: CGFloat) {
        attend()
        errands.removeAll { $0.treat == nil }
        errands.insert(Errand(x: x, treat: nil, steps: patience), at: 0)
    }

    /// Ends a sleep early. Only for a resting animal: the returned step replaces the running one.
    public mutating func wake() -> PetStep {
        attend()
        rested = true; owed = min(owed, 0)                              // soon off again
        return stay(.idle, Double.random(in: 1.5...3, using: &rng))
    }

    /// Another animal already rests at `x`: one step away from there, if there is a way.
    public mutating func stepAside(from x: CGFloat) -> PetStep {
        if x != position.x { facingRight = position.x > x }
        return roam()
    }

    private mutating func attend() { quiet = 0; outing = 0; napNext = false }

    /// Enough steps to cross the whole screen even when weak; then it gives up and eats where it is.
    private var patience: Int { 20 + Int(min(20_000, world.screen.width) / (Pace.weakHop.lowerBound * scale)) }

    private mutating func runErrand() -> PetStep? {
        guard let e = errands.first else { return nil }
        let foot = land.stretch(at: position.x)
        var goal = e.treat == nil ? place(e.x).x : beside(place(e.x).x)
        if isWeak { goal = min(foot.upperBound, max(foot.lowerBound, goal)) }
        if e.steps > 0, abs(goal - position.x) > 1 {
            errands[0].steps -= 1
            if reduceMotion { return fade(from: position, to: place(goal)) }
            if let s = move(right: goal > position.x, goal: goal) { return s }
        }
        errands.removeFirst()
        guard let t = e.treat else { return rest(isWeak ? .weak : .sit, 4...8) }
        let bowl = place(e.x).x
        if bowl != position.x { facingRight = bowl > position.x }
        return rest(t == .food ? .eat : .drink, 2.8...3.2)
    }

    /// Where to stand at a bowl: on the near side, or on the other when there is no room.
    private func beside(_ bowl: CGFloat) -> CGFloat {
        let foot = land.stretch(at: bowl), near = position.x > bowl ? bowlDistance : -bowlDistance
        if foot.contains(bowl + near) { return bowl + near }
        if foot.contains(bowl - near) { return bowl - near }
        return bowl - foot.lowerBound > foot.upperBound - bowl ? foot.lowerBound : foot.upperBound
    }

    public func stay(_ pose: PetPose, _ duration: TimeInterval) -> PetStep {
        PetStep(pose: pose, from: position, to: position, apex: 0, duration: duration, facingRight: facingRight)
    }
}
