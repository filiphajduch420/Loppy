import CoreGraphics
import Testing
@testable import PetDesktop

private let main = CGRect(x: 0, y: 0, width: 1512, height: 982)
private let right = CGRect(x: 1512, y: 200, width: 1920, height: 1080)
private let away = CGPoint(x: 700, y: 600)
private let shown = DockPrefs(tile: 34), hiding = DockPrefs(autohides: true, tile: 34)
private let out = CGRect(x: 500, y: 4, width: 512, height: 50)

private extension CGRect { func up(_ d: CGFloat) -> CGRect { offsetBy(dx: 0, dy: d) } }
private extension DockTrack {
    mutating func see(_ raw: CGRect?, _ p: DockPrefs, _ screens: [CGRect] = [main, right], cursor: CGPoint = away) -> CGRect? {
        read(raw, prefs: p, screens: screens, cursor: cursor); return frame
    }
}

@Test func quartzAndCocoaCoordinates() {
    #expect(DockTrack.flip(CGRect(x: 500, y: 928, width: 512, height: 50), mainHeight: 982) == out)
    // A higher display to the right of the main one reaches above it: negative Quartz coordinates.
    #expect(DockTrack.flip(CGRect(x: 1512, y: -298, width: 1920, height: 1080), mainHeight: 982) == right)
}

@Test func dockAtTheBottom() {
    var t = DockTrack()
    check(t.see(out, shown) == nil && t.unsettled)           // could be moving: look again
    check(t.see(out, shown) == out && !t.unsettled)
    #expect(t.screen == main)
    // It grows when an app starts; taken over once it has stopped.
    let wide = CGRect(x: 480, y: 4, width: 552, height: 50), mid = CGRect(x: 490, y: 4, width: 532, height: 50)
    check(t.see(mid, shown) == out && t.unsettled)
    check(t.see(wide, shown) == out && t.unsettled)
    check(t.see(wide, shown) == wide)
    check(t.see(nil, shown) == nil)                          // the Dock restarts
}

@Test(arguments: [(DockPrefs.Edge.left, CGRect(x: 4, y: 240, width: 50, height: 500)),
                  (.right, CGRect(x: 1458, y: 240, width: 50, height: 500)),
                  (.left, CGRect(x: 4, y: 460, width: 50, height: 40))])
func dockAtTheSide(edge: DockPrefs.Edge, raw: CGRect) {
    var t = DockTrack()
    for _ in 0..<3 { check(t.see(raw, DockPrefs(edge: edge)) == nil) }
    #expect(t.screen == main)
    // Moved from the bottom to the side.
    t = DockTrack()
    _ = t.see(out, shown); _ = t.see(out, shown)
    check(t.see(raw, DockPrefs(edge: edge)) == nil)
}

@Test func dockOnTheSecondDisplay() {
    let there = CGRect(x: 2200, y: 204, width: 512, height: 50)
    var t = DockTrack()
    _ = t.see(out, shown); _ = t.see(out, shown)
    _ = t.see(there, shown)
    #expect(t.frame == nil && t.screen == right)               // never a Dock of one screen with the other screen
    check(t.see(there, shown) == there)
    t.keep(only: [main, right]); #expect(t.frame == there)
    t.keep(only: [main]); #expect(t.frame == nil && t.screen == nil)
    // Hidden below the edge of that display.
    #expect(DockTrack.screen(of: there.up(-52), edge: .bottom, in: [main, right]) == right)
    #expect(DockTrack.screen(of: CGRect(x: 5000, y: 0, width: 500, height: 50), edge: .bottom, in: [main, right]) == nil)
}

@Test func hidingDock() {
    var t = DockTrack()
    check(t.see(out.up(-54), hiding) == nil && !t.unsettled)
    // The first time it slides out its place is unknown: wait until it stands.
    check(t.see(out.up(-30), hiding) == nil && t.unsettled)
    check(t.see(out.up(-6), hiding) == nil && t.unsettled)
    check(t.see(out, hiding) == nil)
    check(t.see(out, hiding) == out)
    // The first sign of leaving counts as gone.
    check(t.see(out.up(-3), hiding) == nil && t.unsettled)
    check(t.see(out.up(-54), hiding) == nil && !t.unsettled)
    // From now on the first sign of coming counts as there, at the known height.
    check(t.see(out.up(-30), hiding) == out)
    check(t.see(out.up(-5), hiding) == out)
    check(t.see(out, hiding) == out)
    // Turned round half way.
    check(t.see(out.up(-20), hiding) == nil)
    check(t.see(out.up(-8), hiding) == out)
    t.forget(); #expect(t.frame == nil)
}

