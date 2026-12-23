import CoreGraphics
import Testing
@testable import PetCore

private struct Trouble: Error { var what: String }

/// Steps until the animal eats or drinks; throws if it takes more than `limit`.
private func meal(_ b: inout Brain, limit: Int = 300) throws -> (step: PetStep, after: Int) {
    var at = b.position
    for n in 0..<limit {
        let s = b.next()
        if let f = flaw(s, from: at, b) { throw Trouble(what: f) }
        at = s.to
        if s.pose == .eat || s.pose == .drink { return (s, n) }
        if s.from == s.to { throw Trouble(what: "dawdles: \(s)") }
    }
    throw Trouble(what: "never eats")
}

@Test(arguments: Animal.all, docks.indices) func eatsOnceBesideTheBowl(_ a: Animal, _ i: Int) throws {
    for (weak, reduced) in [(false, false), (true, false), (false, true), (true, true)] {
        for seed in 0..<12 as Range<UInt64> {
            var b = a.brain(dock: docks[i], x: 40 + CGFloat(seed) * 130, seed: seed)
            b.isWeak = weak; b.reduceMotion = reduced
            for _ in 0..<seed { _ = b.next() }
            let bowl = b.bowlSpot()
            #expect(stands(bowl, b) && bowl.y == b.position.y)
            let t: Treat = seed % 2 == 0 ? .food : .water
            b.visit(bowl: bowl, t)
            let m = try meal(&b)
            #expect(m.after <= 20)
            #expect(m.step.pose == (t == .food ? .eat : .drink) && abs(m.step.duration - 3) < 0.5)
            // Only a gap too narrow for two leaves it standing at the bowl itself.
            let d = abs(bowl.x - m.step.to.x)
            if i != 6 || bowl.y > 0 { #expect(abs(d - b.bowlDistance) < 1.5) }
            if d > 0 { #expect(m.step.facingRight == (bowl.x > m.step.to.x)) }
            let again = run(&b, 40) { [.eat, .drink].contains($0.pose) ? "eats again" : nil }
            #expect(again == nil)
        }
    }
}

@Test(arguments: Animal.all) func findsTheBowlAcrossTheDock(_ a: Animal) throws {
    var b = a.brain(dock: nil, x: 100, seed: 2)
    b.visit(bowl: CGPoint(x: 1400, y: 0), .food)
    _ = b.next()
    // The Dock appears on the way, and the bowl is beyond it.
    _ = b.update(world: PetWorld(screen: screen, dock: docks[1]), now: b.position)
    let there = try meal(&b)
    #expect(there.step.to.x > 1300)

    // A weak one cannot climb: it goes as far as it can and eats there.
    var w = a.brain(dock: docks[1], x: 100, seed: 2)
    w.isWeak = true
    w.visit(bowl: CGPoint(x: 700, y: 66), .water)
    let m = try meal(&w)
    #expect(m.step.to.y == 0 && m.step.facingRight)
}

@Test(arguments: Animal.all) func aVisitSurvivesInterruptions(_ a: Animal) throws {
    var b = a.brain(dock: docks[1], x: 100, seed: 6)
    b.visit(bowl: CGPoint(x: 900, y: 66), .food)
    let s = b.next()
    let u = b.update(world: PetWorld(screen: screen, dock: nil), now: s.position(at: 0.4))
    #expect(u == nil, "the floor under its feet is the same")
    _ = b.next()
    let d = b.drop(at: CGPoint(x: 1300, y: 400))
    #expect(d.pose == .fall)
    let m = try meal(&b)
    #expect(abs(abs(m.step.to.x - 900) - b.bowlDistance) < 1.5)
}

@Test func foodAndWaterOneAfterTheOther() throws {
    var b = Animal(species: .dog, height: 72).brain(dock: docks[1], x: 600, seed: 1)
    b.visit(bowl: CGPoint(x: 700, y: 66), .food)
    b.visit(bowl: CGPoint(x: 900, y: 66), .water)
    b.visit(bowl: CGPoint(x: 800, y: 66), .food)            // instead of the first
    let first = try meal(&b), second = try meal(&b)
    #expect(first.step.pose == .eat && abs(abs(first.step.to.x - 800) - 40) < 1.5)
    #expect(second.step.pose == .drink && abs(abs(second.step.to.x - 900) - 40) < 1.5)
}

/// Even when the world never holds still it does not wander for ever.
@Test(arguments: Animal.all) func alwaysGivesUpInTheEnd(_ a: Animal) {
    var rng = Seeded(s: 12)
    var b = a.brain(dock: docks[1], x: 100, seed: 9)
    b.visit(bowl: CGPoint(x: 1400, y: 0), .food)
    var ate = false
    for _ in 0..<400 where !ate {
        let s = b.next()
        ate = s.pose == .eat
        _ = b.drop(at: CGPoint(x: CGFloat.random(in: 0...1000, using: &rng), y: 100))
    }
    #expect(ate)
}

@Test(arguments: Animal.all) func comesWhenCalled(_ a: Animal) {
    for (i, dock) in docks.enumerated() {
        for x in [-100.0, 30, 340, 760, 1185, 1500, 3000] as [CGFloat] {
            for (weak, reduced) in [(false, false), (true, false), (false, true)] {
                var b = a.brain(dock: dock, x: 500, seed: UInt64(i) + 1)
                b.isWeak = weak; b.reduceMotion = reduced
                let level = b.position.y
                b.summon(to: x)
                var steps = 0
                while steps < 300 { steps += 1; if b.next().pose == (weak ? .weak : .sit) { break } }
                #expect(steps < 300)
                if weak { #expect(b.position.y == level) } else { #expect(abs(b.position.x - b.place(x).x) <= 1) }
                if reduced { #expect(steps <= 2) }
            }
        }
    }
}
