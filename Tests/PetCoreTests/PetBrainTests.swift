import CoreGraphics
import Testing
@testable import PetCore

struct Seeded: RandomNumberGenerator {
    var s: UInt64
    mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s ^ (s >> 29) }
}

typealias Brain = PetBrain<Seeded>

let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
/// None, usual, almost as wide as the screen, tiny, at the side, touching the edge, a gap just wide enough to stand in, sliding out.
let docks: [CGRect?] = [nil, CGRect(x: 330, y: 6, width: 850, height: 60), CGRect(x: 20, y: 4, width: 1472, height: 74),
                        CGRect(x: 700, y: 5, width: 110, height: 40), CGRect(x: 0, y: 100, width: 60, height: 600),
                        CGRect(x: 0, y: 0, width: 700, height: 66), CGRect(x: 55, y: 6, width: 1402, height: 60),
                        CGRect(x: 330, y: -40, width: 850, height: 60)]
let sizes = [48.0, 72, 120]

struct Animal: CustomTestStringConvertible, Sendable {
    var species: Species, height: Double
    var testDescription: String { "\(species) \(Int(height))" }
    static let all = Species.allCases.flatMap { s in sizes.map { Animal(species: s, height: $0) } }
    var scale: CGFloat { height / 72 }

    func brain(dock: CGRect?, x: CGFloat? = nil, seed: UInt64) -> Brain {
        PetBrain(world: PetWorld(screen: screen, dock: dock), species: species, scale: scale, x: x, rng: Seeded(s: seed))
    }
}

func stands(_ p: CGPoint, _ b: Brain) -> Bool {
    p.x >= screen.minX + b.half && p.x <= screen.maxX - b.half && p.y == b.ground(at: p.x) && b.place(p.x) == p
}

/// What is wrong with a planned step; nil when nothing is.
func flaw(_ s: PetStep, from at: CGPoint, _ b: Brain) -> String? {
    if s.from != at { return "starts at \(s.from), not at \(at)" }
    if s.to != b.position { return "the planner thinks it is elsewhere" }
    if !stands(s.to, b) { return "ends in the air or outside: \(s.to)" }
    if !(s.duration > 0.05 && s.duration <= 300) { return "takes \(s.duration) s" }
    let walks = s.pose == .walk && s.apex == 0
    for i in 0...8 {
        let p = s.position(at: Double(i) / 8)
        if p.x < screen.minX || p.x > screen.maxX || p.y < screen.minY || p.y > 300 { return "leaves the screen at \(p)" }
        if walks, p.y != b.ground(at: p.x) { return "walks through the air or the Dock at \(p)" }
    }
    let end = s.position(at: 1)
    if end.x != s.to.x || abs(end.y - s.to.y) > 0.01 { return "does not arrive" }
    if b.reduceMotion {
        if s.apex != 0 || [.walk, .jump, .special, .fall].contains(s.pose) { return "moves in spite of Reduce Motion" }
        if s.from != s.to, !s.fades { return "slides in spite of Reduce Motion" }
    } else {
        if s.fades { return "fades for no reason" }
        if s.from != s.to, b.species != .rabbit, s.pose == .walk, s.apex != 0 { return "hops" }
    }
    return nil
}

/// Plans `n` steps, stops at the first flaw.
func run(_ b: inout Brain, _ n: Int, _ each: (PetStep) -> String? = { _ in nil }) -> String? {
    var at = b.position
    for i in 0..<n {
        let s = b.next()
        if let f = flaw(s, from: at, b) ?? each(s) { return "step \(i): \(f) – \(s)" }
        at = s.to
    }
    return nil
}