@Test func magnifiedDockKeepsItsHeight() {
    var p = shown; p.magnifies = true
    var t = DockTrack()
    _ = t.see(out, p); _ = t.see(out, p)
    let big = CGRect(x: 450, y: 4, width: 612, height: 96), over = CGPoint(x: 700, y: 40)
    for _ in 0..<3 { check(t.see(big, p, cursor: over) == out) }
    check(t.see(out, p) == out)
}

// MARK: Without Accessibility

private func info(_ f: CGRect, left: CGFloat = 0, bottom: CGFloat = 0, right: CGFloat = 0) -> ScreenInfo {
    ScreenInfo(frame: f, visible: CGRect(x: f.minX + left, y: f.minY + bottom, width: f.width - left - right, height: f.height - bottom - 33))
}
private let few = DockTrack.Contents(pinned: 8, others: 2)

@Test func estimates() throws {
    let a = DockTrack.estimate(few, prefs: shown, screens: [info(main, bottom: 54), info(right)], out: nil)
    let f = try #require(a.frame)
    #expect(a.screen == main && f.maxY == 54 && f.midX == main.midX && f.width > 400 && f.width < 520)
    let b = DockTrack.estimate(few, prefs: shown, screens: [info(main), info(right, bottom: 54)], out: nil)
    #expect(b.screen == right && b.frame?.maxY == 254 && b.frame?.midX == right.midX)
    // Never wider than the screen.
    let many = DockTrack.estimate(.init(pinned: 90, others: 9), prefs: shown, screens: [info(main, bottom: 54)], out: nil)
    #expect(many.frame.map { main.contains($0) } == true)
    // At the side: nothing to stand on, but the screen is known.
    let l = DockTrack.estimate(few, prefs: DockPrefs(edge: .left), screens: [info(main), info(right, left: 60)], out: nil)
    #expect(l.frame == nil && l.screen == right)
    let r = DockTrack.estimate(few, prefs: DockPrefs(edge: .right), screens: [info(main, right: 60)], out: nil)
    #expect(r.frame == nil && r.screen == main)
    // Hiding: only while it is out, on the screen it is out on.
    #expect(DockTrack.estimate(few, prefs: hiding, screens: [info(main)], out: nil).frame == nil)
    #expect(DockTrack.estimate(few, prefs: hiding, screens: [info(main), info(right)], out: right).frame?.maxY == 254)
}

@Test func looksOftenOnlyWhenSomethingHappens() {
    let s = [main, right]
    #expect(!DockTrack.near(away, frame: nil, screens: s))
    #expect(DockTrack.near(CGPoint(x: 700, y: 0), frame: nil, screens: s))
    #expect(DockTrack.near(CGPoint(x: 2000, y: 202), frame: nil, screens: s))
    #expect(DockTrack.near(CGPoint(x: 700, y: 60), frame: out, screens: s))
    #expect(!DockTrack.near(CGPoint(x: 100, y: 0), frame: out, screens: s))
    func pause(_ near: Bool, _ isOut: Bool, _ since: Double) -> Double {
        DockTrack.pause(autohides: true, unsettled: false, near: near, out: isOut, since: since)
    }
    #expect(pause(true, false, 0.1) < 0.1 && pause(false, true, 0.1) < 0.1)
    #expect(pause(true, false, 60) >= 0.3 && pause(true, true, 0.1) >= 0.3 && pause(false, false, 0) >= 0.3)
    // Nobody near the edge: once a second is enough.
    #expect(DockTrack.far(away, screens: s) && !DockTrack.far(CGPoint(x: 700, y: 200), screens: s) && DockTrack.far(CGPoint(x: 2000, y: 900), screens: s))
    #expect(DockTrack.pause(autohides: true, unsettled: false, near: false, far: true, out: false, since: 60) == 1)
    #expect(DockTrack.pause(autohides: true, unsettled: false, near: false, far: true, out: true, since: 60) == 0.3)
    #expect(DockTrack.pause(autohides: true, unsettled: false, near: false, far: true, out: true, since: 0.1) == 0.08)
    #expect(DockTrack.pause(autohides: false, unsettled: false, near: false, out: true, since: 0) == 3)
}

@Test func doesNotBelieveInADockThatNeverHides() {
    #expect(DockTrack.believable(now: 100, listedSince: 99, lastNear: -100))          // called with the keyboard
    #expect(DockTrack.believable(now: 100, listedSince: 10, lastNear: 98))            // the cursor just left
    #expect(!DockTrack.believable(now: 100, listedSince: 10, lastNear: 20))
}
