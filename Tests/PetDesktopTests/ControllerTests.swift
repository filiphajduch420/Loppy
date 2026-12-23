import AppKit
import PetArt
import PetCore
import Testing
@testable import PetDesktop

/// The controller with real timers but without windows on the screen.
@MainActor
private func animal(dock: CGRect? = nil) -> PetController {
    let watcher = DockWatcher()
    watcher.pretend(dock)                               // never the real Dock of the Mac the tests run on
    let c = PetController(look: Samples.standard(.rabbit), height: 72, dock: watcher, mode: .alwaysResting,
                          lookout: Lookout(blind: true), sight: .none)
    c.reduceMotion = false                              // whatever the Mac is set to; GitHub's Macs have it on
    return c
}
@MainActor
func wait(_ seconds: Double = 5, until done: () -> Bool) async -> Bool {
    for _ in 0..<Int(seconds * 50) { if done() { return true }; try? await Task.sleep(for: .milliseconds(20)) }
    return done()
}

@Suite(.serialized) @MainActor struct ControllerTests {
    @Test func comesAndGoes() async {
        let c = animal()
        #expect(c.hidden && c.step == nil)
        c.show()
        #expect(!c.hidden && c.step?.pose == .fall && c.clickableBox != nil)
        c.away(.occluded, true)                         // no window on screen: stays an absence of its own
        c.away(.locked, true)
        #expect(c.step == nil && c.clickableBox == nil)
        c.away(.locked, false); #expect(c.step == nil)
        c.away(.occluded, false); #expect(c.step != nil)
        c.hide(); #expect(c.hidden && c.step == nil)
    }

    /// Two animals in the same place: the one that wants to rest goes a bit aside first.
    @Test func doesNotSettleOnTopOfAnother() async {
        let resting = animal(), other = animal()
        resting.enters(at: 0.5); resting.show()
        #expect(await wait { resting.step?.pose == .idle })
        let x = resting.brain.position.x
        other.brainMode = .normal; other.speed = 60
        other.others = { [resting] }
        other.enters(at: 0.5); other.show()
        #expect(other.brain.position.x == x)
        var onTop = 0
        other.onStep = { if $0.from == $0.to, $0.apex == 0, $0.pose != .land, abs($0.to.x - x) < resting.width * 0.7 { onTop += 1 } }
        #expect(await wait { other.stepCount > 15 })
        #expect(onTop == 0)
    }

    @Test func bowlsComeOneByOneAndNeverStay() async {
        let c = animal()
        c.speed = 10
        var meals: [PetPose] = []
        c.onStep = { if $0.pose == .eat || $0.pose == .drink { meals.append($0.pose) } }
        c.serve(.food); #expect(c.servings.out == nil && c.servings.waiting == [.food])       // hidden: waits
        c.show()
        #expect(c.servings.out == .food)
        c.serve(.water); c.serve(.food)
        #expect(c.servings.waiting == [.water, .food])
        for _ in 0..<20 { c.serve(.water) }
        #expect(c.servings.waiting.count == 3)
        // It eats all of them, in this order and long before they would be cleared away.
        #expect(await wait(20) { c.servings.out == nil && c.servings.waiting.isEmpty })
        #expect(meals == [.eat, .drink, .eat, .drink])
    }

    @Test func bowlNobodyComesToGoesAway() async {
        let c = animal()
        c.show()
        #expect(await wait { c.step?.pose == .idle })
        var meals = 0
        c.onStep = { if $0.pose == .eat || $0.pose == .drink { meals += 1 } }
        c.patience = 0.2; c.speed = 0.05                // it would take ages to get there
        c.serve(.food); #expect(c.servings.out == .food)
        #expect(await wait { c.servings.out == nil })
        #expect(meals == 0)
    }

    @Test func bowlSurvivesAnAbsenceAndAPause() async {
        let c = animal(dock: CGRect(x: 300, y: 4, width: 600, height: 60))
        c.patience = 0.3
        c.show()
        c.paused = true
        #expect(await wait { c.step?.pose == .sleep })
        c.serve(.food); #expect(c.servings.out == .food)
        try? await Task.sleep(for: .seconds(0.6))
        #expect(c.servings.out == .food && c.step?.pose == .sleep)                 // stands there until it wakes up
        c.away(.secure, true); c.away(.secure, false)
        #expect(c.servings.out == .food && c.step?.pose == .sleep)
        c.paused = false; #expect(c.step?.pose == .idle)
        #expect(await wait(20) { c.servings.out == nil })
    }

