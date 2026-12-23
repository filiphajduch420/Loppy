import AppKit
import PetArt
import PetCore

/// A thing thrown for one animal.
struct Game {
    enum Toy { case ball, snack }
    var toy: Toy
    /// Where it lies, or will when it has stopped.
    var at: CGPoint
    /// Where the animal was, and where a dog brings the ball.
    var home: CGFloat
    var pushes = 0
    /// In the dog's mouth.
    var isHeld = false
    var isBack = false
    var isSeen = false
}

enum Toss {
    /// Falls, bounces twice and rolls to a stop, 60 points a second.
    static func path(from a: CGPoint, to b: CGPoint, seconds: Double) -> [CGPoint] {
        // Shares of the time, and how high it comes in each of them.
        let legs: [(until: Double, high: Double)] = [(0.42, 0), (0.64, 0.3), (0.78, 0.1), (1, 0)], n = max(2, Int(seconds * 60))
        return (0...n).map { i in
            let u = Double(i) / Double(n), way = 1 - (1 - u) * (1 - u) * (1 - 0.35 * u)
            var y = 0.0, from = 0.0
            for (k, l) in legs.enumerated() {
                if u <= l.until {
                    let t = (u - from) / (l.until - from)
                    y = k == 0 ? 1 - t * t : l.high * 4 * t * (1 - t)
                    break
                }
                from = l.until
            }
            return CGPoint(x: a.x + (b.x - a.x) * way, y: b.y + (a.y - b.y) * y)
        }
    }

    /// Pushed along the ground, slower and slower.
    static func roll(from a: CGPoint, to b: CGPoint, seconds: Double) -> [CGPoint] {
        let n = max(2, Int(seconds * 60))
        return (0...n).map { let u = 1 - Double($0) / Double(n); return CGPoint(x: b.x + (a.x - b.x) * u * u, y: b.y) }
    }
}

/// Two animals doing something together. Each of them plans its own steps; this only tells them what is next.
@MainActor
final class Meeting {
    enum Kind: CaseIterable { case sniff, chase, nap }
    private(set) var kind: Kind
    /// Whoever leaves the desktop ends it; weak, because an animal can also just be gone.
    private weak var one: PetController?, two: PetController?
    private var hasMet = false
    private var laps = 0, ready: Set<ObjectIdentifier> = []
    private var twoRuns = false
    private let begin = CACurrentMediaTime()
    static let limit = 60.0

    init(_ kind: Kind, _ one: PetController, _ two: PetController) {
        self.kind = kind; self.one = one; self.two = two
    }

    private func other(_ c: PetController) -> PetController? { c === one ? two : one }
    private func place(of c: PetController?) -> CGFloat? { c?.brain.position.x }

    /// `one` plans its next step right after this.
    func start() {
        guard let one, let two else { return }
        one.meeting = self; two.meeting = self
        if kind == .chase { lap(asking: one); return }
        // One comes, the other waits and watches it come.
        let nap = kind == .nap, gap = nap ? Self.asleep(one, two) : Self.noses(one, two)
        one.brain.play(at: two.brain.position.x, before: gap, then: nap ? sleep(one) : hello(one))
        two.brain.play([.init(nap ? .lie : .sit, 25, facing: one.brain.position.x)])
        two.hurry()
    }

    private func hello(_ c: PetController) -> [Act] {
        let x = place(of: other(c))
        return [Act(.sniff, 1.8, facing: x), Act(.greet, 2, facing: x)]
    }
    /// Now and then one of them keeps the other from sleeping for a while.
    private func sleep(_ c: PetController) -> [Act] { [Act(.yawn, 1.9), Act(.sleep, Double.random(in: 45...100))] }

    /// Feet to feet when their noses touch, and when they lie next to each other.
    static func noses(_ a: PetController, _ b: PetController) -> CGFloat { a.front + b.front + 5 }
    static func asleep(_ a: PetController, _ b: PetController) -> CGFloat { (a.width + b.width) * 0.42 }

    /// One of them has begun a step.
    func began(_ s: PetStep, _ c: PetController) {
        guard !hasMet, let two, c === one, kind != .chase, s.pose == .sniff || s.pose == .yawn else { return }
        hasMet = true
        two.brain.stopPlaying()
        two.brain.play(kind == .nap ? sleep(two) : hello(two))
        two.hurry()
    }

    /// One of them has done everything it was told.
    func next(_ c: PetController) {
        guard CACurrentMediaTime() - begin < Self.limit / c.speed else { end(); return }
        switch kind {
        case .nap: end()
        case .sniff:
            guard hasMet else { end(); return }
            ready.insert(ObjectIdentifier(c))
            guard ready.count == 2 else { wait(c); return }
            if Bool.random() { kind = .chase; lap(asking: c) } else { end() }
        case .chase:
            ready.insert(ObjectIdentifier(c))
            guard ready.count == 2 else { wait(c); return }
            if laps < 3 { lap(asking: c) } else { end() }
        }
    }

    private func wait(_ c: PetController) { c.brain.play([Act(.idle, 0.5, facing: place(of: other(c)))]) }

