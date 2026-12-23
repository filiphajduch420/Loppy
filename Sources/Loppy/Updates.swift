import AppKit
import PetUpdate
import ServiceManagement

/// Looks for a new version once a day, gets it, and puts it in place when nobody is looking. The network, the checks
/// and the swap are in PetUpdate; this is about when, and about what the owner sees.
@MainActor @Observable
final class Updater {
    static let shared = Updater()
    /// Given to the new copy, so that it doesn't open a window by itself.
    static let updatedFlag = "--updated"
    static var hasJustUpdated: Bool { CommandLine.arguments.contains(updatedFlag) }

    enum Work: Equatable { case none, downloading(Double), ready, replacing, failed(UpdateProblem) }

    private(set) var isChecking = false
    private(set) var checkProblem: UpdateProblem?
    private(set) var lastCheck: Date?
    /// Only when it is newer than this copy.
    private(set) var latest: Release?
    private(set) var work = Work.none
    /// What the update brought that has just been installed, until it was looked at.
    private(set) var news: Release?
    /// The permission was there before the update.
    private(set) var hadAccess = false
    let obstacle: Installer.Obstacle?

    var checks: Bool { didSet { defaults.set(checks, forKey: Key.checks); schedule(); proceed() } }
    var installs: Bool { didSet { defaults.set(installs, forKey: Key.installs); proceed() } }

    @ObservationIgnored private let installer: Installer?
    @ObservationIgnored private let source: UpdateSource
    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private weak var model: AppModel?
    @ObservationIgnored private var skipped: String?
    @ObservationIgnored private var staged: StagedUpdate? { didSet { if let old = oldValue, old.version != staged?.version { old.discard() } } }
    /// The owner pressed the button and is waiting; no need for a quiet moment.
    @ObservationIgnored private var isWanted = false
    @ObservationIgnored private var daily: DispatchSourceTimer?
    @ObservationIgnored private var waiting: Timer?

    private enum Key {
        static let checks = "updateChecks", installs = "updateInstalls", last = "updateLastCheck", etag = "updateETag", answer = "updateAnswer",
                   skipped = "updateSkipped", installed = "updateInstalled", access = "updateHadAccess", login = "updateHadLogin"
    }

    private init() {
        source = Self.testSource ?? .github
        if let v = Version(AppInfo.version), let id = Bundle.main.bundleIdentifier {
            installer = Installer(bundle: Bundle.main.bundleURL, bundleID: id, current: v, source: source)
        } else { installer = nil }
        obstacle = installer.map(\.obstacle) ?? .notUpdatable
        checks = defaults.object(forKey: Key.checks) as? Bool ?? true
        installs = defaults.object(forKey: Key.installs) as? Bool ?? true
        lastCheck = defaults.object(forKey: Key.last) as? Date
        skipped = defaults.string(forKey: Key.skipped)
    }

    /// For pictures of the windows.
    init(obstacle: Installer.Obstacle? = nil, latest: Release? = nil, work: Work = .none, news: Release? = nil, hadAccess: Bool = false,
         installs: Bool = true, problem: UpdateProblem? = nil) {
        source = .github; installer = nil; checks = true
        self.obstacle = obstacle; self.latest = latest; self.work = work; self.news = news; self.hadAccess = hadAccess
        self.installs = installs; checkProblem = problem
        lastCheck = Date(timeIntervalSince1970: 1_798_000_000)
    }

    #if DEBUG
    /// Debug builds only: another feed on this Mac with its own key, and no waiting for a quiet moment.
    private static let testSource = ProcessInfo.processInfo.environment["LOPPY_UPDATE_FEED"].flatMap(URL.init(string:))
        .flatMap { UpdateSource.local(feed: $0, publicKey: ProcessInfo.processInfo.environment["LOPPY_UPDATE_KEY"] ?? "") }
    #else
    private static let testSource: UpdateSource? = nil
    #endif

    /// Whether this copy has anything to do with updates.
    var isPossible: Bool { obstacle != .notUpdatable }

