import CoreGraphics
import Testing
@testable import PetCore

/// Shares of an hour-long life at that time of day.
private func life(_ hour: Double?, _ s: Species, seed: UInt64) -> (asleep: Double, walks: Double, yawns: Int, stretches: Int) {
    var b = Animal(species: s, height: 72).brain(dock: nil, seed: seed)
    b.hour = hour
    var total = 0.0, asleep = 0.0, walks = 0.0, yawns = 0, stretches = 0
    while total < 40_000 {
        let p = b.next()
        total += p.duration
        switch p.pose { case .sleep: asleep += p.duration; case .walk: walks += p.duration; case .yawn: yawns += 1; case .stretch: stretches += 1; default: break }
    }
    return (asleep / total, walks / total, yawns, stretches)
}

@Test(arguments: Species.allCases) func nightsAreQuietButNotDead(_ s: Species) {
    let day = life(14, s, seed: 5), night = life(2, s, seed: 5), evening = life(21.5, s, seed: 5), morning = life(8, s, seed: 5)
    #expect(night.asleep > day.asleep * 1.4 && night.asleep < 0.97, "\(day) \(night)")
    #expect(night.walks < day.walks && night.walks > 0.005)
    #expect(evening.yawns > day.yawns && evening.asleep > day.asleep * 1.1, "\(day) \(evening)")
    #expect(morning.stretches > day.stretches, "\(day) \(morning)")
}

@Test(arguments: Animal.all, docks.indices) func everyStepOfTheNightIsGood(_ a: Animal, _ i: Int) {
    var b = a.brain(dock: docks[i], x: 40, seed: UInt64(i) + 21), n = 0
    let f = run(&b, 3_000) { _ in n += 1; return nil }
    #expect(f == nil)
    b.hour = 2
    #expect(run(&b, 3_000) == nil)
}

@Test(arguments: Animal.all) func playsWhereItWasTold(_ a: Animal) {
    for seed in 0..<20 as Range<UInt64> {
        var b = a.brain(dock: seed % 2 == 0 ? docks[1] : nil, x: 80 + CGFloat(seed) * 60, seed: seed)
        let goal = b.place(CGFloat(1400 - seed * 60)).x
        b.play(at: goal, rushes: true, then: [.init(.sniff, 1, facing: 0), .init(.greet, 2)])
        #expect(b.isBusy)
        var at = b.position, poses: [PetPose] = []
        for _ in 0..<200 where b.isBusy {
            let s = b.next()
            #expect(flaw(s, from: at, b) == nil)
            at = s.to
            if ![.walk, .jump].contains(s.pose) { poses.append(s.pose); #expect(abs(s.to.x - goal) < 1.5 && (s.pose != .sniff || !s.facingRight)) }
        }
        #expect(poses == [.sniff, .greet])
    }
}

@Test func runsFasterThanItWalksAndACallEndsTheGame() {
    func time(_ rushes: Bool) -> Double {
        var b = Animal(species: .dog, height: 72).brain(dock: nil, x: 200, seed: 4), t = 0.0
        b.play(at: 1200, rushes: rushes)
        while b.isBusy { t += b.next().duration }
        return t
    }
    #expect(time(true) < time(false) * 0.6)
    var b = Animal(species: .cat, height: 72).brain(dock: nil, x: 200, seed: 4)
    b.play(at: 1200)
    b.summon(to: 300)
    while b.isBusy { _ = b.next() }
    #expect(b.position.x < 310)
}

/// Being called is a joy; not for a weak one, and without moving when motion is reduced.
@Test func aCallIsAnsweredWithJoy() {
    func answer(_ f: (inout Brain) -> Void) -> [PetPose] {
        var b = Animal(species: .dog, height: 72).brain(dock: nil, x: 200, seed: 9)
        f(&b); b.summon(to: 260)
        var p: [PetPose] = []
        for _ in 0..<60 where b.isBusy { p.append(b.next().pose) }
        return p
    }
    #expect(Array(answer { _ in }.suffix(2)) == [.greet, .sit])
    #expect(answer { $0.isWeak = true }.last == .weak && !answer { $0.reduceMotion = true }.contains(.greet))
}
