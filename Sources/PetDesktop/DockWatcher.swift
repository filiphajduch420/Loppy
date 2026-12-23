import AppKit
import ApplicationServices

/// Finds the Dock. With Accessibility its exact frame; without it an estimate from the Dock's preferences.
/// `DockTrack` decides what a reading means, `DockProbe` reads.
@MainActor
public final class DockWatcher {
    public enum Source: String, Sendable { case fixed, accessibility, estimate, none }
    /// Where the animal can stand; nil while the Dock is hidden, at the side or unknown.
    public var frame: CGRect? { isFixed ? fixed : track.frame }
    public private(set) var source = Source.none
    /// The screen the Dock was last seen on, nil when unknown.
    var screen: CGRect? { isFixed ? nil : track.screen }
    /// Also when the Dock went to another screen.
    var onChange: ((CGRect?) -> Void)?
    private var fixed: CGRect?
    private var isFixed: Bool
    /// The connected screens, the main one first. Tests bring their own, and their own Dock.
    let screens: () -> [ScreenInfo]
    typealias Read = ([ScreenInfo], @escaping @MainActor (DockProbe.Reading, DockPrefs) -> Void) -> Void
    private let read: Read
    private let probe: DockProbe
    private var track = DockTrack()
    private var prefs = DockPrefs()
    private var timer: Timer?
    private var run = 0                         // answers to questions of an earlier run are ignored
    private var busy = false
    private var wanted = false                  // between `start` and `stop`
    private var lastProbe = -100.0
    private var noticedOut: Bool?
    private var listedSince: Double?, lastNear = -100.0
    private var situation = (near: false, out: false, since: 0.0)

    public convenience init(fixed: CGRect? = nil) { self.init(fixed: fixed, screens: Self.connected, read: nil) }

    init(fixed: CGRect? = nil, screens: @escaping () -> [ScreenInfo], read: Read?) {
        let probe = DockProbe()
        self.fixed = fixed; isFixed = fixed != nil
        self.screens = screens; self.probe = probe
        self.read = read ?? { probe.read(screens: $0, done: $1) }
    }

    /// Debug: from now on the Dock is there (nil: hidden), whatever the real one does.
    public func pretend(_ f: CGRect?) {
        halt()
        fixed = f; isFixed = true; source = .fixed
        onChange?(f)
    }
    /// Debug: back to the real Dock.
    public func stopPretending() {
        guard isFixed else { return }
        fixed = nil; isFixed = false; source = .none
        if wanted { start() }
        onChange?(frame)
    }

