import AppKit

/// Counts the time the Mac is awake and unlocked while the app runs. Not affected by changes of the system clock.
@MainActor
public final class ActiveClock {
    /// Called about once a minute, and at once when the Mac locks or sleeps, with the active seconds since the last call.
    public var onTime: ((TimeInterval) -> Void)?
    /// Stops the count, and reports what was counted until then.
    public var paused = false { didSet { set(.paused, paused) } }

    private struct Pause: OptionSet {
        let rawValue: Int
        static let notStarted = Pause(rawValue: 1), paused = Pause(rawValue: 2), locked = Pause(rawValue: 4),
                   asleep = Pause(rawValue: 8), session = Pause(rawValue: 16)
    }
    private var pauses: Pause = .notStarted
    private var since: TimeInterval = 0
    private var timer: Timer?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private let now: () -> TimeInterval
    private let workspace, distributed: NotificationCenter
    private let isLocked: () -> Bool

    public convenience init() {
        // Seconds since the start of the Mac without the time it slept; setting the date changes nothing.
        self.init(now: { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9 }, workspace: NSWorkspace.shared.notificationCenter,
                  distributed: DistributedNotificationCenter.default(), isLocked: { Session.isLocked })
    }

    /// For tests: another clock and other sources of the notifications.
    init(now: @escaping () -> TimeInterval, workspace: NotificationCenter, distributed: NotificationCenter, isLocked: @escaping () -> Bool) {
        self.now = now; self.workspace = workspace; self.distributed = distributed; self.isLocked = isLocked
    }

    isolated deinit {
        timer?.invalidate()
        for (c, o) in observers { c.removeObserver(o) }
    }

    public func start() {
        guard pauses.contains(.notStarted) else { return }
        func on(_ c: NotificationCenter, _ n: Notification.Name, _ p: Pause, _ value: Bool) {
            observers.append((c, c.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.set(p, value) }
            }))
        }
        on(distributed, Session.locked, .locked, true)
        on(distributed, Session.unlocked, .locked, false)
        on(workspace, NSWorkspace.willSleepNotification, .asleep, true)
        on(workspace, NSWorkspace.didWakeNotification, .asleep, false)
        on(workspace, NSWorkspace.sessionDidResignActiveNotification, .session, true)
        on(workspace, NSWorkspace.sessionDidBecomeActiveNotification, .session, false)
        if isLocked() { pauses.insert(.locked) }
        set(.notStarted, false)
    }

    /// Reports the time counted so far right now (before saving, feeding or quitting).
    public func flush() {
        guard pauses.isEmpty else { return }            // reported when the pause began
        let t = now(), passed = t - since
        since = t
        if passed > 0 { onTime?(passed) }
    }

    var isCounting: Bool { pauses.isEmpty }

    private func set(_ p: Pause, _ on: Bool) {
        let was = pauses.isEmpty
        if on, was { flush() }
        if on { pauses.insert(p) } else { pauses.remove(p) }
        guard pauses.isEmpty != was else { return }
        timer?.invalidate(); timer = nil
        guard pauses.isEmpty else { return }
        since = now()
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.flush() } }
        t.tolerance = 15
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}

/// The login session.
enum Session {
    static let locked = Notification.Name("com.apple.screenIsLocked"), unlocked = Notification.Name("com.apple.screenIsUnlocked")
    static var isLocked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false }
}