@Test(arguments: Animal.all, docks.indices) func everyStepIsGood(_ a: Animal, _ i: Int) {
    var b = a.brain(dock: docks[i], x: 40, seed: UInt64(i) + 11)
    var poses = Set<PetPose>(), heights = Set<CGFloat>()
    let f = run(&b, 10_000) { poses.insert($0.pose); heights.insert($0.to.y); return nil }
    #expect(f == nil)
    #expect(poses.isSuperset(of: [.idle, .sit, .lie, .lounge, .sleep, .walk, .special, .stretch, .yawn]))
    if i == 1 { #expect(heights == [0, 66] && poses.contains(.jump), "goes up on the Dock and down again") }
}

@Test(arguments: Animal.all, docks.indices) func weakStaysWhereItIs(_ a: Animal, _ i: Int) {
    var b = a.brain(dock: docks[i], seed: UInt64(i) + 3)
    b.isWeak = true
    let level = b.position.y
    var time: [PetPose: Double] = [:], fastest = 0.0
    let f = run(&b, 3_000) {
        time[$0.pose, default: 0] += $0.duration
        fastest = max(fastest, abs($0.to.x - $0.from.x) / $0.duration)
        return $0.to.y != level ? "changes levels" : [.jump, .special].contains($0.pose) ? "is too lively" : nil
    }
    #expect(f == nil)
    #expect(time[.weak]! > 0.5 * time.values.reduce(0, +))
    #expect(fastest < 40 * a.scale)
    b.isWeak = false
    var recovered = false
    let g = run(&b, 500) { recovered = recovered || $0.pose == .special; return $0.pose == .weak ? "still weak" : nil }
    #expect(g == nil && recovered)
}

@Test(arguments: Animal.all, [false, true]) func reduceMotionOnlyFades(_ a: Animal, _ weak: Bool) {
    for (i, dock) in docks.enumerated() {
        var b = a.brain(dock: dock, seed: UInt64(i) + 7)
        b.reduceMotion = true; b.isWeak = weak
        let level = b.position.y
        var fades = 0
        let f = run(&b, 2_000) { if $0.fades { fades += 1 }; return weak && $0.to.y != level ? "changes levels" : nil }
        #expect(f == nil)
        #expect(fades > 20 && fades < 500)
    }
}

/// The Dock comes, goes and changes, the owner calls, feeds, lifts and wakes it, its health and the settings change; all in the middle of steps.
@Test(arguments: Animal.all) func anythingCanHappenAnyTime(_ a: Animal) {
    var rng = Seeded(s: 99)
    var b = a.brain(dock: nil, seed: 5)
    var at = b.position, failure: String?
    for n in 0..<10_000 where failure == nil {
        let s = b.next()
        failure = flaw(s, from: at, b).map { "step \(n): \($0) – \(s)" }
        at = s.to
        let now = s.position(at: Double.random(in: 0...1, using: &rng))
        var r: PetStep?, from = now
        switch Int.random(in: 0..<24, using: &rng) {
        case 0..<6: r = b.update(world: PetWorld(screen: screen, dock: docks.randomElement(using: &rng)!), now: now)
        case 6:
            from = CGPoint(x: CGFloat.random(in: 0...1512, using: &rng), y: CGFloat.random(in: 0...280, using: &rng))
            r = b.drop(at: from)
        case 7: b.visit(bowl: b.bowlSpot(), .food)
        case 8: b.visit(bowl: CGPoint(x: CGFloat.random(in: -50...1600, using: &rng), y: 0), .water)
        case 9: b.summon(to: CGFloat.random(in: -50...1600, using: &rng))
        case 10: b.isWeak.toggle()
        case 11 where Int.random(in: 0..<4, using: &rng) == 0: b.reduceMotion.toggle()
        case 12: b.activity = Activity.allCases.randomElement(using: &rng)!
        case 13 where s.from == s.to && s.apex == 0: r = b.wake()
        default: break
        }
        if let r {
            failure = failure ?? flaw(r, from: from, b).flatMap { r.pose == .fall && $0.hasPrefix("moves") ? nil : "after step \(n): \($0) – \(r)" }
            at = r.to
        } else if !stands(b.position, b) { failure = "step \(n) now ends in the air" }
    }
    #expect(failure == nil)
}

@Test func aWalkIsStoppedWhenTheDockComesUpAhead() throws {
    var b = Animal(species: .dog, height: 72).brain(dock: nil, x: 640, seed: 0), s = b.stay(.idle, 1)
    for seed in 1...50 as ClosedRange<UInt64> where s.to.x < 845 {          // until it takes the whole way in one go
        b = Animal(species: .dog, height: 72).brain(dock: nil, x: 640, seed: seed)
        b.summon(to: 850)
        s = b.next()
    }
    #expect(s.pose == .walk && s.to.x == 850)
    let now = s.position(at: 0.05)
    let u = b.update(world: PetWorld(screen: screen, dock: docks[3]), now: now), r = try #require(u)
    #expect(r.from == now && stands(r.to, b))
    var jumps = 0
    let f = run(&b, 6) { if $0.pose == .jump { jumps += 1 }; return nil }
    #expect(f == nil)
    #expect(jumps == 2, "it comes all the same, over the Dock")
}

@Test(arguments: Species.allCases, Activity.allCases) func shareOfMotion(_ s: Species, _ activity: Activity) {
    var b = Animal(species: s, height: 72).brain(dock: docks[1], seed: 3)
    b.activity = activity
    var moving = 0.0, total = 0.0, longest = 0.0
    for _ in 0..<20_000 {
        let p = b.next()
        total += p.duration
        if p.from != p.to || p.pose == .special { moving += p.duration }
        if p.pose == .sleep { longest = max(longest, p.duration) }
    }
    let goal = switch activity { case .calm: 0.15; case .normal: 0.30; case .playful: 0.50 }
    #expect(abs(moving / total - goal) < 0.04)
    #expect(longest > 60, "left alone for minutes it sleeps longer")
}

@Test func catsAndDogsWalkAtTheirOwnSpeed() {
    for (species, speed) in [(Species.cat, 55.0), (.dog, 75)] {
        for size in sizes {
            let a = Animal(species: species, height: size)
            var b = a.brain(dock: docks[1], seed: 8), full = 0, walks = 0
            for _ in 0..<5_000 {
                let s = b.next()
                guard s.pose == .walk else { continue }
                walks += 1
                if s.duration >= 1 { full += 1 }
                #expect(s.duration <= 4.001 && abs(abs(s.to.x - s.from.x) / s.duration - speed * a.scale) < 0.01)
            }
            #expect(Double(full) > 0.7 * Double(walks), "short walks only before edges")
        }
    }
}

@Test(arguments: Animal.all) func droppingLandsOnTheGround(_ a: Animal) {
    for reduced in [false, true] {
        var b = a.brain(dock: docks[1], seed: 3)
        b.reduceMotion = reduced
        for p in [CGPoint(x: 700, y: 600), CGPoint(x: 5, y: 40), CGPoint(x: 1511, y: -3), CGPoint(x: 328, y: 300)] {
            let s = b.drop(at: p)
            #expect(s.from == p && stands(s.to, b) && s.fades == reduced)
        }
        let still = b.drop(at: b.place(800))
        #expect(still.from == still.to && still.apex == 0, "nothing to fall from")
    }
}

@Test func wakingEndsANap() {
    var b = Animal(species: .cat, height: 72).brain(dock: nil, seed: 4), naps = 0
    for _ in 0..<3_000 where b.next().pose == .sleep {
        naps += 1
        let s = b.wake()
        #expect(s.pose == .idle && s.from == b.position && s.duration < 5)
        let after = b.next()
        #expect(after.pose != .sleep)
    }
    #expect(naps > 5)
}

/// It makes room for another animal without leaving the ground or the screen, also from the very same place and in a corner.
@Test(arguments: Animal.all) func stepsAside(_ a: Animal) {
    for (i, dock) in docks.enumerated() {
        for x in [0, 400, 756, 1512] as [CGFloat] {
            for away in [-20, 0, 20] as [CGFloat] {
                var b = a.brain(dock: dock, x: x, seed: UInt64(i + 1))
                let from = b.position, s = b.stepAside(from: from.x + away)
                #expect(flaw(s, from: from, b) == nil)
                // Beside the Dock the only way may be past the other one.
                if dock == nil, away != 0, from.x > 200, from.x < 1300 { #expect((s.to.x - from.x) * away < 0) }
            }
        }
    }
}
