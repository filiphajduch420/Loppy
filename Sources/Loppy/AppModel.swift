import AppKit
import PetCore
import PetDesktop
import SwiftUI

/// The one place that owns the animals, the time they live through and what they have in common.
@MainActor @Observable
final class AppModel {
    static let shared = AppModel(home: PetHome(folder: AppInfo.folder))
    /// More would only be a crowd, and each costs a little.
    static let limit = 6

    enum Trouble: Equatable {
        /// The file could not be read; it was set aside here.
        case broken(URL)
        /// Written by a newer version. Nothing may be saved over it.
        case newer
        /// The file is there but can't be read at the moment. It stays where it is, and nothing may be saved over it.
        case unreadable
    }

    /// In the order in which they came.
    private(set) var pets: [Companion] = []
    /// The one the menu and Settings are about; nil only when there is none.
    private(set) var pet: Companion?
    /// The one the Edit Pet window is about.
    var editing: Companion.ID?
    private(set) var trouble: Trouble?
    private(set) var hidden = false
    private(set) var paused = false
    /// Walks in front of all windows instead of behind them.
    private(set) var staysInFront = false
    private(set) var trusted: Bool
    /// Decides about Christmas and anniversaries.
    var today = Date.now { didSet { for p in pets { p.dress() } } }
    /// At the very first start, and when the animal's file turned out to be broken. Otherwise the paw in the menu bar is enough.
    @ObservationIgnored private(set) var greets = false

    @ObservationIgnored private let home: PetHome?          // nil: a model for pictures of the windows
    @ObservationIgnored private let clock: ActiveClock
    @ObservationIgnored private let workspace: NotificationCenter
    @ObservationIgnored private let distributed: NotificationCenter
    @ObservationIgnored private let makeController: (SavedPet) -> PetController
    @ObservationIgnored private(set) lazy var notices = Notices()
    @ObservationIgnored private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    /// Everything but the home is for tests: their own clock, notifications and an animal without a window.
    init(home: PetHome, clock: ActiveClock = ActiveClock(), workspace: NotificationCenter = NSWorkspace.shared.notificationCenter,
         distributed: NotificationCenter = DistributedNotificationCenter.default(),
         makeController: @escaping (SavedPet) -> PetController = { PetController(look: $0.appearance, height: $0.height) }) {
        self.home = home; self.clock = clock; self.workspace = workspace; self.distributed = distributed; self.makeController = makeController
        trusted = DockWatcher.trusted
        // Once only: loading sets a broken file aside, a second look would find nothing.
        for n in home.numbers {
            let store = home.store(n)
            switch store.load() {
            case .none: break
            case .pet(let p): pets.append(Companion(p, number: n, store: store, app: self))
            case .broken(let url): trouble = .broken(url)
            case .newer: trouble = .newer
            case .unreadable: trouble = .unreadable
            }
        }
        let state = try? Data(contentsOf: home.folder.appending(path: Self.stateFile))
        if let state, let s = try? JSONDecoder().decode(DesktopState.self, from: state) {
            staysInFront = s.staysInFront ?? false
            if !pets.isEmpty { hidden = s.hidden ?? false; paused = s.paused ?? false }
            pet = pets.first { $0.number == s.selected }
        }
        pet = pet ?? pets.first
        if case .broken = trouble { greets = true } else { greets = pets.isEmpty && trouble == nil && state == nil }
    }

    /// For pictures of the windows: nothing is saved or shown on the desktop.
    init(preview: [SavedPet], trouble: Trouble? = nil, trusted: Bool = false, hidden: Bool = false, paused: Bool = false) {
        home = nil; clock = ActiveClock(); workspace = NotificationCenter(); distributed = NotificationCenter()
        makeController = { PetController(look: $0.appearance, height: $0.height) }
        self.trouble = trouble; self.trusted = trusted; self.hidden = hidden; self.paused = paused
        pets = preview.enumerated().map { Companion($1, number: $0 + 1, store: nil, app: self) }
        pet = pets.first
    }

    isolated deinit { for (c, o) in observers { c.removeObserver(o) } }

