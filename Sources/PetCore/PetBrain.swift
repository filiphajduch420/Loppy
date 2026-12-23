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
    private var temper: Temper { .of(activity).drowsy(drowsiness) }
    /// The time of day, 0..<24. It sleeps more at night and stretches in the morning; nil: always the middle of the day.
    public var hour: Double?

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
    /// It has just slept.
    private var woke = false
    /// The last planned step was a walk (not a hop) along the ground, so all of the way has to stay good, not just its end.
    private var onFoot = false

    /// Something to do in place once it is there, looking towards `facing`.
    public struct Act: Equatable, Sendable {
        public var pose: PetPose, seconds: Double, facing: CGFloat?
        public init(_ pose: PetPose, _ seconds: Double, facing: CGFloat? = nil) { self.pose = pose; self.seconds = seconds; self.facing = facing }
    }

    /// Somewhere to go and what to do there.
    private struct Errand {
        enum Kind: Equatable { case bowl(Treat), call, play }
        var kind: Kind
        /// How far before `x` it stops, on the nearer side.
        var x: CGFloat, before: CGFloat = 0
        var steps: Int
        var rushes = false
        var isThere = false
        var acts: [Act] = []
    }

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
        woke = s.pose == .sleep && s.duration > 12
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
        if woke, !napNext, !reduceMotion, let s = wakeUp() { return s }
        if napNext { napNext = false; return rest(.sleep, 20...45) }
        if rested, reduceMotion, chance(temper.relocates) { rested = false; return roam() }
        if rested, owed <= 0, !reduceMotion {
            rested = false
            if chance(0.12 * (1 - 0.7 * drowsiness)) { return special() }
            if chance(0.4) { facingRight.toggle() }
            outing = Int.random(in: pace.hops ? temper.hops : temper.walks, using: &rng) - 1
            return roam()
        }
        rested = true
        if quiet > temper.quiet { quiet = 0; return rest(.sleep, temper.longSleep) }
        if owed <= 0, !reduceMotion { return rest(chance(0.6) ? .idle : .sit, 2...4.5) }        // just catching its breath
        let tired = drowsiness
        if tired > 0, !reduceMotion, chance(0.12 * tired) { napNext = chance(0.6); return act(.yawn) }
        switch Double.random(in: 0..<1, using: &rng) {
        case ..<(0.55 - 0.25 * tired): return rest(.idle, 2.5...6)
        case ..<(0.8 - 0.3 * tired): return rest(.sit, 3...7)
        case ..<(0.95 - 0.2 * tired):
            napNext = chance(0.18 + 0.3 * tired)            // sometimes it dozes off lying down
            return chance(0.35) ? rest(.lounge, 8...18) : rest(.lie, 6...13)
        default: return rest(.sleep, temper.nap)
        }
    }

    /// 0 by day, 1 at night, in between in the evening and early in the morning.
    private var drowsiness: Double {
        guard let hour else { return 0 }
        switch hour {
        case ..<5.5: return 1
        case ..<7: return (7 - hour) / 1.5
        case ..<20: return 0
        case ..<22.5: return (hour - 20) / 2.5
        default: return 1
        }
    }

    /// After a sleep: a good stretch in the morning, now and then at other times.
    private mutating func wakeUp() -> PetStep? {
        let morning = hour.map { $0 >= 5 && $0 < 10 } ?? false
        guard chance(morning ? 0.9 : 0.5) else { return nil }
        return act(morning || chance(0.6) ? .stretch : .yawn)
    }

    /// One of the movements in place, as long as it usually takes.
    private mutating func act(_ p: PetPose) -> PetStep {
        onFoot = false
        return stay(p, Self.takes(p))
    }

    /// Seconds.
    public static func takes(_ p: PetPose) -> Double {
        switch p { case .yawn: 1.9; case .stretch: 2.3; case .greet: 2; case .sniff: 1.8; case .stalk: 1.2; case .nudge: 0.7; default: 1.5 }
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

    /// It is running after something.
    private var rushes: Bool { !isWeak && errands.first?.rushes == true }
    private var speed: CGFloat { pace.speed * scale * (isWeak ? Pace.weakSpeed : rushes ? Pace.rush : 1) }

    private mutating func strideLength() -> CGFloat {
        if pace.hops { return CGFloat.random(in: isWeak ? Pace.weakHop : rushes ? Pace.rushHop : Pace.hop, using: &rng) * scale }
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
            return PetStep(pose: .walk, from: from, to: p, apex: apex * scale, duration: isWeak ? Pace.weakHopTime : rushes ? Pace.rushHopTime : Pace.hopTime, facingRight: facingRight)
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
        let e = Errand(kind: .bowl(t), x: p.x, before: bowlDistance, steps: patience,
                       acts: [Act(t == .food ? .eat : .drink, Double.random(in: 2.8...3.2, using: &rng), facing: p.x)])
        if let i = errands.firstIndex(where: { $0.kind == e.kind }) { errands[i] = e } else { errands.append(e) }
    }

    /// Comes to `x` with the next steps, as far as the ground allows, and is glad to be there. Bowls wait until then.
    public mutating func summon(to x: CGFloat) {
        attend()
        errands.removeAll { $0.kind == .call || $0.kind == .play }
        let sit = Act(isWeak ? .weak : .sit, Double.random(in: 4...8, using: &rng))
        errands.insert(Errand(kind: .call, x: x, steps: patience, acts: isWeak || reduceMotion ? [sit] : [Act(.greet, Self.takes(.greet)), sit]), at: 0)
    }

    /// A leap of joy, or whatever comes closest to it.
    public mutating func joy() -> PetStep { attend(); return special() }

    // MARK: Playing

    /// Goes to `x`, or `before` it, and does something there. What it was told earlier comes first.
    public mutating func play(at x: CGFloat, before: CGFloat = 0, rushes: Bool = false, then acts: [Act] = []) {
        attend()
        errands.append(Errand(kind: .play, x: x, before: before, steps: patience, rushes: rushes, acts: acts))
    }
    /// The same without going anywhere.
    public mutating func play(_ acts: [Act]) {
        attend()
        errands.append(Errand(kind: .play, x: position.x, steps: 0, isThere: true, acts: acts))
    }
    public mutating func stopPlaying() { errands.removeAll { $0.kind == .play } }

    /// It has something to do.
    public var isBusy: Bool { !errands.isEmpty }
    /// On foot, without a jump over the Dock's edge.
    public func canWalk(to x: CGFloat) -> Bool { land.stretch(at: position.x).contains(x) }
    /// The ground it can walk on from here.
    public var reach: ClosedRange<CGFloat> { land.stretch(at: position.x) }
    public mutating func turn(to x: CGFloat) { if x != position.x { facingRight = x > position.x } }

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
        while let e = errands.first {
            if !e.isThere {
                let foot = land.stretch(at: position.x)
                var goal = e.before == 0 ? place(e.x).x : beside(place(e.x).x, e.before)
                if isWeak { goal = min(foot.upperBound, max(foot.lowerBound, goal)) }
                if e.steps > 0, abs(goal - position.x) > 1 {
                    errands[0].steps -= 1
                    if reduceMotion { return fade(from: position, to: place(goal)) }
                    if let s = move(right: goal > position.x, goal: goal) {
                        // Nothing to do there: with this step the errand is done.
                        if e.acts.isEmpty, position.x == goal { errands.removeFirst() }
                        return s
                    }
                }
                errands[0].isThere = true
            }
            guard let a = e.acts.first else { errands.removeFirst(); continue }
            errands[0].acts.removeFirst()
            if errands[0].acts.isEmpty { errands.removeFirst() }
            if let x = a.facing { turn(to: place(x).x) }
            return a.pose == .special ? special() : { onFoot = false; return stay(a.pose, a.seconds) }()
        }
        return nil
    }

    /// Where to stand at a bowl: on the near side, or on the other when there is no room.
    private func beside(_ bowl: CGFloat, _ away: CGFloat) -> CGFloat {
        let foot = land.stretch(at: bowl), near = position.x > bowl ? away : -away
        if foot.contains(bowl + near) { return bowl + near }
        if foot.contains(bowl - near) { return bowl - near }
        return bowl - foot.lowerBound > foot.upperBound - bowl ? foot.lowerBound : foot.upperBound
    }

    public func stay(_ pose: PetPose, _ duration: TimeInterval) -> PetStep {
        PetStep(pose: pose, from: position, to: position, apex: 0, duration: duration, facingRight: facingRight)
    }
}
