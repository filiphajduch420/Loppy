import AppKit
import PetArt
import PetCore
import Testing
@testable import PetDesktop

private let main = CGRect(x: 0, y: 0, width: 1512, height: 982), right = CGRect(x: 1512, y: 200, width: 1920, height: 1080)
private let small = CGRect(x: 0, y: 0, width: 1024, height: 665), left = CGRect(x: -1080, y: -300, width: 1080, height: 1920)

/// A Mac with displays and a Dock of our choice; the readings go the same way as the real ones.
@MainActor
private final class Desk {
    var screens: [CGRect]
    var dock: CGRect?
    private(set) var watcher: DockWatcher!
    private(set) var c: PetController!
    var poses: [PetPose] = []

    init(_ s: [CGRect], dock d: CGRect?, mode: PetBrain<SystemRandomNumberGenerator>.Mode = .alwaysResting) {
        screens = s; dock = d
        watcher = DockWatcher(screens: { [unowned self] in screens.map { ScreenInfo(frame: $0, visible: $0) } }, read: { [unowned self] _, done in
            let raw = dock
            DispatchQueue.main.async { MainActor.assumeIsolated { done(.exact(raw), DockPrefs()) } }
        })
        c = PetController(look: Samples.standard(.rabbit), height: 72, dock: watcher, mode: mode, lookout: Lookout(blind: true), sight: .none)
        c.reduceMotion = false
        c.onStep = { [unowned self] in poses.append($0.pose) }
    }
    static func dock(on s: CGRect) -> CGRect { CGRect(x: s.midX - 300, y: s.minY + 4, width: 600, height: 60) }
}

/// What must hold after every single event. nil when all is well.
@MainActor
private func flaw(_ c: PetController) -> String? {
    if !c.absence.isEmpty {
        let quiet = c.step == nil && c.timer == nil && c.follower == nil && c.bowlTimer == nil && c.outingTimer == nil && c.redrawTimer == nil
        return quiet && c.carried == nil && (c.hit.frame != nil) == (c.absence == .buried) ? nil : "away but alive"
    }
    if c.stage.window.frame.minX != c.screen.minX || c.stage.window.frame.width != c.screen.width { return "window \(c.stage.window.frame)" }
    if c.brain.world.screen != c.screen || c.brain.world.dock != c.dock.frame { return "old world" }
    if let b = c.bowl, b.at != c.brain.place(b.at.x) { return "bowl in the air \(b.at)" }
    if let p = c.carried {
        if c.step != nil || c.timer != nil { return "carried and stepping" }
        return c.screen.contains(p) ? nil : "carried outside \(p)"
    }
    guard let s = c.step else { return "no step" }
    let onDock = Layering.isOn(c.brain.world.dock, s.to)
    if (onDock || c.staysInFront) && !c.stage.isFront { return "behind the windows on \(onDock ? "the Dock" : "demand")" }
    if c.timer?.isValid != true, !(c.isStill && [.sleep, .dead].contains(s.pose)) { return "stuck in \(s)" }
    if s.from == s.to, s.apex == 0, c.hit.frame != c.box(s.to, right: s.facingRight) { return "panel elsewhere" }
    if s.to != c.brain.position || c.brain.place(s.to.x) != s.to { return "in the air \(s)" }
    if !c.screen.insetBy(dx: -1, dy: -1).contains(s.to) { return "outside \(s)" }
    let l = c.pet.root.position, o = c.stage.window.frame.origin
    return abs(l.x + o.x - s.to.x) < 0.01 && abs(l.y + o.y - s.to.y) < 0.01 ? nil : "layers elsewhere"
}

enum Doing: CaseIterable { case resting, moving, carried, eating, paused, dead }

@Suite @MainActor struct DisplayTests {
    /// An animal on the Dock of the last display, busy with something.
    private func start(_ d: Doing, _ screens: [CGRect]) async -> Desk {
        let home = screens.last!, k = Desk(screens, dock: Desk.dock(on: home), mode: d == .moving ? .alwaysMoving : .alwaysResting)
        let c = k.c!
        c.speed = 8
        c.show()
        #expect(await wait { k.watcher.frame != nil && c.screen == home && c.step?.pose == (d == .moving ? .walk : .idle) })
        switch d {
        case .resting, .moving: break
        case .carried:
            c.mouse.down(.zero)
            for i in 0..<40 { c.mouse.moved(CGPoint(x: home.maxX - 60, y: home.maxY - 100 + CGFloat(i))) }
            #expect(c.carried != nil)
        case .eating: c.serve(.food); #expect(await wait { c.step?.pose == .eat })
        case .paused: c.paused = true
        case .dead: c.isDead = true
        }
        #expect(flaw(c) == nil)
        return k
    }

    /// Goes on with what it did, on `screen`.
    private func goesOn(_ d: Doing, _ k: Desk, on screen: CGRect, _ l: SourceLocation = #_sourceLocation) async {
        let c = k.c!
        #expect(flaw(c) == nil, sourceLocation: l)
        #expect(c.screen == screen && screen.insetBy(dx: -1, dy: -1).contains(c.position), sourceLocation: l)
        if d == .carried {
            #expect(c.carried != nil, sourceLocation: l)
            c.mouse.moved(CGPoint(x: 9000, y: -9000)); #expect(flaw(c) == nil, sourceLocation: l)
            c.mouse.up()
        }
        #expect(await wait { k.watcher.frame == k.dock }, sourceLocation: l)
        #expect(flaw(c) == nil, sourceLocation: l)
        let steps = c.stepCount
        switch d {
        case .paused: #expect(c.step?.pose == .sleep, sourceLocation: l)
        case .dead: #expect(c.step?.pose == .dead, sourceLocation: l)
        case .eating: #expect(await wait(10) { c.servings.out == nil }, sourceLocation: l); #expect(k.poses.contains(.eat), sourceLocation: l)
        default: #expect(await wait { c.stepCount > steps }, sourceLocation: l)
        }
        #expect(flaw(c) == nil && c.stage.window.frame.contains(c.position), sourceLocation: l)
    }