    @Test func deadAnimalLiesStill() async {
        let c = animal()
        c.show(); c.serve(.food)
        c.isDead = true
        #expect(c.servings.out == nil)
        #expect(await wait { c.step?.pose == .dead })
        let steps = c.stepCount
        c.serve(.food); c.call(); c.isWeak = true
        var clicks = 0
        c.onClick = { clicks += 1 }
        c.mouse.down(.zero); c.mouse.up()
        #expect(clicks == 1)
        c.mouse.down(.zero); c.mouse.moved(CGPoint(x: 50, y: 0)); c.mouse.moved(CGPoint(x: 90, y: 0)); c.mouse.up()      // not carried
        try? await Task.sleep(for: .seconds(0.5))
        #expect(c.stepCount == steps && c.servings.out == nil && c.servings.waiting.isEmpty)
        c.isDead = false
        #expect(c.step?.pose == .idle)
    }

    @Test func carriedAndDropped() async {
        let c = animal()
        c.show()                                        // still falling: can be caught in the air
        c.mouse.down(CGPoint(x: 500, y: 300)); c.mouse.moved(CGPoint(x: 502, y: 300))
        #expect(c.step != nil)
        for i in 1...60 { c.mouse.moved(CGPoint(x: 500 + 4 * i, y: 300)) }
        #expect(c.step == nil && abs(c.position.x - 740) < 1 && c.position.y > 200)
        c.mouse.up()
        #expect(c.step?.pose == .fall)
        #expect(await wait { c.position.y == NSScreen.screens.first?.frame.minY ?? 0 })
        // A prompt in the middle of a drag: let go, and the rest of the drag does nothing.
        c.mouse.down(CGPoint(x: 700, y: 30)); c.mouse.moved(CGPoint(x: 700, y: 200))
        #expect(c.step == nil)
        c.away(.secure, true); c.away(.secure, false)
        let at = c.position
        c.mouse.moved(CGPoint(x: 900, y: 500)); c.mouse.up()
        #expect(c.step != nil && c.position == at)
    }

    @Test func pettedAlsoWhenClickedInTheAir() async {
        let c = animal()
        c.show()
        c.mouse.down(.zero); c.mouse.up()
        #expect(c.step?.pose == .fall)
        #expect(await wait { c.step?.pose == .petted })
    }

    @Test func newSizeKeepsStateAndPlace() async {
        let c = animal()
        c.show(); c.paused = true
        #expect(await wait { c.step?.pose == .sleep })
        let x = c.position.x
        for h in stride(from: 50.0, through: 120, by: 10) { c.resize(h) }
        #expect(c.step?.pose == .sleep && c.position.x == x && c.height == 120)
    }

    @Test func dockComesAndGoes() async throws {
        let c = animal(), s = try #require(NSScreen.screens.first?.frame)
        let d = CGRect(x: s.midX - 300, y: s.minY + 4, width: 600, height: 60)
        c.dock.pretend(nil)
        c.show()
        #expect(await wait { c.step?.pose == .idle } && c.position.y == s.minY)
        c.serve(.food)
        c.dock.pretend(d)
        #expect(await wait { c.position.y == d.maxY })                  // jumps on
        c.dock.pretend(nil)
        #expect(await wait { c.position.y == s.minY })                  // does not stay in the air
        // Asleep it is lifted and set down, without waking up or jumping.
        c.paused = true
        #expect(await wait { c.step?.pose == .sleep })
        var poses = Set<PetPose>(), apex: CGFloat = 0
        c.onStep = { poses.insert($0.pose); apex = max(apex, $0.apex) }
        c.dock.pretend(d); #expect(await wait { c.position.y == d.maxY })
        c.dock.pretend(nil); #expect(await wait { c.position.y == s.minY })
        #expect(poses == [.sleep] && apex == 0)
        // Changes while it is away count when it comes back.
        c.paused = false
        c.away(.locked, true); c.dock.pretend(d); c.away(.locked, false)
        #expect(c.position.y == d.maxY)
        // The Dock came while it was carried.
        c.dock.pretend(nil)
        c.mouse.down(.zero); c.mouse.moved(CGPoint(x: s.midX, y: 300)); c.dock.pretend(d); c.mouse.moved(CGPoint(x: s.midX, y: 305))
        for i in 0..<30 { c.mouse.moved(CGPoint(x: s.midX, y: 305 + CGFloat(i))) }
        c.mouse.up()
        #expect(await wait { c.position.y == d.maxY })
    }

