import CoreGraphics
import Testing
@testable import PetDesktop

private let safari: pid_t = 100, agent: pid_t = 200
private func window(_ id: Int, _ pid: pid_t, _ w: CGFloat, _ h: CGFloat, layer: Int = 0) -> WindowInfo {
    WindowInfo(id: id, pid: pid, layer: layer, frame: CGRect(x: 0, y: 0, width: w, height: h))
}
private extension WindowInfo { func moved(to p: pid_t) -> WindowInfo { var w = self; w.pid = p; return w } }
private let page = window(1, safari, 1400, 900)
private extension SecureWatch {
    mutating func at(_ t: Double, awake: Bool = false, front: pid_t = safari, _ list: [WindowInfo]) -> Bool {
        look(list, isOwner: { $0 == agent }, front: front, awake: awake, at: t)
    }
}

@Test func passwordPrompts() {
    var w = SecureWatch()
    check(!w.at(0, [page]))
    check(w.at(1, [window(2, agent, 260, 300, layer: 1000), page]))
    check(w.at(2, [window(2, agent, 260, 300), page]))
    check(!w.at(3, [page]))
    check(!w.at(4, [window(3, agent, 1, 1), window(4, agent, 300, 300, layer: -5), page]))      // helpers nobody sees
}

@Test func applePaySheet() {
    var w = SecureWatch()
    check(!w.at(0, [page]))
    check(w.at(1, awake: true, [page]))                                       // the service woke up, the sheet follows
    check(w.at(1.7, awake: true, [sheet, page]))
    check(w.at(60, awake: true, [sheet, page]))                               // as long as it is open
    check(!w.at(61, awake: true, [page]))                                     // closed, though the service is still awake
    check(w.at(70, awake: true, [window(10, safari, 460, 520), page]))        // a second one, without a new wake-up
    check(!w.at(80, awake: true, [page, window(11, safari, 1300, 950)]))      // an ordinary new window
}

private let notes: pid_t = 300
private let sheet = window(9, safari, 460, 520), note = window(20, notes, 600, 500)

/// The service stays awake for minutes after a payment. Switching to an app with a small window is no payment.
@Test func smallWindowOfAnotherApp() {
    var w = SecureWatch()
    _ = w.at(0, [page]); _ = w.at(1, awake: true, [page])
    check(!w.at(5, awake: true, [page]))
    for t in stride(from: 30.0, to: 40, by: 0.5) { check(!w.at(t, awake: true, front: notes, [note, page])) }
}

/// Taken for a sheet by mistake: a new small window of the front app itself. It ends some time after the service does.
@Test func mistakeEnds() {
    var w = SecureWatch()
    _ = w.at(0, [page]); _ = w.at(1, awake: true, [page]); _ = w.at(30, awake: true, [page])
    check(w.at(31, awake: true, [note.moved(to: safari), page]))
    check(w.at(60, [note.moved(to: safari), page]))
    check(!w.at(31 + SecureWatch.idleLimit, [note.moved(to: safari), page]))
    check(!w.at(3600, [note.moved(to: safari), page]))
}

@Test func slowSheet() {
    var w = SecureWatch()
    _ = w.at(0, [page]); _ = w.at(1, awake: true, [page])
    check(!w.at(4, awake: true, [page]))
    check(w.at(8, awake: true, [sheet, page]))
    // The owner came from another app and paid at once: the app was not in front at the last look.
    var v = SecureWatch()
    _ = v.at(0, front: notes, [page]); _ = v.at(1, awake: true, front: notes, [page])
    check(v.at(8, awake: true, [sheet, page]))
    // Long after the wake-up, but Safari was in front when the click was made.
    var u = SecureWatch()
    _ = u.at(0, front: notes, [page]); _ = u.at(1, awake: true, front: notes, [page]); _ = u.at(200, awake: true, front: notes, [page])
    _ = u.at(201, awake: true, [page])
    check(u.at(201.6, awake: true, [sheet, page]))
}

@Test func sheetOpensBehindAnotherApp() {
    var w = SecureWatch()
    _ = w.at(0, [page]); _ = w.at(1, awake: true, [page]); _ = w.at(100, awake: true, [page])
    _ = w.at(100.3, awake: true, front: notes, [page])                          // clicked, then switched away
    check(w.at(100.8, awake: true, front: notes, [page, sheet]))
    check(w.at(160, awake: true, [sheet, page]))
}

@Test func sheetOpenForLong() {
    var w = SecureWatch()
    _ = w.at(0, [page]); _ = w.at(1, awake: true, [page])
    for t in stride(from: 1.5, to: 3600, by: 0.5) { check(w.at(t, awake: true, [sheet, page])) }
    // Left alone in another Space until the service slept, then the owner comes back to it.
    check(!w.at(3601, awake: true, front: notes, [note]))
    check(!w.at(4000, front: notes, [note]))
    check(w.at(4001, awake: true, [sheet, page]))
    check(w.at(4010, awake: true, [sheet, page]))
}

