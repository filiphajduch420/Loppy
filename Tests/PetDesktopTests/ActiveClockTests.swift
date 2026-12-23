import AppKit
import Testing
@testable import PetDesktop

@MainActor
private final class Bench {
    var time = 1000.0, total = 0.0, reports = 0, locked = false
    let workspace = NotificationCenter(), distributed = NotificationCenter()
    lazy var clock: ActiveClock = {
        let c = ActiveClock(now: { [unowned self] in MainActor.assumeIsolated { time } }, workspace: workspace, distributed: distributed,
                            isLocked: { [unowned self] in MainActor.assumeIsolated { locked } })
        c.onTime = { [unowned self] in total += $0; reports += 1 }
        return c
    }()
    func sleep() { workspace.post(name: NSWorkspace.willSleepNotification, object: nil) }
    func wake() { workspace.post(name: NSWorkspace.didWakeNotification, object: nil) }
    func lock() { distributed.post(name: Session.locked, object: nil) }
    func unlock() { distributed.post(name: Session.unlocked, object: nil) }
}

@Test @MainActor func countsAndReports() {
    let b = Bench()
    b.time += 500; b.clock.flush(); #expect(b.total == 0)              // not started
    b.clock.start(); b.clock.start()
    b.time += 60; b.clock.flush(); #expect(b.total == 60)
    b.clock.flush(); #expect(b.reports == 1)                           // nothing new
    b.time += 5; b.lock(); #expect(b.total == 65)                      // at once
    b.time += 100; b.clock.flush(); b.unlock(); #expect(b.total == 65)
    b.time += 7; b.clock.paused = true; #expect(b.total == 72)
    b.time += 100; b.clock.paused = false
    b.time += 1; b.clock.flush(); #expect(b.total == 73)
}

/// S1. Even with a clock that runs during sleep, and in whatever order lock and sleep come and go.
@Test @MainActor func threeDaysAsleep() {
    let b = Bench(), days = 72.0 * 3600
    b.clock.start()
    b.time += 10; b.sleep(); b.time += days; b.wake()
    #expect(b.total == 10 && b.clock.isCounting)
    b.lock(); b.sleep(); b.time += days; b.wake(); #expect(!b.clock.isCounting)
    b.time += 50; b.unlock(); #expect(b.total == 10 && b.clock.isCounting)
    b.clock.paused = true; b.lock(); b.unlock(); b.time += days; b.sleep(); b.clock.paused = false; b.time += days
    b.clock.flush(); #expect(b.total == 10 && !b.clock.isCounting)
    b.wake(); b.time += 3; b.clock.flush(); #expect(b.total == 13)
}

@Test @MainActor func startedWhileLocked() {
    let b = Bench()
    b.locked = true; b.clock.start(); b.time += 100; b.clock.flush()
    #expect(b.total == 0)
    b.unlock(); b.time += 4; b.clock.flush(); #expect(b.total == 4)
}

/// The real time source has nothing to do with the date: it is the time since the start without sleep.
@Test @MainActor func realClockFollowsUptime() async throws {
    let c = ActiveClock()
    var total = 0.0
    c.onTime = { total += $0 }
    c.start()
    guard c.isCounting else { return }              // this Mac is locked
    let from = ProcessInfo.processInfo.systemUptime
    try await Task.sleep(for: .milliseconds(200))
    c.flush()
    #expect(abs(total - (ProcessInfo.processInfo.systemUptime - from)) < 0.05)
}