    /// The one who was chased chases now. `asking` plans its next step right after this, the other one is told.
    private func lap(asking: PetController) {
        guard let one, let two else { end(); return }
        ready = []; laps += 1; twoRuns.toggle()
        let runner = twoRuns ? two : one, hunter = twoRuns ? one : two, r = runner.brain.reach, x = runner.brain.position.x, far = 420 * runner.unitScale
        // Away from the hunter, or past it when there is no way.
        let away: CGFloat = hunter.brain.position.x > x ? -1 : 1, long = CGFloat.random(in: 0.55...1) * far
        func fit(_ v: CGFloat) -> CGFloat { min(r.upperBound, max(r.lowerBound, v)) }
        var goal = fit(x + away * long)
        if abs(goal - x) < far * 0.4 { goal = fit(x - away * long) }
        runner.brain.play(at: goal, rushes: true)
        hunter.brain.play([Act(.stalk, 0.6, facing: x)])
        hunter.brain.play(at: goal, before: Self.noses(runner, hunter), rushes: true)
        for c in [one, two] where c !== asking { c.hurry() }
    }

    func end() {
        for c in [one, two] { guard let c, c.meeting === self else { continue }
            c.meeting = nil; c.lastMeeting = CACurrentMediaTime()
            c.brain.stopPlaying()
        }
    }
}

typealias Act = PetBrain<SystemRandomNumberGenerator>.Act

extension PetController {
    /// Nothing stands in the way of playing; for the menu.
    public var canPlay: Bool { !isStill && !isWeak && carried == nil }
    var unitScale: CGFloat { height / 72 }
    /// From the feet to the nose.
    var front: CGFloat { PetShape.body(look).maxX * unit }
    private var ballSize: CGFloat { Prop.ballRadius * unit }

    // MARK: Thrown by the owner

    /// Throws a ball. A dog brings it back, a cat hunts it, a rabbit pushes it along with its nose.
    public func throwBall() { toss(.ball) }
    /// Something good to eat.
    public func giveSnack() { toss(.snack) }

    private func toss(_ toy: Game.Toy) {
        guard absence.isEmpty || absence == .buried, !isStill, carried == nil, bowl == nil, toy == .snack || !isWeak else { return }
        stopPlay()
        goOut(.called)
        let r = brain.reach, x = brain.position.x, d = (toy == .ball ? CGFloat.random(in: 190...380) : .random(in: 75...130)) * unitScale
        // Where there is more room, mostly.
        let right = r.upperBound - x > d ? (x - r.lowerBound > d ? Bool.random() : true) : r.upperBound - x > x - r.lowerBound
        let to = brain.place(min(r.upperBound, max(r.lowerBound, x + (right ? d : -d))))
        game = Game(toy: toy, at: to, home: x)
        moveToy(always: true)
        if !brain.reduceMotion {
            let from = CGPoint(x: x + (right ? -50 : 50) * unitScale, y: to.y + 120 * unitScale), seconds = (toy == .ball ? 1.4 : 0.7) / speed
            stage.moveProp(key(toy), along: toy == .ball ? Toss.path(from: from, to: to, seconds: seconds)
                           : (0...30).map { let u = Double($0) / 30; return CGPoint(x: to.x, y: to.y + 90 * unitScale * (1 - u * u)) }, seconds, radius: toy == .ball ? ballSize : 1000)
        }
        hurry()
    }

    private func key(_ t: Game.Toy) -> String { t == .ball ? "ball" : "snack" }

    /// Puts the toy where it belongs: it was thrown, or the ground under it changed.
    func moveToy(always: Bool = false) {
        guard let g = game, !g.isHeld else { return }
        let p = brain.place(g.at.x)
        guard always || p != g.at else { return }
        game?.at = p
        stage.setProp(key(g.toy), g.toy == .ball ? Prop.ball(unit: unit, scale: 2) : Prop.snack(look.species, unit: unit, scale: 2), at: p)
    }

    /// The end, whatever it was.
    func stopPlay() {
        meeting?.end()
        brain.stopPlaying()
        nudgeTimer?.invalidate(); nudgeTimer = nil
        // It may have finished with the ball, which lies there for a moment.
        if toyTimer != nil { toyTimer?.invalidate(); toyTimer = nil; stage.setProp("ball", nil) }
        guard game != nil else { return }
        game = nil
        pet.hold(false)
        stage.setProp("ball", nil); stage.setProp("snack", nil)
    }