/// The Mac was locked, or the animal hidden, while the sheet opened.
@Test func sheetAlreadyOpenAtTheFirstLook() {
    var w = SecureWatch()
    check(w.at(0, awake: true, [sheet, page])); check(w.at(5, awake: true, [sheet, page]))
    w.rest()
    check(w.at(50, awake: true, [sheet, page])); check(w.at(60, awake: true, [sheet, page]))
    let other = window(10, safari, 460, 520)
    w.rest()
    check(w.at(100, awake: true, [other, page])); check(w.at(110, awake: true, [other, page]))
}

/// Unlocked or shown again while the service is awake: that is no wake-up, so the animal does not vanish once more.
@Test func alreadyAwakeAtTheFirstLook() {
    var w = SecureWatch()
    _ = w.at(0, [page, note]); _ = w.at(1, awake: true, [page, note]); check(!w.at(5, awake: true, [page, note]))
    w.rest()
    check(!w.at(20, awake: true, [page, note])); check(!w.at(20.5, awake: true, [page, note]))
    w.rest()
    check(!w.at(40, awake: true, front: notes, [note, page]))                  // a small window, but it was there before
    check(w.at(41, awake: true, front: notes, [note, page, window(30, notes, 400, 300)]))
}

@Test func wakeUpWithoutSheet() {
    var w = SecureWatch()
    _ = w.at(0, [page])
    check(w.at(1, awake: true, [page]))
    check(!w.at(3, awake: true, [page]))
    check(!w.at(4, [page, window(12, safari, 300, 300)]))
}

@Test func appsOverTheWholeScreen() {
    let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    func covered(_ w: WindowInfo, front: pid_t? = safari) -> Bool { WindowList.covered(screen, by: front, in: [w]) }
    #expect(covered(window(1, safari, 1512, 982)))
    #expect(!covered(window(1, safari, 1512, 949)))                             // maximised below the menu bar
    #expect(!covered(window(1, agent, 1512, 982)))                              // a helper's invisible window
    #expect(!covered(window(1, safari, 1512, 982, layer: -1000)))               // the desktop
    #expect(!covered(window(1, safari, 1512, 982), front: nil))
    // Menu bar and Dock both hide: any maximised window is as large as the screen, only a higher one means full screen.
    #expect(!WindowList.covered(screen, filled: true, by: safari, in: [window(1, safari, 1512, 982)]))
    #expect(WindowList.covered(screen, filled: true, by: safari, in: [window(1, safari, 1512, 982, layer: 3)]))
}

@Test func absencesOverlap() {
    var a = Absence.user
    check(a.set(.user, false) && a.isEmpty && a.needsLookout)
    check(a.set(.occluded, true) && a.set(.locked, true))
    check(a.set(.locked, false) && a == .occluded)                            // unlocked, but a film is still in front
    #expect(!a.takesWindowsAway)
    check(a.set(.occluded, false) && a.isEmpty)
    // Behind windows: the Dock is still watched, until there is another reason.
    check(a.set(.buried, true) && a.needsDock && a.needsLookout && !a.takesWindowsAway)
    check(a.set(.locked, true) && !a.needsDock && a == .locked && a.set(.locked, false) && a.isEmpty)
    check(a.set(.buried, true) && a.set(.secure, true) && a == .secure && a.set(.secure, false) && a.isEmpty)
    check(!a.set(.occluded, false))
    // Seen in the window list, then nobody looks any more: it must not stay for ever.
    check(a.set(.secure, true) && a.takesWindowsAway && a.needsLookout)
    check(a.set(.user, true) && a == .user)
    check(a.set(.user, false) && a.isEmpty)
    check(a.set(.occluded, true) && a.set(.user, true) && a == .user)         // a window that is away is not covered
    check(a.set(.locked, true) && a.set(.displayOff, true) && a.set([.locked, .sleeping, .displayOff], false) && a == .user)
}

@Test @MainActor func carriedAnimalStaysOnScreen() {
    let s = CGRect(x: 1512, y: 200, width: 1920, height: 1080)
    for mouse in [CGPoint(x: -500, y: -500), CGPoint(x: 9000, y: 9000), CGPoint(x: 1512, y: 1280), CGPoint(x: 3432, y: 200)] {
        var grab = CGPoint(x: 10, y: -20)
        for _ in 0..<50 {
            let p = Carry.feet(mouse: mouse, grab: &grab, hold: 40, half: 28, height: 72, screen: s)
            #expect(p.x >= s.minX + 28 && p.x <= s.maxX - 28 && p.y >= s.minY && p.y + 72 < s.maxY)
        }
    }
    // Taken over where it was grabbed, then it slides into the hand.
    var grab = CGPoint(x: 20, y: -10), last = CGPoint(x: 2020, y: 590)
    for _ in 0..<40 {
        let p = Carry.feet(mouse: CGPoint(x: 2000, y: 600), grab: &grab, hold: 40, half: 28, height: 72, screen: s)
        #expect(hypot(p.x - last.x, p.y - last.y) < 8)
        last = p
    }
    #expect(hypot(last.x - 2000, last.y - 560) < 1)
}