    func start() {
        guard home != nil else { return }
        saveState()                     // the next start is not the first one
        clock.onTime = { [weak self] in
            guard let self else { return }
            for p in pets {
                if !paused { p.lived($0) }
                if p.saveProblem != nil { p.save() }            // once a minute until it works
            }
        }
        clock.paused = paused
        clock.start()
        for (c, n) in [(workspace, NSWorkspace.willSleepNotification), (workspace, NSWorkspace.screensDidSleepNotification),
                       (distributed, .init("com.apple.screenIsLocked"))] as [(NotificationCenter, Notification.Name)] {
            observers.append((c, c.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.settle() }
            }))
        }
        observers.append((.default, NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.today = .now }
        }))
        for p in pets { bring(p) }
    }

    /// Counts the time up to now and writes it down: before sleep, lock and quitting.
    func settle() {
        clock.flush()
        for p in pets { p.settle() }
    }

    /// The first change that could not be saved.
    var saveProblem: String? { pets.lazy.compactMap(\.saveProblem).first }

    // MARK: The animals

    /// False while the only file here is one this version can't use: that has to be sorted out first.
    var canAdopt: Bool { !pets.isEmpty || trouble != .newer && trouble != .unreadable }
    var canAdd: Bool { canAdopt && pets.count < Self.limit }
    var needsCare: Bool { pets.contains { !$0.alerts.isEmpty } }

    func pet(_ id: Companion.ID?) -> Companion? { pets.first { $0.id == id } }

    func select(_ p: Companion) {
        guard p !== pet else { return }
        pet = p
        saveState()
    }

    /// One more animal.
    func adopt(name: String, look: PetAppearance, height: Double = SavedPet.defaultHeight, showsName: Bool, mode: LifeMode,
               celebrates: Bool = true) throws {
        try welcome(SavedPet(name: name, appearance: look, height: height, showsName: showsName, life: Life(mode: mode), since: .now, celebrates: celebrates))
    }

    /// An animal moves in: a new one, or one from another Mac. False when there is no room.
    @discardableResult
    func welcome(_ new: SavedPet) throws -> Bool {
        guard canAdd, !isRelaunching, let home else { return false }
        var p = new
        if p.since == nil { p.since = .now }
        clock.flush()                   // the time until now belongs to the others only
        let n = home.free, store = home.store(n)
        try store.save(p)
        let c = Companion(p, number: n, store: store, app: self)
        pets.append(c); pet = c
        if case .broken = trouble { trouble = nil }
        hidden = false
        setPaused(false)
        for other in pets where other !== c { other.controller?.show() }
        saveState()
        bring(c)
        if p.life.mode == .survival { notices.ask() }
        return true
    }

    func delete(_ p: Companion) throws {
        guard !isRelaunching, let i = pets.firstIndex(where: { $0 === p }) else { return }
        try home?.delete(p.number)
        pets.remove(at: i)
        p.leave()
        if pet === p { pet = pets.isEmpty ? nil : pets[min(i, pets.count - 1)] }
        if pets.isEmpty { hidden = false; setPaused(false) }
        saveState()
    }

    func serve(_ t: Treat, to p: Companion) { clock.flush(); p.serve(t) }

    /// Throws something for it, on the desktop and awake.
    func play(_ p: Companion, _ what: (Companion) -> Void) {
        if hidden { setHidden(false) }
        setPaused(false)
        clock.flush()
        what(p)
    }

    func revive(_ p: Companion) {
        setPaused(false)
        p.revive()
    }

    func setMode(_ m: LifeMode, of p: Companion) {
        guard p.life.mode != m else { return }
        clock.flush()
        p.setMode(m)
        if m == .survival { notices.ask() }
    }

    /// Spread over the screen, the first one in the middle.
    private static let places = [0.5, 0.3, 0.7, 0.16, 0.84, 0.4]

    private func bring(_ p: Companion) {
        let i = pets.firstIndex { $0 === p } ?? 0
        p.bring(makeController, at: Self.places[i % Self.places.count], paused: paused, inFront: staysInFront, hidden: hidden)
        // Weak: the animals know of each other only through this.
        p.controller?.others = { [weak self, weak p] in self?.pets.compactMap { $0 === p ? nil : $0.controller } ?? [] }
    }

    /// The system's own errors come with a sentence; what is left is the store refusing to touch a newer file.
    func explain(_ error: any Error) -> String {
        if (error as NSError).domain == NSCocoaErrorDomain || (error as NSError).domain == NSPOSIXErrorDomain {
            return String(localized: "Your pet couldn't be saved: \(error.localizedDescription)")
        }
        if case PetStore.Failure.newer = error {
            return String(localized: "Nothing was saved. A newer version of \(AppInfo.name) keeps a pet here, and it was left untouched.")
        }
        return String(localized: "Nothing was saved. The file of a pet is here that can't be read at the moment, and it was left untouched.")
    }

    // MARK: On the desktop

    /// What is missing in an older file is off.
    private struct DesktopState: Codable { var hidden, paused, staysInFront: Bool?; var selected: Int? }
    static let stateFile = "state.json"

    /// Next to the animals, so that every data folder has its own. Losing it does no harm.
    private func saveState() {
        guard let home, !isRelaunching,
              let d = try? JSONEncoder().encode(DesktopState(hidden: hidden, paused: paused, staysInFront: staysInFront, selected: pet?.number)) else { return }
        try? FileManager.default.createDirectory(at: home.folder, withIntermediateDirectories: true)
        try? d.write(to: home.folder.appending(path: Self.stateFile), options: .atomic)
    }

    func setStaysInFront(_ on: Bool) {
        guard on != staysInFront else { return }
        staysInFront = on
        saveState()
        for p in pets { p.controller?.staysInFront = on }
    }

    func setHidden(_ on: Bool) {
        guard on != hidden else { return }
        hidden = on
        saveState()
        for p in pets { if on { p.controller?.hide() } else { p.controller?.show() } }
    }

    /// The animals sleep and time stands still for them.
    func setPaused(_ on: Bool) {
        guard paused != on else { return }
        clock.flush()                   // the time until now still counts
        paused = on
        clock.paused = on
        for p in pets { p.controller?.paused = on }
        saveState()
    }

    /// They come to the cursor, side by side.
    func call(_ called: [Companion]) {
        if hidden { setHidden(false) }
        setPaused(false)
        var right = 0.0, left = 0.0
        for (i, p) in called.enumerated() {
            let w = Double(p.controller?.width ?? 0)
            if i == 0 { p.controller?.call(); right = w / 2; left = w / 2 }
            else if right <= left { p.controller?.call(aside: right + w / 2); right += w }
            else { p.controller?.call(aside: -left - w / 2); left += w }
        }
    }

    func checkTrust() {
        guard home != nil else { return }
        let t = DockWatcher.trusted
        if t != trusted { trusted = t }
    }

    /// Starts a second copy and quits, so that a new language takes effect.
    func relaunch() {
        guard !isRelaunching else { return }
        settle()
        // From here on the files belong to the new copy. It must get the lock before it can report that it runs.
        isRelaunching = true
        for p in pets { p.controller?.hide() }
        FolderLock.current?.release()
        openCopy { [weak self] ok in
            if ok { NSApp.terminate(nil); return }
            guard let self else { return }
            isRelaunching = false
            if case .taken(let l) = FolderLock.take(AppInfo.folder) { FolderLock.current = l }
            if !hidden { for p in pets { p.controller?.show() } }
        }
    }
    @ObservationIgnored private(set) var isRelaunching = false

    /// For tests: what starts the other copy. Reports whether it did.
    @ObservationIgnored var openCopy: (@escaping @MainActor (Bool) -> Void) -> Void = { done in
        let c = NSWorkspace.OpenConfiguration()
        c.createsNewApplicationInstance = true
        c.arguments = [AppInfo.relaunched]
        if let f = AppInfo.testFolder { c.environment = ["LOPPY_FOLDER": f] }
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: c) { _, error in
            let ok = error == nil
            DispatchQueue.main.async { done(ok) }
        }
    }
}