    @Test(arguments: Doing.allCases) func displayDisconnected(_ d: Doing) async {
        let k = await start(d, [main, right])
        k.screens = [main]; k.dock = Desk.dock(on: main)
        k.c.screensChanged()
        await goesOn(d, k, on: main)
    }

    @Test(arguments: Doing.allCases) func resolutionChanged(_ d: Doing) async {
        let k = await start(d, [main])
        for s in [small, main] {
            if d == .carried, k.c.carried == nil { k.c.mouse.down(.zero); k.c.mouse.moved(CGPoint(x: 900, y: 600)) }
            k.screens = [s]; k.dock = Desk.dock(on: s)
            k.c.screensChanged()
            await goesOn(d, k, on: s)
        }
    }

    @Test(arguments: Doing.allCases) func dockMovesToAnotherDisplay(_ d: Doing) async {
        let k = await start(d, [main, right])
        k.dock = Desk.dock(on: main)
        k.watcher.ask()                                 // its next regular look
        #expect(await wait { k.c.screen == main })
        await goesOn(d, k, on: main)
    }

    @Test(arguments: Doing.allCases) func allDisplaysGoneAndBack(_ d: Doing) async {
        let k = await start(d, [main])
        k.screens = []
        k.c.screensChanged(); k.watcher.ask()
        #expect(flaw(k.c) == nil && k.c.screen == main && k.watcher.frame == k.dock)        // nothing happens yet
        try? await Task.sleep(for: .milliseconds(200))
        #expect(flaw(k.c) == nil)
        k.screens = [left]; k.dock = Desk.dock(on: left)                // another one than before
        k.c.screensChanged()
        await goesOn(d, k, on: left)
    }

    /// The same spot is still good, but the window begins somewhere else now.
    @Test func screenGrowsToTheLeft() async {
        let k = await start(.resting, [main])
        k.dock = nil; k.watcher.ask()
        #expect(await wait { k.watcher.frame == nil && k.c.step?.pose == .idle && k.c.position.y == 0 })
        let x = k.c.position.x
        k.screens = [CGRect(x: -500, y: 0, width: 2012, height: 982)]
        k.c.screensChanged()
        #expect(flaw(k.c) == nil && k.c.position == CGPoint(x: x, y: 0))
    }

    /// The displays change while nobody is there; it comes back to the right one.
    @Test func changedWhileAway() async {
        let k = await start(.resting, [main, right])
        k.c.away(.locked, true); #expect(flaw(k.c) == nil)
        k.screens = [small]; k.dock = Desk.dock(on: small); k.c.screensChanged()
        #expect(flaw(k.c) == nil)
        k.c.away(.locked, false)
        await goesOn(.resting, k, on: small)
    }

    // MARK: Anything in any order

    /// SplitMix64.
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func roll(_ n: Int) -> Int { Int.random(in: 0..<n, using: &self) }
    }

    @Test(arguments: 1...8) func anythingInAnyOrder(_ seed: UInt64) async {
        var r = Dice(state: seed)
        let k = Desk([main], dock: nil, mode: .normal), c = k.c!
        c.speed = 40; c.patience = 0.5
        let reasons: [Absence] = [.user, .locked, .displayOff, .sleeping, .session, .occluded, .secure, .covered, .buried]
        var log: [String] = []
        c.show()
        for i in 0..<600 {
            let s = c.screen, what = r.roll(25)
            log.append("\(what)")
            switch what {
            case 0, 1: let a = reasons[r.roll(reasons.count)], on = r.roll(3) == 0; log.append("\(a.names) \(on)"); c.away(a, on)
            case 2: for a in reasons { c.away(a, false) }
            case 3: c.serve(.food)
            case 4: c.serve(.water)
            case 5: c.call()
            case 6: c.paused.toggle()
            case 7: if r.roll(3) == 0 { c.isDead.toggle() }
            case 8: c.isWeak.toggle()
            case 9: c.reduceMotion = r.roll(3) == 0
            case 10: c.resize(CGFloat(48 + r.roll(72)))
            case 11: c.update(look: Samples.standard(Species.allCases[r.roll(3)]))
            case 12: c.show(name: r.roll(2) == 0 ? nil : "Micka \(r.roll(9))")
            case 13, 14:
                c.dock.pretend(r.roll(3) == 0 ? nil : CGRect(x: s.minX + CGFloat(r.roll(600)), y: s.minY + 4, width: CGFloat(80 + r.roll(900)),
                                                             height: CGFloat(40 + r.roll(50))))
            case 15: k.screens = [[main], [right, main], [left], [small], []][r.roll(5)]; c.screensChanged()
            case 16, 17: c.mouse.down(.zero)
            case 18: c.mouse.moved(CGPoint(x: r.roll(3000), y: r.roll(1000)))
            case 19, 20: c.mouse.up()
            case 21: c.mouse.down(.zero); c.mouse.up()
            case 22: c.staysInFront.toggle()
            default: try? await Task.sleep(for: .milliseconds(r.roll(40)))
            }
            if let f = flaw(c) { Issue.record("seed \(seed), \(i): \(f) after \(log.suffix(8))"); return }
        }
        c.mouse.up()
        for a in reasons { c.away(a, false) }
        c.isDead = false; c.paused = false; c.reduceMotion = false
        let steps = c.stepCount
        #expect(await wait { c.servings.out == nil && c.servings.waiting.isEmpty && c.stepCount > steps })
        #expect(flaw(c) == nil)
    }
}