    @Test func inFrontOnlyOnTheDockAndWhenCarried() async throws {
        let c = animal(), s = try #require(NSScreen.screens.first?.frame)
        let d = CGRect(x: s.midX - 300, y: s.minY + 4, width: 600, height: 60)
        c.speed = 4
        c.dock.pretend(nil); c.show()
        #expect(!c.stage.isFront && c.step?.pose == .fall)              // not over a window on its way in
        #expect(await wait { c.step?.pose == .idle })
        c.dock.pretend(d); #expect(c.stage.isFront && c.step?.pose == .jump)
        #expect(await wait { c.position.y == d.maxY && c.step?.pose == .idle } && c.stage.isFront)
        c.dock.pretend(nil); #expect(c.stage.isFront && c.step?.pose == .fall)
        #expect(await wait { c.step?.pose == .idle } && !c.stage.isFront)
        c.mouse.down(.zero); c.mouse.moved(CGPoint(x: 700, y: 400)); #expect(c.stage.isFront)
        for _ in 0..<30 { c.mouse.moved(CGPoint(x: 700, y: 400)) }
        c.mouse.up(); #expect(c.stage.isFront && c.step?.pose == .fall)
        #expect(await wait { c.step?.pose == .idle } && !c.stage.isFront)
        c.staysInFront = true; #expect(c.stage.isFront)
        c.staysInFront = false; #expect(!c.stage.isFront)
    }

    @Test func comesOutFromBehindWindows() async throws {
        let c = animal(), s = try #require(NSScreen.screens.first?.frame)
        let d = CGRect(x: s.midX - 300, y: s.minY + 4, width: 600, height: 60)
        c.speed = 10
        c.dock.pretend(nil); c.show()
        #expect(await wait { c.step?.pose == .idle })
        c.away(.buried, true)
        #expect(c.step == nil && c.timer == nil && c.hit.frame != nil)  // the panel feels when the window goes
        c.serve(.food); #expect(c.servings.out == nil && c.servings.waiting == [.food])
        c.dock.pretend(d)                                               // slides out over that window
        #expect(c.absence.isEmpty && c.stage.isFront && c.step?.pose == .jump)
        #expect(await wait { c.position.y == d.maxY })
        c.dock.pretend(nil)
        #expect(await wait { c.servings.out == nil && c.step?.pose == .idle && !c.stage.isFront })
        c.paused = true; c.away(.buried, true); c.dock.pretend(d)       // asleep it is lifted, as anywhere else
        #expect(c.stage.isFront && c.step?.pose == .sleep)
        c.dock.pretend(nil); c.paused = false
        #expect(await wait { c.step?.pose == .idle && !c.stage.isFront })
        // Called: in front until a while after it has arrived.
        c.away(.buried, true); c.call()
        #expect(c.absence.isEmpty && c.stage.isFront)
        #expect(await wait(12) { !c.stage.isFront } && c.outingTimer == nil)
    }

    /// The slider sends many sizes: the step goes on, and the animal is drawn once at the end.
    @Test func sizeSliderDoesNotStartTheStepAgain() async {
        let c = animal()
        c.show()
        #expect(await wait { c.step?.pose == .idle })
        let steps = c.stepCount, step = c.step
        for h in stride(from: 72.0, through: 110, by: 2) { c.resize(h) }
        #expect(c.stepCount == steps && c.redrawTimer != nil && c.pet.root.transform.m11 > 1.5)
        #expect(c.hit.frame == c.box(c.position, right: true))
        #expect(await wait(1) { c.redrawTimer == nil })
        #expect(c.stepCount == steps && c.step == step && c.pet.root.transform.m11 == 1 && c.brain.half > 40)
    }
}