    func start(_ m: AppModel) {
        model = m
        guard isPossible else { return }
        welcome(m)
        if let d = defaults.data(forKey: Key.answer) { adopt(Release(d, from: source)) }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.staged?.discard() }
        }
        schedule()
        proceed()
    }

    // MARK: Looking

    /// A minute after the start at the earliest, then daily. The clock on the wall counts: a Mac that has slept looks soon after waking.
    private func schedule(afterProblem: Bool = false) {
        daily?.cancel(); daily = nil
        guard isPossible, checks, model != nil else { return }
        let day: TimeInterval = 24 * 3600
        let due = afterProblem ? 3 * 3600 : min(day, day + (lastCheck?.timeIntervalSinceNow ?? -day))
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(wallDeadline: .now() + (Self.testSource != nil ? 2 : max(60, due)), leeway: .seconds(Self.testSource != nil ? 0 : 60))
        t.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.look() } }
        t.resume()
        daily = t
    }

    func look() {
        guard isPossible, !isChecking else { return }
        isChecking = true
        Task {
            do throws(UpdateProblem) {
                let known = defaults.data(forKey: Key.answer)
                switch try await source.ask(etag: known == nil ? nil : defaults.string(forKey: Key.etag)) {
                case .notModified: adopt(known.flatMap { Release($0, from: source) })
                case .nothing: remember(nil, nil); adopt(nil)
                case .fresh(let d, let etag):
                    guard let r = Release(d, from: source) else { throw .answer }
                    remember(d, etag); adopt(r)
                }
                checkProblem = nil
                lastCheck = .now
                defaults.set(lastCheck, forKey: Key.last)
                // What went wrong yesterday may work today.
                if case .failed = work { work = .none }
            } catch {
                checkProblem = error
                NSLog("%@: looking for updates failed – %@", AppInfo.name, String(describing: error))
            }
            isChecking = false
            schedule(afterProblem: checkProblem != nil)
            if checkProblem == nil { proceed() }
        }
    }

    private func remember(_ answer: Data?, _ etag: String?) { defaults.set(answer, forKey: Key.answer); defaults.set(etag, forKey: Key.etag) }

    private func adopt(_ r: Release?) {
        let newer = r.flatMap { r in Version(AppInfo.version).map { r.version > $0 } == true ? r : nil }
        if latest != newer { latest = newer }
        if let staged, staged.version != newer?.version, work == .ready { self.staged = nil; work = .none }
    }

    // MARK: Getting it

    private var isAutomatic: Bool { checks && installs && obstacle == nil && latest != nil && latest?.version.description != skipped }

    /// The next step of an automatic update, if there is one.
    private func proceed() {
        guard model != nil else { return }
        if work == .none, isAutomatic { prepare() }
        guard work == .ready, isAutomatic else { waiting?.invalidate(); waiting = nil; return }
        guard waiting == nil else { return }
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { if let self, self.isQuiet { self.replace() } }
        }
        t.tolerance = 10
        RunLoop.main.add(t, forMode: .common)
        waiting = t
    }

    private func prepare() {
        guard let installer, let latest else { return }
        work = .downloading(0)
        Task {
            do throws(UpdateProblem) {
                staged = try await installer.prepare(latest) { p in
                    Task { @MainActor in if case .downloading = self.work { self.work = .downloading(p) } }
                }
                work = .ready
                if isWanted { replace() } else { proceed() }
            } catch { fail(error) }
        }
    }

    private func fail(_ p: UpdateProblem) {
        NSLog("%@: update failed – %@", AppInfo.name, String(describing: p))
        // It would be downloaded again every day, and still not run here.
        switch p { case .needsSystem, .otherMac: if !isWanted { skip() }; default: break }
        work = .failed(p)
        isWanted = false
    }

    /// "Install and Relaunch"
    func install() {
        isWanted = true
        if work == .ready { replace() } else if !isBusy { prepare() }
    }

    func skip() {
        skipped = latest?.version.description
        defaults.set(skipped, forKey: Key.skipped)
        staged = nil; work = .none
    }

    var isBusy: Bool { switch work { case .downloading, .replacing: true; default: false } }

    // MARK: Replacing

    private var isQuiet: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["LOPPY_UPDATE_NOW"] != nil { return !Self.hasOpenWindow }
        #endif
        let anyInput = CGEventType(rawValue: ~0)!
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return QuietMoment(idle: CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput),
                           isLocked: session?["CGSSessionScreenIsLocked"] as? Bool ?? false, hasOpenWindow: Self.hasOpenWindow,
                           holdsMouse: NSEvent.pressedMouseButtons != 0, hasUnsaved: model?.saveProblem != nil).isNow
    }

    /// The animal, its name and the paw have no title bar. A window in the Dock counts too.
    static var hasOpenWindow: Bool {
        NSApp.windows.contains { ($0.isVisible || $0.isMiniaturized) && $0.styleMask.contains(.titled) }
    }

    /// Something is half done in the wizard or the editor, or a sheet is open; quitting would throw it away.
    static var isEditing: Bool {
        NSApp.windows.contains { w in
            (w.isVisible || w.isMiniaturized)
                && (w.attachedSheet != nil || [WindowID.add, WindowID.edit].contains { w.identifier?.rawValue.hasPrefix($0) == true })
        }
    }

    private func replace() {
        guard let staged, let installer, let model, work == .ready else { return }
        // Pressed while downloading, and then the editor was opened: wait for a quiet moment instead.
        if Self.isEditing { isWanted = false; proceed(); return }
        model.settle()
        guard model.saveProblem == nil else { if isWanted { isWanted = false; work = .failed(.unsaved) }; return }
        waiting?.invalidate(); waiting = nil
        work = .replacing
        Task {
            do throws(UpdateProblem) {
                try await installer.install(staged)
                do throws(UpdateProblem) {
                    let folder = AppInfo.testFolder.map { ["LOPPY_FOLDER": $0] } ?? [:]
                    try installer.openAfterQuitting(arguments: [Self.updatedFlag, AppInfo.relaunched], environment: folder)
                } catch { installer.undo(staged); throw error }
                defaults.set(staged.version.description, forKey: Key.installed)
                defaults.set(model.trusted, forKey: Key.access)
                defaults.set(SMAppService.mainApp.status == .enabled, forKey: Key.login)
                NSLog("%@: updated to %@", AppInfo.name, staged.version.description)
                NSApp.terminate(nil)            // saves the animal
            } catch { self.staged = nil; fail(error) }
        }
    }

    // MARK: After the update

    private func welcome(_ m: AppModel) {
        guard defaults.string(forKey: Key.installed) == AppInfo.version else { return }
        hadAccess = defaults.bool(forKey: Key.access)
        if let d = defaults.data(forKey: Key.answer), let r = Release(d, from: source), r.version == Version(AppInfo.version) { news = r }
        // To macOS an app without a developer's certificate is a new one after each update; it may have forgotten this.
        if Self.hasJustUpdated, defaults.bool(forKey: Key.login), SMAppService.mainApp.status != .enabled { try? SMAppService.mainApp.register() }
    }

    /// The permission got lost with the update and is not back yet.
    func lostAccess(_ m: AppModel) -> Bool { hadAccess && !m.trusted }

    func sawNews() {
        news = nil; hadAccess = false
        defaults.removeObject(forKey: Key.installed)
    }

    /// What the menu says about updates. Nothing, as long as everything happens by itself.
    enum Note { case none, available(Version), news(Version), access }
    func note(_ m: AppModel) -> Note {
        if lostAccess(m) { return .access }
        if let news { return .news(news.version) }
        guard let latest, latest.version.description != skipped else { return .none }
        if installs, checks, obstacle == nil {
            // Being offline or early is no news; the next day will do.
            switch work {
            case .failed(.notGenuine), .failed(.replacing): break
            default: return .none
            }
        }
        return .available(latest.version)
    }
}
