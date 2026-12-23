import AppKit
import PetArt
import PetCore
import Testing
@testable import PetDesktop

@MainActor private func animal(_ s: Species, at place: Double = 0.5) -> PetController {
    let watcher = DockWatcher()
    watcher.pretend(nil)
    let c = PetController(look: Samples.standard(s), height: 72, dock: watcher, mode: .alwaysResting, lookout: Lookout(blind: true), sight: .none)
    c.reduceMotion = false; c.speed = 12; c.sociability = 0
    c.enters(at: place)
    return c
}

@Suite(.serialized) @MainActor struct GameTests {
    @Test(arguments: Species.allCases) func theBallIsPlayedWithAndPutAway(_ s: Species) async {
        let c = animal(s)
        c.show()
        #expect(await wait { c.step?.pose == .idle })
        var nudges = 0
        c.onStep = { if $0.pose == .nudge { nudges += 1 } }
        let home = c.brain.position.x
        c.throwBall()
        #expect(c.game != nil && c.game!.at.x != home)
        #expect(await wait(20) { c.game == nil })
        #expect(nudges == (s == .dog ? 2 : 3))
        if s == .dog { #expect(abs(c.brain.position.x - home) < 2, "brings it back") }
        // It still lies there, also for whatever comes next, but not for ever.
        #expect(c.stage.hasProp("ball"))
        c.throwBall(); #expect(c.game != nil && c.stage.hasProp("ball"))
        c.stopPlay(); #expect(!c.stage.hasProp("ball"))
        c.throwBall()
        #expect(await wait(20) { c.game == nil })
        c.call(); #expect(!c.stage.hasProp("ball"))
    }

    @Test(arguments: Species.allCases) func theTreatIsEatenOnce(_ s: Species) async {
        let c = animal(s)
        c.show()
        #expect(await wait { c.step?.pose == .idle })
        var meals = 0
        c.onStep = { if $0.pose == .eat { meals += 1 } }
        c.giveSnack(); #expect(c.game?.toy == .snack)
        #expect(await wait(20) { c.game == nil })
        #expect(meals == 1)
    }

    @Test func everythingElseEndsTheGame() async {
        for what in [{ $0.call() }, { $0.serve(.food) }, { $0.isDead = true }, { $0.paused = true }, { $0.hide() }, { $0.isWeak = true }] as [(PetController) -> Void] {
            let c = animal(.dog)
            c.show()
            #expect(await wait { c.step?.pose == .idle })
            c.throwBall(); #expect(c.game != nil)
            what(c)
            #expect(c.game == nil && !c.brain.isBusy || c.game == nil)
            c.isDead = false; c.paused = false
        }
        // Nothing is thrown for one that can't come.
        let c = animal(.cat)
        c.throwBall(); #expect(c.game == nil)
        c.show(); c.isDead = true; c.throwBall(); c.giveSnack(); #expect(c.game == nil)
    }

    @Test(arguments: ["sniff", "chase", "nap"], [Species.dog, .rabbit]) func twoPlayAndPart(_ what: String, _ s: Species) async {
        let a = animal(s, at: 0.35), b = animal(.cat, at: 0.6)
        a.others = { [b] }; b.others = { [a] }
        a.speed = 25; b.speed = 25
        a.show(); b.show()
        #expect(await wait { a.step?.pose == .idle && b.step?.pose == .idle })
        var poses: [Set<PetPose>] = [[], []], fastest = 0.0
        a.onStep = { poses[0].insert($0.pose); fastest = max(fastest, abs($0.to.x - $0.from.x) / $0.duration) }
        b.onStep = { poses[1].insert($0.pose) }
        a.meet(what)
        #expect(a.meeting != nil && a.meeting === b.meeting)
        #expect(await wait(20) { a.meeting == nil && b.meeting == nil })
        switch what {
        case "sniff": #expect(poses[0].contains(.sniff) && poses[1].contains(.sniff))
        case "nap": #expect(poses[0].contains(.sleep) && poses[1].contains(.sleep) && abs(a.brain.position.x - b.brain.position.x) < a.width + b.width)
        default: #expect(poses[0].contains(.stalk) && poses[1].contains(.walk) && fastest > 100)
        }
    }

    /// The other one leaves in the middle of it.
    @Test func aFriendWhoLeavesEndsIt() async {
        let a = animal(.dog, at: 0.3)
        var b: PetController? = animal(.cat, at: 0.7)
        a.others = { [weak b] in [b].compactMap { $0 } }
        a.show(); b?.show()
        #expect(await wait { a.step?.pose == .idle && b?.step?.pose == .idle })
        a.meet("sniff"); #expect(a.meeting != nil)
        b?.hide()
        #expect(a.meeting == nil && b?.meeting == nil)
        a.meet("sniff"); #expect(a.meeting == nil)          // nobody there
        b?.show()
        #expect(await wait { b?.step?.pose == .idle })
        a.meet("chase"); #expect(a.meeting != nil)
        b = nil                                             // deleted without a word
        #expect(await wait(20) { a.meeting == nil })
    }

    @Test func theBallFallsAndStaysOnTheGround() {
        let p = Toss.path(from: CGPoint(x: 100, y: 200), to: CGPoint(x: 400, y: 50), seconds: 1.4)
        #expect(p.first == CGPoint(x: 100, y: 200) && abs(p.last!.x - 400) < 0.01 && abs(p.last!.y - 50) < 0.01)
        #expect(p.allSatisfy { $0.y >= 49.99 && $0.y <= 200 && $0.x >= 100 && $0.x <= 400.01 })
        #expect(zip(p, p.dropFirst()).allSatisfy { $1.x >= $0.x && hypot($1.x - $0.x, $1.y - $0.y) < 14 })
        let r = Toss.roll(from: .zero, to: CGPoint(x: -90, y: 0), seconds: 0.8)
        #expect(r.first == .zero && r.last!.x == -90 && r.allSatisfy { $0.y == 0 })
    }
}