    public static var trusted: Bool { AXIsProcessTrusted() }
    /// Shows the system's prompt. Only on the owner's request, never on its own.
    public static func requestAccess() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt" as CFString: true] as CFDictionary)
    }

    private static func connected() -> [ScreenInfo] { NSScreen.screens.map { ScreenInfo(frame: $0.frame, visible: $0.visibleFrame) } }

    func start() {
        wanted = true
        if isFixed { source = .fixed; return }
        guard timer == nil else { return }
        run += 1; busy = false
        if prefs.autohides { track.forget() }
        schedule(0.3)
        ask()
    }

    func stop() { wanted = false; halt() }
    private func halt() { run += 1; timer?.invalidate(); timer = nil }

    // MARK: Hints from outside, so that the regular ticks can be rare

    /// The Dock's window appeared or went: brought out with the keyboard, hiding just switched on or off …
    func noticed(out: Bool) {
        let news = out != noticedOut
        noticedOut = out
        guard timer != nil, news, prefs.edge == .bottom, out != (track.frame != nil) else { return }
        situation.since = CACurrentMediaTime()
        ask()
    }
    /// The estimate depends on the number of running apps.
    func appsChanged() { probe.countAgain() }

    func screensChanged() {
        let now = screens().map(\.frame)
        // Between two displays there may be none at all for a moment: then nothing changes until there is one.
        guard !isFixed, !now.isEmpty else { return }
        let had = track.frame
        track.keep(only: now)
        if track.frame != had { onChange?(track.frame) }
        if timer != nil { ask() }
    }

    // MARK: Ticks

    private func schedule(_ interval: TimeInterval) {
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = interval * 0.3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let out = track.frame != nil
        var near = false, far = false
        if prefs.autohides {
            // Costs next to nothing, and only when the cursor is at the edge the Dock is worth a question.
            let cursor = NSEvent.mouseLocation, all = screens().map(\.frame)
            near = DockTrack.near(cursor, frame: track.frame, screens: all)
            far = DockTrack.far(cursor, screens: all)
            if near { lastNear = now }
            if near != situation.near || out != situation.out { situation = (near, out, now) }
        }
        if !prefs.autohides || near || out || track.unsettled || now - situation.since < 2.5 { ask() }
        schedule(DockTrack.pause(autohides: prefs.autohides, unsettled: track.unsettled, near: near, far: far, out: out,
                                 since: now - situation.since))
    }

    func ask() {
        let r = run, screens = screens()
        guard !busy, !isFixed, !screens.isEmpty else { return }
        busy = true
        read(screens) { [weak self] reading, prefs in
            guard let self, self.run == r else { return }
            self.busy = false
            self.take(reading, prefs, screens)
        }
    }

    private func take(_ reading: DockProbe.Reading, _ p: DockPrefs, _ screens: [ScreenInfo]) {
        let before = (track.frame, track.screen), wasUnsettled = track.unsettled, hid = prefs.autohides
        prefs = p
        switch reading {
        case .exact(let raw):
            source = .accessibility
            track.read(raw, prefs: p, screens: screens.map(\.frame), cursor: NSEvent.mouseLocation)
        case .guess(let frame, let screen):
            source = .estimate
            let now = CACurrentMediaTime()
            listedSince = frame == nil ? nil : listedSince ?? now
            let sure = !p.autohides || DockTrack.believable(now: now, listedSince: listedSince, lastNear: lastNear)
            track.guess(sure ? frame : nil, screen: screen)
        case .noAnswer:
            break                               // a busy Dock: keep what is known
        }
        if timer != nil, track.unsettled && !wasUnsettled || p.autohides && !hid { schedule(0.08) }
        if (track.frame, track.screen) != before { onChange?(track.frame) }
    }

    /// For `--probe-dock`: one settled answer.
    public static func report(_ done: @escaping @MainActor (String) -> Void) {
        let w = DockWatcher()
        w.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated {
            let f = w.track.frame.map { "x \(Int($0.minX)), y \(Int($0.minY)), \(Int($0.width)) × \(Int($0.height))" } ?? "none (hidden, at the side or unknown)"
            let s = w.track.screen.map { "\($0)" } ?? "unknown"
            done("""
                source: \(w.source.rawValue) (Accessibility \(trusted ? "allowed" : "not allowed"))
                frame:  \(f)
                screen: \(s)
                Dock:   \(w.prefs.edge.rawValue), \(w.prefs.autohides ? "hides" : "always shown"), tile \(Int(w.prefs.tile))\(w.prefs.magnifies ? ", magnifies" : "")
                """)
            w.stop()
        } }
    }
}

/// Reads the Dock off the main thread. Its own state is only touched on `queue`.
final class DockProbe: @unchecked Sendable {
    enum Reading: Sendable { case exact(CGRect?), guess(CGRect?, screen: CGRect?), noAnswer }

    private let queue = DispatchQueue(label: "Loppy.dock", qos: .utility)
    private let settings = UserDefaults(suiteName: "com.apple.dock")
    private var trusted = false, trustTime = -100.0
    private var running: Set<String>?, countTime = -100.0

    func read(screens: [ScreenInfo], done: @escaping @MainActor (Reading, DockPrefs) -> Void) {
        queue.async { [self] in
            let prefs = self.prefs()
            let reading = self.reading(prefs, screens)
            DispatchQueue.main.async { MainActor.assumeIsolated { done(reading, prefs) } }
        }
    }

    func countAgain() { queue.async { self.running = nil } }

