import AppKit
import PetCore
import PetDesktop

/// One animal: what is saved about it, its figure on the desktop and its care. `AppModel` holds all of them and what
/// they share.
@MainActor @Observable
final class Companion: Identifiable {
    /// Another one for every animal and every start: a window opened for one must not change another.
    let id = UUID()
    /// The number of its folder; stays the same over restarts.
    let number: Int
    private(set) var saved: SavedPet
    /// Why the last change is not on the disk yet. The animal stays as it is and saving is tried again.
    private(set) var saveProblem: String?

    @ObservationIgnored private weak var app: AppModel?
    @ObservationIgnored private var store: PetStore?        // nil: for pictures of the windows, and once it is gone
    @ObservationIgnored private(set) var controller: PetController?
    @ObservationIgnored private var unsaved: TimeInterval = 0
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var trying: Task<Void, Never>?
    /// What is being tried out. Other changes, the size for example, must not take it off.
    @ObservationIgnored private var trial: PetAppearance?
    @ObservationIgnored private var trialHeight: Double?

    init(_ saved: SavedPet, number: Int, store: PetStore?, app: AppModel) {
        self.saved = saved; self.number = number; self.store = store; self.app = app
    }

    var life: Life { saved.life }
    /// What it looks like today: on some days it dresses up.
    var look: PetAppearance { saved.look(on: app?.today ?? .now) }
    var isDead: Bool { life.isDead }
    var alerts: Set<LifeAlert> { life.alerts }

    // MARK: Life

    func lived(_ seconds: TimeInterval) {
        guard life.mode == .survival, !isDead, seconds > 0 else { return }
        let before = alerts
        saved.life.advance(active: seconds)
        unsaved += seconds
        showMood()
        // The clock ticks about once a minute; at most 5 minutes may be lost in a crash.
        if unsaved > 200 || alerts != before { save() }
    }

    /// Counted at once, so that quitting while the animal still walks to the bowl loses nothing.
    func serve(_ t: Treat) {
        guard !isDead else { return }
        saved.life.serve(t)
        controller?.serve(t)
        showMood(); save()
    }

    func snack() {
        guard !isDead else { return }
        saved.life.snack()
        controller?.giveSnack()
        showMood(); save()
    }

    func revive() { saved.life.revive(); showMood(); save() }
    func setMode(_ m: LifeMode) { saved.life.setMode(m); showMood(); save() }

    /// The animal on the desktop and the notifications follow its condition.
    private func showMood() {
        guard store != nil else { return }
        if let c = controller {
            if c.isWeak != life.isWeak { c.isWeak = life.isWeak }
            if c.isDead != life.isDead { c.isDead = life.isDead }
        }
        app?.notices.update(alerts, of: number, name: saved.name)
    }

    // MARK: Looks

    /// Shows a look and a size on the desktop without saving them; nil goes back to the saved ones.
    func tryOut(_ look: PetAppearance?, height: Double? = nil) {
        trying?.cancel()
        trial = look; trialHeight = look == nil ? nil : height
        guard controller != nil else { return }
        // Dragging in the color panel sends dozens of changes a second, each would redraw every part.
        trying = Task {
            if look != nil { try? await Task.sleep(for: .milliseconds(80)) }
            if !Task.isCancelled { dress() }
        }
    }

    func setLook(_ look: PetAppearance, height: Double?, celebrates: Bool? = nil) {
        trying?.cancel(); trial = nil; trialHeight = nil
        change { $0.appearance = look; if let height { $0.height = height }; if let celebrates { $0.celebrates = celebrates } }
        dress()                         // also when the look is the saved one again
    }
    func setHeight(_ h: Double) { trialHeight = nil; change { $0.height = h } }

    /// Applied at once, saved when the slider or the typing rests.
    func change(_ f: (inout SavedPet) -> Void) {
        var p = saved
        f(&p)
        guard p != saved else { return }
        saved = p
        dress()
        saving?.cancel()
        saving = Task { try? await Task.sleep(for: .milliseconds(400)); if !Task.isCancelled { save() } }
    }

    func dress() {
        guard let c = controller else { return }
        c.update(look: trial ?? look)
        c.resize(trialHeight ?? saved.height)
        c.show(name: saved.showsName ? saved.name : nil)
        if c.activity != saved.activity { c.activity = saved.activity }
    }

    // MARK: On the desktop

    /// Comes to the desktop. `place`: where, as a part of the screen's width.
    func bring(_ make: (SavedPet) -> PetController, at place: Double, paused: Bool, inFront: Bool, hidden: Bool) {
        let c = make(saved)
        controller = c
        c.enters(at: place)
        dress()
        c.paused = paused
        c.staysInFront = inFront
        showMood()
        if !hidden { c.show() }
    }

    /// Gone for good.
    func leave() {
        saving?.cancel(); saving = nil; trying?.cancel()
        controller?.hide(); controller = nil
        store = nil
        app?.notices.update([], of: number, name: "")
    }

    // MARK: Saving

    /// Writes down what is not saved yet.
    func settle() { if unsaved > 0 || saving != nil || saveProblem != nil { save() } }

    func save() {
        saving?.cancel(); saving = nil
        guard let store, let app, !app.isRelaunching else { return }
        do { try store.save(saved); unsaved = 0; saveProblem = nil }
        catch { saveProblem = app.explain(error); NSLog("%@: saving failed – %@", AppInfo.name, String(describing: error)) }
    }
}
