import AppKit

/// The one slow heartbeat while the animal is on the desktop (or put away only because of what it sees here): reads
/// the window list and reports authorization UI, apps covering the whole screen and the Dock's window.
///
/// Why a heartbeat: nothing announces a new window of another process without the Accessibility permission. One
/// look a second costs about 0.05 % of a core. Launches of the known services and switches between apps ask for a
/// look at once, so most prompts are seen immediately; the worst case is a prompt of a process that already runs
/// and does not become active: up to 1.3 s. While a service that draws payment sheets runs, its priority is read
/// twice a second (one system call), which leaves time before its sheet is up.
@MainActor
final class Lookout {
    var onSecure: ((Bool) -> Void)?
    var onCovered: ((Bool) -> Void)?
    var onDock: ((Bool) -> Void)?
    var onBeat: (() -> Void)?
    /// Apps were launched or quit.
    var onApps: (() -> Void)?
    /// The animal's screen in Quartz coordinates.
    var screen = CGRect.zero
    /// Ordinary windows can fill all of it, because the menu bar hides.
    var canBeFilled = false

    /// Debug: `LOPPY_SECUREUI=1` acts as if authorization UI were always shown, `LOPPY_SECUREUI=Name` takes the windows
    /// of that executable for it, too.
    private static let debug = ProcessInfo.processInfo.environment["LOPPY_SECUREUI"]
    private static let queue = DispatchQueue(label: "Loppy.windows", qos: .utility)
    private let owners: Set<String>
    private var watch = SecureWatch()
    private var ownerByPID: [pid_t: Bool] = [:]
    private var services: Set<pid_t> = []
    private var front: pid_t?
    private var awake = false, secure = false
    private var timer: Timer?
    private var run = 0                 // answers to questions of an earlier run are ignored
    private var busy = false, again = false
    private var lastLook = -100.0
    private var apps: NSKeyValueObservation?
    private var activation: NSObjectProtocol?

    private let blind: Bool

    /// `blind`: for tests, sees nothing.
    init(owners: Set<String> = SecureWatch.owners, blind: Bool = false) { self.owners = owners.union([Self.debug].compactMap(\.self)); self.blind = blind }

    var isRunning: Bool { timer != nil }

    func start() {
        guard timer == nil, !blind else { return }
        run += 1; busy = false; again = false
        watch.rest(); secure = false; ownerByPID = [:]
        let w = NSWorkspace.shared
        front = w.frontmostApplication?.processIdentifier
        services = Set(w.runningApplications.filter { SecureWatch.services.contains($0.bundleIdentifier ?? "") }.map(\.processIdentifier))
        activation = w.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let pid = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            MainActor.assumeIsolated { self?.front = pid; self?.look() }
        }
        // Tells only what changed, so nothing has to go through all running apps.
        apps = w.observe(\.runningApplications, options: [.new, .old]) { [weak self] _, c in
            let new = (c.newValue ?? []).map { ($0.processIdentifier, $0.bundleIdentifier ?? "") }
            let old = (c.oldValue ?? []).map(\.processIdentifier)
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.appsChanged(new, gone: old) } }
        }
        schedule()
        look()
    }

    func stop() {
        guard timer != nil else { return }
        run += 1
        timer?.invalidate(); timer = nil
        apps = nil
        if let activation { NSWorkspace.shared.notificationCenter.removeObserver(activation) }
        activation = nil
    }

    private func appsChanged(_ new: [(pid_t, String)], gone: [pid_t]) {
        guard timer != nil else { return }
        for p in gone where !new.contains(where: { $0.0 == p }) { services.remove(p); ownerByPID[p] = nil }
        var relevant = false
        for (pid, id) in new {
            ownerByPID[pid] = nil               // a reused pid
            if SecureWatch.services.contains(id) { relevant = services.insert(pid).inserted || relevant }
            else if isOwner(pid) { relevant = true }
        }
        onApps?()
        if relevant { schedule(); look() }
    }

    private func schedule() {
        timer?.invalidate()
        let interval = secure || !services.isEmpty ? 0.5 : 1
        let t = Timer(timeInterval: interval, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.beat() } }
        t.tolerance = interval * 0.3
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func beat() {
        let before = awake
        awake = services.contains { (Processes.priority($0) ?? 0) > SecureWatch.idlePriority }
        if secure || awake || awake != before || CACurrentMediaTime() - lastLook > 0.65 { look() }
        onBeat?()
        if timer != nil { schedule() }
    }

    /// Reads the window list now (in the background) and reports.
    func look() {
        guard timer != nil else { return }
        guard !busy else { again = true; return }
        busy = true
        lastLook = CACurrentMediaTime()
        // The app in front when the list is read: a later one would seem to have been there before its windows.
        let r = run, front = front
        Self.queue.async {
            let list = WindowList.onScreen()
            let dock = WindowList.dock(in: list) != nil
            DispatchQueue.main.async { MainActor.assumeIsolated { [weak self] in self?.report(list, front: front, dock: dock, run: r) } }
        }
    }

    private func report(_ list: [WindowInfo], front: pid_t?, dock: Bool, run r: Int) {
        guard r == run else { return }
        busy = false
        awake = services.contains { (Processes.priority($0) ?? 0) > SecureWatch.idlePriority }
        let was = secure
        secure = watch.look(list, isOwner: isOwner, front: front, awake: awake, at: CACurrentMediaTime()) || Self.debug == "1"
        if secure != was { schedule() }
        onSecure?(secure)
        onCovered?(WindowList.covered(screen, filled: canBeFilled, by: front, in: list))
        onDock?(dock)
        if again { again = false; look() }
    }

    private func isOwner(_ pid: pid_t) -> Bool {
        if let known = ownerByPID[pid] { return known }
        let yes = Processes.name(pid).map(owners.contains) ?? false
        ownerByPID[pid] = yes
        return yes
    }
}