    private func prefs() -> DockPrefs {
        DockPrefs(edge: settings?.string(forKey: "orientation").flatMap(DockPrefs.Edge.init(rawValue:)) ?? .bottom,
                  autohides: settings?.bool(forKey: "autohide") ?? false,
                  magnifies: settings?.bool(forKey: "magnification") ?? false,
                  tile: { $0 < 16 ? 48 : $0 }(CGFloat(settings?.double(forKey: "tilesize") ?? 0)))
    }

    private func reading(_ prefs: DockPrefs, _ screens: [ScreenInfo]) -> Reading {
        guard let main = screens.first?.frame else { return .guess(nil, screen: nil) }
        let now = CACurrentMediaTime()
        // Granted or taken away while running: noticed within two seconds.
        if now - trustTime > 2 { trusted = AXIsProcessTrusted(); trustTime = now }
        if trusted {
            switch Self.accessibilityFrame() {
            case .found(let r): return .exact(DockTrack.flip(r, mainHeight: main.height))
            case .missing: return .exact(nil)
            case .noAnswer: trustTime = -100; return .noAnswer
            }
        }
        var out: CGRect?
        if prefs.autohides, prefs.edge == .bottom {
            guard let w = WindowList.dock(in: WindowList.onScreen()) else { return .guess(nil, screen: nil) }
            let f = DockTrack.flip(w.frame, mainHeight: main.height)
            out = screens.first { $0.frame.contains(CGPoint(x: f.midX, y: f.midY)) }?.frame
        }
        let e = DockTrack.estimate(contents(now), prefs: prefs, screens: screens, out: out)
        return .guess(e.frame, screen: e.screen)
    }

    /// Going through all running apps takes tens of ms, so the answer is kept until apps come or go.
    private func contents(_ now: Double) -> DockTrack.Contents {
        func id(_ e: Any) -> String? { ((e as? [String: Any])?["tile-data"] as? [String: Any])?["bundle-identifier"] as? String }
        func weight(_ e: Any) -> CGFloat { ((e as? [String: Any])?["tile-type"] as? String)?.contains("spacer") == true ? 0.5 : 1 }
        if running == nil || now - countTime > 300 {
            running = Set(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
                .map { $0.bundleIdentifier ?? "\($0.processIdentifier)" })
            countTime = now
        }
        let apps = settings?.array(forKey: "persistent-apps") ?? []
        let folders = settings?.array(forKey: "persistent-others") ?? []
        let known = Set(apps.compactMap(id) + ["com.apple.finder"])
        var others = running ?? []
        if settings?.object(forKey: "show-recents") as? Bool ?? true {
            others.formUnion((settings?.array(forKey: "recent-apps") ?? []).compactMap(id))
        }
        return DockTrack.Contents(pinned: (apps + folders).reduce(0) { $0 + weight($1) }, others: CGFloat(others.subtracting(known).count))
    }

    enum Answer { case found(CGRect), missing, noAnswer }

    /// The frame of the Dock's list of icons, in Quartz coordinates.
    private static func accessibilityFrame() -> Answer {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return .missing }
        let dock = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(dock, 0.25)
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(dock, kAXChildrenAttribute as CFString, &v) == .success, let kids = v as? [AXUIElement]
        else { return .noAnswer }
        for k in kids.prefix(20) {
            AXUIElementSetMessagingTimeout(k, 0.25)
            var arr: CFArray?
            let names = [kAXRoleAttribute, kAXPositionAttribute, kAXSizeAttribute] as CFArray
            guard AXUIElementCopyMultipleAttributeValues(k, names, [], &arr) == .success else { return .noAnswer }
            guard let a = arr as? [AnyObject], a.count == 3, a[0] as? String == kAXListRole as String,
                  CFGetTypeID(a[1]) == AXValueGetTypeID(), CFGetTypeID(a[2]) == AXValueGetTypeID() else { continue }
            var p = CGPoint.zero, s = CGSize.zero
            guard AXValueGetValue(a[1] as! AXValue, .cgPoint, &p), AXValueGetValue(a[2] as! AXValue, .cgSize, &s), s.width > 20, s.height > 20
            else { continue }
            return .found(CGRect(origin: p, size: s))
        }
        return .missing
    }
}
