import Foundation
import Testing
@testable import PetCore

private let hour = 3600.0
private func survivor(food: Double = 100, water: Double = 100, health: Double = 100) -> Life {
    Life(mode: .survival, vitals: Vitals(food: food, water: water, health: health))
}
private func after(_ hours: Double, _ l: Life) -> Life { var l = l; l.advance(active: hours * hour); return l }
private func near(_ a: Double, _ b: Double, _ e: Double = 1e-6) -> Bool { abs(a - b) < e }
private func same(_ a: Life, _ b: Life, _ e: Double = 1e-6) -> Bool {
    near(a.vitals.food, b.vitals.food, e) && near(a.vitals.water, b.vitals.water, e) && near(a.vitals.health, b.vitals.health, e)
        && a.vitals.isDead == b.vitals.isDead
}

// MARK: The table in 5.4

@Test func suppliesRunOut() {
    #expect(near(after(4, survivor()).vitals.food, 50) && near(after(3, survivor()).vitals.water, 50))
    #expect(after(6, survivor()).vitals.water == 0 && near(after(6, survivor()).vitals.food, 25))
    #expect(after(8, survivor()).vitals.food == 0)
}

@Test func healthFallsFasterWithoutBoth() {
    #expect(near(after(1, survivor(water: 0)).vitals.health, 100 - 100 / 12.0))
    #expect(near(after(3, survivor(food: 0, water: 0)).vitals.health, 50))
    #expect(after(6, survivor(food: 0, water: 0)).isDead && !after(5.99, survivor(food: 0, water: 0)).isDead)
    // Untouched: water runs out at 6 h, food at 8 h. Two hours at one rate, the rest at the other: dead at 13 h.
    #expect(!after(12.99, survivor()).isDead && after(13.01, survivor()).isDead)
    #expect(near(after(8, survivor()).vitals.health, 100 - 200 / 12.0))
}

@Test func healthRecoversOnlyAboveAQuarter() {
    #expect(near(after(1, survivor(health: 10)).vitals.health, 35))
    #expect(after(4, survivor(health: 1)).vitals.health == 100)
    #expect(after(1, survivor(food: 25, health: 40)).vitals.health == 40, "neither better nor worse in between")
    #expect(after(1, survivor(water: 24, health: 40)).vitals.health == 40)
    // Food reaches 25 after 24 minutes and stops the recovery.
    #expect(near(after(1, survivor(food: 30, health: 40)).vitals.health, 50))
}

@Test func servingFillsUpByHalf() {
    var l = survivor(food: 10, water: 70)
    l.serve(.food); l.serve(.water)
    #expect(l.vitals.food == 60 && l.vitals.water == 100)
}

@Test func alertsAndWeakness() {
    #expect(survivor(food: 20, water: 20, health: 25).alerts.isEmpty)
    #expect(survivor(food: 19).alerts == [.hungry] && survivor(water: 19).alerts == [.thirsty])
    #expect(survivor(health: 24).alerts == [.ill] && survivor(health: 24).isWeak && !survivor(health: 25).isWeak)
    let dead = after(20, survivor())
    #expect(dead.alerts == [.died] && dead.isDead && !dead.isWeak)
}

// MARK: Time

@Test func immortalNeverChanges() {
    let l = Life(vitals: Vitals(food: 3, water: 4, health: 5))
    #expect(after(1000, l) == l && l.alerts.isEmpty && !l.isWeak && l.untilNextChange == nil)
    var fed = l; fed.serve(.food)
    #expect(fed == l)
}

@Test func strangeTimesAreHarmless() {
    let l = survivor(food: 50)
    for t in [0, -100, -.infinity, .nan] as [Double] { #expect(after(t, l) == l) }
    #expect(after(.infinity, l).isDead)
}

/// S2: by minutes, by odd bits and at once; never out of range.
@Test func splittingTheTimeChangesNothing() {
    var rng = Seeded(s: 21)
    for _ in 0..<150 {
        let start = survivor(food: .random(in: 0...100, using: &rng), water: .random(in: 0...100, using: &rng), health: .random(in: 1...100, using: &rng))
        let hours = Double.random(in: 0...20, using: &rng)
        var minutes = start, bits = start, left = hours * hour
        for _ in 0..<Int(hours * 60) { minutes.advance(active: 60) }
        minutes.advance(active: hours * hour - Double(Int(hours * 60)) * 60)
        while left > 0 {
            let t = min(left, Double.random(in: 0.01...3000, using: &rng))
            bits.advance(active: t); left -= t
            let v = bits.vitals
            #expect([v.food, v.water, v.health].allSatisfy { (0...100).contains($0) })
        }
        let once = after(hours, start)
        #expect(same(once, minutes) && same(once, bits), "\(start.vitals) after \(hours) h")
    }
}

@Test func theNextChangeIsExact() throws {
    var rng = Seeded(s: 8)
    for _ in 0..<300 {
        var l = survivor(food: .random(in: 0...100, using: &rng), water: .random(in: 0...100, using: &rng), health: .random(in: 1...100, using: &rng))
        var timers = 0
        while let t = l.untilNextChange {
            timers += 1
            try #require(timers < 8, "single timers, not a flurry")
            #expect(t >= 1)
            var before = l
            before.advance(active: t - 1.001)
            if t > 1.001 { #expect(before.alerts == l.alerts && before.isWeak == l.isWeak, "not earlier") }
            var then = l
            then.advance(active: t)
            #expect(then.alerts != l.alerts || then.isWeak != l.isWeak, "but by then")
            l = then
        }
        #expect(l.isDead)
    }
    #expect(near(try #require(survivor().untilNextChange), 0.8 * 6 * hour + 1))
    // Getting well again is a change too.
    #expect(near(try #require(survivor(health: 15).untilNextChange), 0.1 * 4 * hour + 1))
}

/// S4: the owner looks once a minute; whatever was served before, there is a warning long before the end.
@Test func deathIsAnnounced() {
    var rng = Seeded(s: 4)
    for _ in 0..<40 {
        var l = survivor(), warned = 0
        for minute in 0..<(60 * 72) where !l.isDead {
            let now = l.alerts
            l.advance(active: 60)
            if l.isDead { #expect(!now.isEmpty && warned > 60) }
            warned = now.isEmpty ? 0 : warned + 1
            if minute < 60 * 40, Int.random(in: 0..<200, using: &rng) == 0 { l.serve(Bool.random(using: &rng) ? .food : .water) }
        }
        #expect(l.isDead)
    }
}

// MARK: Death and modes

@Test func deadStaysDeadUntilRevived() {
    var l = after(20, survivor())
    let dead = l
    l.serve(.food); l.serve(.water); l.advance(active: 5 * hour)
    #expect(l == dead && l.untilNextChange == nil)
    l.revive()
    #expect(l.vitals == Vitals(food: 60, water: 60, health: 60) && !l.isDead)
    var well = survivor(food: 90)
    well.revive()
    #expect(well.vitals.food == 90, "nothing to revive")
}

@Test func switchingModes() {
    var l = after(5, survivor())
    let values = l.vitals
    l.setMode(.survival)
    #expect(l.vitals == values, "no free refill")
    l.setMode(.immortal)
    l.advance(active: 100 * hour)
    #expect(l.vitals == values, "frozen")
    l.setMode(.survival)
    #expect(l.vitals == Vitals())
    l.advance(active: 100 * hour)
    #expect(l.isDead)
    l.setMode(.immortal)
    #expect(!l.isDead && !l.vitals.isDead && l.vitals.health > 0)
}