    /// The ball lies there for a moment, then it is gone.
    private func putAway(after seconds: Double) {
        game = nil
        endOuting(in: seconds)
        toyTimer?.invalidate()
        let t = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { if let self, self.game == nil { self.toyTimer = nil; self.stage.setProp("ball", nil) } }
        }
        RunLoop.main.add(t, forMode: .common)
        toyTimer = t
    }

    func eatenUp() {
        game = nil
        stage.setProp("snack", nil)
        endOuting(in: 4)
        if isWeak || brain.reduceMotion { return }
        brain.play([look.species == .rabbit ? Act(.special, 1) : Act(.greet, 2)])
    }

    // MARK: What is next

    /// It has nothing to do any more, and a game may be going on.
    func playOn() {
        if let g = game { play(g) } else if let m = meeting { m.next(self) } else { invite() }
    }

    private func play(_ g: Game) {
        let x = g.at.x, there = brain.bowlDistance
        if g.toy == .snack { brain.play(at: x, before: there, rushes: look.species == .dog, then: [Act(.eat, 1.8, facing: x)]); return }
        let push = Act(.nudge, 0.7, facing: x), rounds = brain.reduceMotion ? 1 : 3
        switch look.species {
        case .dog:
            if g.isBack { putAway(after: 6); brain.play([Act(.greet, 2)]) }
            else if g.isHeld { brain.play(at: g.home, rushes: true, then: [Act(.nudge, 0.7)]) }
            else { brain.play(at: x, before: there, rushes: true, then: [push]) }
        case .cat, .rabbit:
            if g.pushes >= rounds {
                putAway(after: 6)
                brain.play([look.species == .cat ? Act(.sit, 4) : brain.reduceMotion ? Act(.sit, 3) : Act(.special, 1)])
            } else {
                if look.species == .cat { brain.play([Act(.stalk, g.isSeen ? 0.7 : 1.2, facing: x)]) }
                game?.isSeen = true
                brain.play(at: x, before: there, rushes: true, then: [push])
            }
        }
    }

    /// A step has begun.
    func played(_ s: PetStep) {
        meeting?.began(s, self)
        nudgeTimer?.invalidate(); nudgeTimer = nil
        let eats = s.pose == .eat && game?.toy == .snack
        guard eats || s.pose == .nudge && game?.toy == .ball else { return }
        let t = Timer(timeInterval: s.duration * (eats ? 0.6 : 0.5), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { if eats { self?.stage.setProp("snack", nil) } else { self?.touchBall() } }
        }
        RunLoop.main.add(t, forMode: .common)
        nudgeTimer = t
    }

    /// The nose or the paw is at the ball.
    private func touchBall() {
        guard let g = game, g.toy == .ball, let s = step else { return }
        let ahead: CGFloat = s.facingRight ? 1 : -1
        if look.species == .dog {
            if g.isHeld {
                game?.at.x = s.to.x + ahead * brain.bowlDistance
                game?.isHeld = false; game?.isBack = true
                pet.hold(false)
                moveToy(always: true)
            } else {
                game?.isHeld = true
                pet.hold(true)
                stage.setProp("ball", nil)
            }
            return
        }
        game?.pushes += 1
        let r = brain.reach, edge = 30 * unitScale, d = CGFloat.random(in: look.species == .cat ? 90...170 : 50...95) * unitScale
        // Off the screen would be the end of the game: it comes back from there.
        var x = g.at.x + ahead * d
        if x > r.upperBound - edge || x < r.lowerBound + edge { x = g.at.x - ahead * d * 1.4 }
        let to = brain.place(min(r.upperBound, max(r.lowerBound, x)))
        game?.at = to
        stage.moveProp("ball", along: brain.reduceMotion ? [to, to] : Toss.roll(from: g.at, to: to, seconds: 0.8 / speed), 0.8 / speed, radius: ballSize)
    }

    // MARK: Company

    private var isFree: Bool {
        guard absence.isEmpty, canPlay, game == nil, meeting == nil, bowl == nil, waiting.isEmpty, outing == .none, !brain.isBusy,
              !brain.reduceMotion, brain.mode == .normal, let s = step else { return false }
        return isRest(s) && s.pose != .sleep
    }

    /// Bored: perhaps somebody wants to do something together.
    private func invite() {
        guard sociability > 0, absence.isEmpty, canPlay, waiting.isEmpty, outing == .none, !brain.reduceMotion, brain.mode == .normal,
              CACurrentMediaTime() - lastMeeting > 45 / speed, Double.random(in: 0..<1) < sociability else { return }
        let near = others().filter { $0.isFree && $0.brain.position.y == brain.position.y && brain.canWalk(to: $0.brain.position.x)
            && CACurrentMediaTime() - $0.lastMeeting > 45 / speed }
            .min { abs($0.brain.position.x - brain.position.x) < abs($1.brain.position.x - brain.position.x) }
        guard let friend = near else { return }
        let h = hour() ?? 12, late = h < 6 || h >= 21.5
        let kinds: [Meeting.Kind] = late ? [.nap, .nap, .sniff] : [.sniff, .sniff, .chase, .chase, .nap]
        meet(friend, kinds.randomElement() ?? .sniff)
    }

    func meet(_ friend: PetController, _ kind: Meeting.Kind) { Meeting(kind, self, friend).start() }

    /// For the demo and pictures: now, with the first of the others. "sniff", "chase" or "nap".
    public func meet(_ what: String) {
        let kinds: [String: Meeting.Kind] = ["sniff": .sniff, "chase": .chase, "nap": .nap]
        guard let k = kinds[what], let friend = others().first, absence.isEmpty, friend.absence.isEmpty, canPlay, friend.canPlay else { return }
        stopPlay(); friend.stopPlay()
        meet(friend, k)
        hurry()
    }
}
