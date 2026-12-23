import AppKit
import PetArt
import PetCore

/// Connects the planner, the layers, the Dock and the mouse. Wakes up once per step, and once a second to look
/// for windows it has to make room for (`Lookout`).
@MainActor
public final class PetController {
    public let dock: DockWatcher
    /// The animal was clicked (not dragged), also when it is dead.
    public var onClick: (() -> Void)?
    let stage: Stage
    let pet = PetLayer()
    private let lookout: Lookout
    private(set) var hit: HitPanel!
    var brain: PetBrain<SystemRandomNumberGenerator>
    private(set) var step: PetStep?
    private var stepStart: CFTimeInterval = 0
    private(set) var timer: Timer?
    private(set) var follower: Timer?
    private(set) var look: PetAppearance
    private(set) var unit: CGFloat
    public private(set) var height: CGFloat
    private var name: String?
    private var tagWidth: CGFloat = 0
    private(set) var carried: CGPoint?           // the feet while the mouse holds it
    private var grab = CGPoint.zero
    private var petNext = false             // clicked during a hop: petted when it lands
    private var callNext = false            // called during a meal
    private var aside: CGFloat = 0          // see `call`
    /// The other animals on the desktop. It does not settle down right on top of one of them.
    public var others: () -> [PetController] = { [] }
    /// A ball or something good is out, or it is up to something with another animal; see `Play.swift`.
    var game: Game?
    var meeting: Meeting?
    var lastMeeting: CFTimeInterval = 0
    var nudgeTimer: Timer?, toyTimer: Timer?
    /// How likely it is to look for company when it has nothing to do; more or less than that is for tests.
    var sociability = 0.12
    /// The time of day, 0..<24.
    var hour: () -> Double? = {
        let c = Calendar.current.dateComponents([.hour, .minute], from: .now)
        return Double(c.hour ?? 12) + Double(c.minute ?? 0) / 60
    }
    private var lastGreeting: CFTimeInterval = 0
    private var dodges = 0                  // steps aside in a row
    private var lastMouse = CGPoint.zero
    /// It has somewhere to be seen: called by the owner (in front of all windows for that time), or on its way out
    /// from behind them.
    enum Outing { case none, called, escaping }
    private(set) var outing = Outing.none
    private var isSummoned = false          // the planner knows where it goes
    private(set) var outingTimer: Timer?
    private var buriedAt: CFTimeInterval = 0
    private var entrance: PetStep?          // how it comes out from behind the windows
    private let sight: Sight
    private(set) var redrawTimer: Timer?
    private var drawnHeight: CGFloat
    private(set) var absence: Absence = .user
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    public private(set) var stepCount = 0
    /// Debug: every step as it starts.
    public var onStep: ((PetStep) -> Void)?
    /// Debug: the reasons why it is not on the desktop, empty when it is.
    public var onAbsence: (([String]) -> Void)?
    /// For measuring: behaves as if the window could always be seen (the owner may be in a full-screen Space).
    public var ignoresOcclusion = false

    public var hidden: Bool { absence.contains(.user) }

    /// The screen with the Dock, else the main one; without any display the last one.
    var screen: CGRect { dock.screen ?? dock.screens().first?.frame ?? brain.world.screen }
    /// Debug: the same for pictures.
    public var screenFrame: CGRect { screen }
    /// For tests: every step takes so many times less.
    var speed = 1.0
    var brainMode: PetBrain<SystemRandomNumberGenerator>.Mode { get { brain.mode } set { brain.mode = newValue } }
    var reduceMotion: Bool { get { brain.reduceMotion } set { brain.reduceMotion = newValue } }

    /// `unseen`: for the long run. All of it happens, but nobody can see or click it, and it goes on while the Mac is locked.
    public convenience init(look: PetAppearance, height: CGFloat = 72, dock: DockWatcher = DockWatcher(),
                            mode: PetBrain<SystemRandomNumberGenerator>.Mode = .normal, unseen: Bool = false) {
        self.init(look: look, height: height, dock: dock, mode: mode, lookout: Lookout(), sight: unseen ? .unseen : .seen)
    }

    /// Unless it is `seen`, being locked, asleep or covered does not matter.
    init(look: PetAppearance, height: CGFloat, dock: DockWatcher, mode: PetBrain<SystemRandomNumberGenerator>.Mode, lookout: Lookout,
         sight: Sight) {
        self.look = look; self.dock = dock; self.height = height; self.lookout = lookout; self.sight = sight
        drawnHeight = height
        unit = height / PetShape.height(look.species)
        let s = dock.screen ?? dock.screens().first?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        brain = PetBrain(world: PetWorld(screen: s, dock: dock.frame), species: look.species, scale: height / 72, rng: SystemRandomNumberGenerator())
        brain.mode = mode
        brain.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        stage = Stage(pet: pet, screen: s, unit: unit, sight: sight)
        pet.show(look, unit: unit, scale: 2)
        hit = HitPanel(offscreen: sight != .seen, lift: { [weak self] in self?.lift() ?? false }, drag: { [weak self] in self?.carry($0) },
                       release: { [weak self] in self?.letGo() }, click: { [weak self] in self?.clicked() })
        dock.onChange = { [weak self] _ in self?.worldChanged() }
        lookout.onSecure = { [weak self] in self?.away(.secure, $0) }
        lookout.onCovered = { [weak self] in self?.away(.covered, $0) }
        lookout.onDock = { [weak self] in self?.dock.noticed(out: $0) }
        lookout.onApps = { [weak self] in self?.dock.appsChanged() }
        lookout.onBeat = { [weak self] in self?.beat() }
        ignoresOcclusion = sight != .seen
        if sight == .none { hour = { nil } }
        if sight != .none { observeDisplays() }
        if sight == .seen { if Session.isLocked { _ = absence.set(.locked, true) }; observeAbsence() }
    }

    // MARK: Looks

    public func update(look l: PetAppearance) {
        guard l != look else { return }
        let other = l.species != look.species
        look = l
        if other { reshape() } else { pet.show(look, unit: unit, scale: 2) }
    }

    /// Changes the size where the animal stands.
    public func resize(_ h: CGFloat) {
        guard h != height else { return }
        height = h
        guard absence.isEmpty else { reshape(); return }
        // Drawing it takes tens of ms, too long for every tick of a slider: stretch the picture, and draw it sharply
        // once the slider has rested for a moment.
        unit = h / PetShape.height(look.species)
        stage.unit = unit
        CATransaction.begin(); CATransaction.setDisableActions(true)
        pet.root.transform = CATransform3DMakeScale(h / drawnHeight, h / drawnHeight, 1)
        CATransaction.commit()
        if let s = step, s.from == s.to { hit.show(box(s.to, right: s.facingRight)) }
        redrawTimer?.invalidate()
        let t = Timer(timeInterval: 0.2, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.reshape(goOn: true) } }
        RunLoop.main.add(t, forMode: .common)
        redrawTimer = t
    }

    /// Another size or species: new measures, the animal stays where it is. `goOn`: with what it is doing, too.
    private func reshape(goOn: Bool = false) {
        redrawTimer?.invalidate(); redrawTimer = nil
        let old = brain, facing = step?.facingRight ?? old.facingRight, x = carried?.x ?? (goOn ? step?.to.x : nil) ?? position.x
        unit = height / PetShape.height(look.species)
        drawnHeight = height
        brain = PetBrain(world: old.world, species: look.species, scale: height / 72, x: x, rng: SystemRandomNumberGenerator())
        stopPlay()
        brain.mode = old.mode; brain.activity = old.activity; brain.isWeak = old.isWeak; brain.reduceMotion = old.reduceMotion
        CATransaction.begin(); CATransaction.setDisableActions(true)
        pet.root.transform = CATransform3DIdentity
        pet.show(look, unit: unit, scale: 2)
        CATransaction.commit()
        stage.unit = unit
        endOuting()
        if carried != nil { stage.open(); moveBowl(always: true); return }
        if goOn, let s = step, s.to == brain.position, bowl == nil || !isMeal(s) {
            moveBowl(always: true)
            if s.from == s.to { hit.show(box(s.to, right: s.facingRight)); restartRest() }
            return
        }
        step = nil
        stage.place(brain.position)
        moveBowl(always: true)
        if absence == .buried { hit.show(box(brain.position, right: facing)) }
        guard absence.isEmpty else { return }
        settle(facing: facing)
    }

    /// The name shown above the animal, nil for none.
    public func show(name n: String?) {
        guard n != name else { return }
        name = n
        let t = n.flatMap(NameTag.make)
        tagWidth = t?.size.width ?? 0
        pet.setTag(t?.image, size: t?.size ?? .zero)
        restartRest()
    }

    /// The layer puts the name above a pose when the pose starts, so start the same one again.
    private func restartRest() {
        guard tagWidth > 0, absence.isEmpty, carried == nil, let s = step, isRest(s) else { return }
        if isStill { settle() } else { run(brain.stay(s.pose, max(1, s.duration + stepStart - CACurrentMediaTime()))) }
    }

    // MARK: Care and mood

    public var activity: Activity { get { brain.activity } set { brain.activity = newValue } }

    /// Slow and without jumps (survival mode, low health).
    public var isWeak: Bool {
        get { brain.isWeak }
        set {
            guard newValue != brain.isWeak else { return }
            brain.isWeak = newValue
            if newValue { stopPlay() }
            hurry()
        }
    }

    /// Lies down and turns pale; false brings it back.
    public var isDead = false {
        didSet {
            guard isDead != oldValue else { return }
            if isDead { stopPlay(); waiting = []; takeBowl(); callNext = false; petNext = false }
            stillChanged()
        }
    }

    /// Sleeps in place until switched off.
    public var paused = false {
        didSet {
            guard paused != oldValue else { return }
            if paused { stopPlay(); bowl?.isKnown = false; bowlTimer?.invalidate(); bowlTimer = nil }
            stillChanged()
        }
    }

    /// Dead or paused: lies where it is, without a timer.
    var isStill: Bool { isDead || paused }

    private func stillChanged() {
        guard absence.isEmpty, carried == nil, let s = step else { return }
        if isMeal(s) || halt() { settle() }             // else it lands first
    }

    /// Comes to the cursor, in front of all windows until a few seconds after it has arrived. `aside`: so far from the
    /// cursor, when several come at once.
    public func call(aside d: CGFloat = 0) {
        guard absence.isEmpty || absence == .buried, !isStill, carried == nil else { return }
        stopPlay()
        aside = d
        goOut(.called)
        // The bowl first, then the cursor – where it is by then.
        if bowl != nil { callNext = true; hurry(); return }
        summon(to: NSEvent.mouseLocation.x + aside)
        hurry()
    }

    private func summon(to x: CGFloat) {
        brain.summon(to: x)
        isSummoned = true
    }

    func goOut(_ o: Outing) {
        outing = o; isSummoned = false
        endOuting(in: 30)                           // whatever happens on the way
        away(.buried, false)
        relevel()
    }

    func endOuting(in seconds: Double) {
        outingTimer?.invalidate()
        let t = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.endOuting() } }
        t.tolerance = seconds * 0.1
        RunLoop.main.add(t, forMode: .common)
        outingTimer = t
    }

    private func endOuting() {
        guard outing != .none else { return }
        outing = .none; isSummoned = false
        outingTimer?.invalidate(); outingTimer = nil
        relevel()
    }

    // MARK: In front of windows or behind them

    /// Always in front of the windows of apps, not only on the Dock.
    public var staysInFront = false { didSet { if staysInFront != oldValue { relevel() } } }

    /// Goes to the level where it belongs during `s`. Popping up in front of a window (or being gone behind it at
    /// once) would look like a fault, so it fades when there is one.
    private func relevel(for s: PetStep) {
        let r = brain.world
        let on = staysInFront || outing == .called
            || Layering.isInFront(from: s.from, to: s.to, dock: r.dock, ground: r.screen.minY, was: stage.isFront)
        if on != stage.isFront {
            let soft = Layering.touches(box(on ? s.from : s.to, right: s.facingRight), sight == .seen ? windows() : [])
            stage.setFront(on, soft: soft)
        }
        hit.setFront(on)
        coverBowl()
    }

    private func relevel() {
        if carried != nil { return }                // in front as long as it is carried
        relevel(for: step ?? brain.stay(.idle, 1))
    }

    /// Ordinary windows in Cocoa coordinates. Only asked for when the level changes or it wants to come out.
    private func windows() -> [CGRect] {
        let h = dock.screens().first?.frame.height ?? 0
        return WindowList.ordinary(WindowList.onScreen()).map { DockTrack.flip($0, mainHeight: h) }
    }

    /// The bowl is in the same window as the animal. When that is in front and the bowl on the ground belongs behind
    /// a window, it is not shown.
    private func coverBowl() {
        guard let b = bowl else { return }
        let belongsBehind = stage.isFront && !staysInFront && !Layering.isOn(brain.world.dock, b.at)
        let w = 40 * unit, r = CGRect(x: b.at.x - w / 2, y: b.at.y, width: w, height: 16 * unit)
        stage.hideProp("bowl", belongsBehind && sight == .seen && Layering.touches(r, windows()))
    }

    /// Stops everything when windows cover the animal and it is not on its way out. A step that leads somewhere is
    /// finished first (`landed`), the panel is already where it ends.
    @discardableResult
    private func buryIfCovered(landed: Bool = false) -> Bool {
        guard absence.isEmpty, carried == nil, outing == .none, !ignoresOcclusion, hit.isCovered, let s = step,
              landed || s.from == s.to && s.apex == 0 else { return false }
        away(.buried, true)
        return true
    }

    /// Behind windows for a while, but there is room beside them: it comes out by itself, or it might stay away for
    /// hours although the owner only covered half of the screen.
    private func comeOut() {
        guard !isStill, CACurrentMediaTime() - buriedAt > 15 else { return }
        buriedAt = CACurrentMediaTime()
        let w = brain.world
        guard let x = Layering.freeSpot(near: brain.position.x, half: grip.half, height: grip.height, windows: windows(), dock: w.dock, screen: w.screen)
        else { return }
        goOut(.escaping)
        summon(to: x)
        hurry()
    }

    // MARK: Bowls

    struct Bowl {
        var treat: Treat
        var at: CGPoint
        /// The planner was told about it. Not after an interruption: then it is told again.
        var isKnown = false
    }
    private(set) var bowl: Bowl?
    private(set) var waiting: [Treat] = []
    private(set) var bowlTimer: Timer?
    /// A bowl nobody came to goes away.
    var patience: TimeInterval = 45
    var servings: (out: Treat?, waiting: [Treat]) { (bowl?.treat, waiting) }

    /// Puts a bowl down; the animal comes and eats or drinks. One bowl at a time, the next ones follow. While the
    /// animal is hidden the bowl waits for it to come back, while it is paused the bowl stands there until it wakes up.
    public func serve(_ t: Treat) {
        guard !isDead, waiting.count < 3 else { return }        // the values are the caller's; more bowls would only take ages
        stopPlay()
        waiting.append(t)
        nextBowl()
    }

    private func nextBowl() {
        guard bowl == nil, !waiting.isEmpty, absence.isEmpty, !isDead, carried == nil else { return }
        let t = waiting.removeFirst()
        bowl = Bowl(treat: t, at: brain.bowlSpot())
        moveBowl(always: true)
        hurry()
    }

    private func takeBowl() {
        guard bowl != nil else { return }
        bowl = nil
        bowlTimer?.invalidate(); bowlTimer = nil
        stage.setProp("bowl", nil)
    }

    /// Keeps the bowl on the ground: the Dock came or went under it, or the screen changed.
    private func moveBowl(always: Bool = false) {
        moveToy(always: always)
        guard let b = bowl else { return }
        let p = brain.place(b.at.x)
        guard always || p != b.at else { return }
        bowl?.at = p; bowl?.isKnown = false
        stage.setProp("bowl", Prop.bowl(b.treat, unit: unit, scale: 2), at: p)
        coverBowl()
    }

    /// The next step, with the bowl in mind.
    private func plan() -> PetStep {
        if let b = bowl, !b.isKnown {
            brain.visit(bowl: b.at, b.treat)
            bowl?.isKnown = true
            if bowlTimer == nil {
                let t = Timer(timeInterval: patience, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.bowlIsOld() } }
                t.tolerance = patience * 0.1
                RunLoop.main.add(t, forMode: .common)
                bowlTimer = t
            }
        } else if bowl == nil, callNext {
            callNext = false
            summon(to: NSEvent.mouseLocation.x + aside)
        }
        brain.hour = hour()
        if bowl == nil, !brain.isBusy { playOn() }
        let s = brain.next()
        if s.pose == .eat, game?.toy == .snack { return s }
        // Arrived too late: no eating from the bare floor.
        if isMeal(s) { return bowl?.treat != (s.pose == .eat ? .food : .water) ? brain.stay(.idle, 1) : s }
        // A few steps only: in a crowd with no room left it stays.
        if isRest(s), !isSummoned, outing == .none, game == nil, meeting == nil, dodges < 4, brain.mode == .normal, !brain.isWeak, let x = tooClose() {
            dodges += 1
            return brain.stepAside(from: x)
        }
        if isRest(s) { dodges = 0 }
        return s
    }

    /// Where another animal rests that this one would cover.
    private func tooClose() -> CGFloat? {
        others().first { o in
            guard o.absence.isEmpty, o.carried == nil, let s = o.step, s.from == s.to else { return false }
            return abs(s.to.x - brain.position.x) < (o.width + width) * 0.35
        }?.brain.position.x
    }

    /// Of the body, in points.
    public var width: CGFloat { PetShape.body(look).width * unit }

    /// Where it comes in: a part of the screen's width. For an animal that is not on the desktop yet.
    public func enters(at part: CGFloat) {
        guard step == nil, carried == nil else { return }
        _ = brain.drop(at: CGPoint(x: screen.minX + screen.width * part, y: screen.minY))
        stage.place(brain.position)
    }

    private func bowlIsOld() {
        bowlTimer = nil
        if let s = step, isMeal(s) { return }           // eating right now, `finished` clears it away
        takeBowl()
        nextBowl()
    }

    // MARK: Coming and going

    public func show() { away(.user, false) }
    public func hide() { away(.user, true) }

    func away(_ r: Absence, _ on: Bool) {
        let before = absence
        guard absence.set(r, on) else { return }
        onAbsence?(absence.names)
        if before.isEmpty { leave() }
        if before.takesWindowsAway != absence.takesWindowsAway { stage.visible = !absence.takesWindowsAway }
        if !absence.needsDock { hit.hide(); dock.stop() }
        if absence.isEmpty { enter(from: before) }
        if absence.needsLookout { lookout.start() } else { lookout.stop() }
    }

    /// Everything stops: no timers, no animations. Behind windows the panel stays, it feels when they go.
    private func leave() {
        if let p = carried { _ = brain.drop(at: p); carried = nil }
        if redrawTimer != nil { step = nil; reshape() }
        let right = step?.facingRight ?? true
        for t in [timer, follower, bowlTimer] { t?.invalidate() }
        timer = nil; follower = nil; bowlTimer = nil
        bowl?.isKnown = false
        petNext = false; callNext = false
        stopPlay()
        step = nil
        endOuting()
        stage.place(brain.position)         // where the last step would have ended
        buriedAt = CACurrentMediaTime()
        if absence == .buried { hit.show(box(brain.position, right: right)) }
    }

    private func enter(from before: Absence) {
        dock.start()
        takeWorld()
        stage.place(brain.position)
        if before != .buried { stage.setFront(staysInFront, soft: false) }      // comes in from above behind the windows
        moveBowl(always: true)
        if let s = entrance { entrance = nil; run(s) }
        else if before == .user, !isStill, !brain.reduceMotion { comeFromAbove() } else { settle() }
        nextBowl()
    }

    private func comeFromAbove() {
        run(brain.drop(at: CGPoint(x: brain.position.x, y: brain.position.y + 150)))
    }

    /// Debug: draws the animal as it is animated right now; returns where the plan says its feet are.
    public func snapshot(in c: CGContext) -> CGPoint { stage.snapshot(in: c); return position }

    // MARK: Steps

    var position: CGPoint {
        if let carried { return carried }
        guard let s = step else { return brain.position }
        return s.position(at: min(1, (CACurrentMediaTime() - stepStart) / s.duration))
    }

    private func isMeal(_ s: PetStep) -> Bool { s.pose == .eat || s.pose == .drink }
    /// Standing, sitting, lying: can be cut short at any time.
    func isRest(_ s: PetStep) -> Bool { s.from == s.to && s.apex == 0 && !isMeal(s) && s.pose != .land && s.pose != .fall }

    /// The pose of an animal that stays where it is – for ever when it is dead or paused.
    private func settle(facing: Bool? = nil) {
        var s = brain.stay(isDead ? .dead : paused ? .sleep : .idle, 2)
        if let facing { s.facingRight = facing }
        run(s, forever: isStill)
    }

    /// Ends a rest early because there is something to do.
    func hurry() {
        guard absence.isEmpty, carried == nil, !isStill, halt() else { return }
        run(plan())
    }

    /// Whether the animal stands still, or can right now: a walk along the ground stops where it is, a jump has to land.
    private func halt() -> Bool {
        guard let s = step else { return false }
        if isRest(s) { return true }
        guard s.pose == .walk, s.apex == 0, !s.fades, s.from != s.to else { return false }
        let aside = brain.drop(at: position)
        if aside.from == aside.to { return true }
        run(aside)                          // it was half over the Dock's edge
        return false
    }

    private func run(_ s: PetStep, forever: Bool = false) {
        guard absence.isEmpty, carried == nil else { return }
        var s = s
        s.duration /= speed
        step = s; stepStart = CACurrentMediaTime(); stepCount += 1
        pet.maxFPS = ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60
        pet.face(right: s.facingRight)
        pet.play(s)
        relevel(for: s)
        stage.run(s)
        keepNameOnScreen(at: s.to.x)
        follow(s)
        timer?.invalidate(); timer = nil
        onStep?(s)
        played(s)
        if isSummoned, isRest(s) { isSummoned = false; endOuting(in: outing == .called ? 4 : 0.5) }     // arrived
        if forever { return }                           // dead or paused: nothing to wait for
        let t = Timer(timeInterval: s.duration, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.finished() } }
        t.tolerance = s.from == s.to && s.apex == 0 ? min(0.5, s.duration * 0.1) : 0
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func finished() {
        guard carried == nil, absence.isEmpty, let s = step else { return }
        if s.pose == .eat, game?.toy == .snack { eatenUp() } else if isMeal(s) { takeBowl(); nextBowl() }
        if s.pose != .fall, buryIfCovered(landed: true) { return }
        if isStill { settle(); return }
        if s.pose == .fall { run(brain.stay(.land, 0.28)); return }
        if petNext, s.from != s.to || s.apex > 0 || s.pose == .land { petNext = false; run(brain.stay(.petted, 1.5)); return }
        if s.pose == .petted, look.species == .rabbit, !isWeak, !brain.reduceMotion, Double.random(in: 0..<1) < 0.4 { run(brain.joy()); return }
        nextBowl()
        if step == s { run(plan()) }
    }

    private func keepNameOnScreen(at x: CGFloat) {
        guard tagWidth > 0 else { return }
        let half = tagWidth / 2 + 4, r = brain.world.screen
        pet.shiftTag(max(r.minX + half - x, 0) + min(r.maxX - half - x, 0))
    }

    /// Once a second.
    private func beat() {
        occlusionChanged()                  // see `observeAbsence`
        if absence == .buried { comeOut() }
        // The cursor comes near a dozing animal: it wakes up. Looking once a second is enough and cheaper than
        // being told about every move.
        guard absence.isEmpty, let s = step, !isStill, carried == nil else { return }
        let m = NSEvent.mouseLocation
        defer { lastMouse = m }
        guard s.pose == .sleep else { watch(m, s); return }
        if m != lastMouse, box(s.to, right: s.facingRight).insetBy(dx: -60, dy: -60).contains(m) { run(brain.wake()) }
    }

    /// A cat's eyes follow the cursor, a dog is glad when it comes close. Once a second is enough for both.
    private func watch(_ m: CGPoint, _ s: PetStep) {
        guard isRest(s), sight == .seen, !isWeak, !brain.reduceMotion, game == nil, meeting == nil, outing == .none else { return }
        let b = box(s.to, right: s.facingRight), head = CGPoint(x: s.facingRight ? b.maxX - b.width * 0.2 : b.minX + b.width * 0.2, y: b.maxY - b.height * 0.25)
        let dx = m.x - head.x, dy = m.y - head.y, far = hypot(dx, dy), now = CACurrentMediaTime()
        switch look.species {
        case .cat where [.idle, .sit, .lie].contains(s.pose):
            guard far < 420, far > 12 else { pet.glance(0); return }
            guard m != lastMouse else { return }
            if (dx > 0) != s.facingRight, abs(dx) > 90 {        // behind it: it turns around
                brain.turn(to: m.x)
                run(brain.stay(s.pose, max(2, s.duration - (now - stepStart))))
            } else { pet.glance(min(24, max(-20, atan2(dy, abs(dx)) * 180 / .pi * 0.55))) }
        case .dog where [.idle, .sit, .lie, .lounge].contains(s.pose):
            guard m != lastMouse, b.insetBy(dx: -50, dy: -50).contains(m), now - lastGreeting > 40 else { return }
            lastGreeting = now
            brain.turn(to: m.x)
            run(brain.stay(.greet, PetBrain<SystemRandomNumberGenerator>.takes(.greet)))
        default: break
        }
    }

    // MARK: The click panel

    func box(_ feet: CGPoint, right: Bool) -> CGRect {
        let b = PetShape.body(look)
        return CGRect(x: feet.x + (right ? b.minX : -b.maxX) * unit, y: feet.y + b.minY * unit, width: b.width * unit, height: b.height * unit)
    }

    /// The panel waits where the step ends. Only when the cursor is close enough to catch the animal on its way,
    /// the panel goes along: moving a window is the expensive part.
    private func follow(_ s: PetStep) {
        follower?.invalidate(); follower = nil
        let to = box(s.to, right: s.facingRight)
        guard s.from != s.to || s.apex > 0 else { hit.show(to); return }
        var way = box(s.from, right: s.facingRight).union(to)
        way.size.height += s.apex
        way = way.insetBy(dx: -120, dy: -120)
        hit.show(to)
        accompany(way, until: stepStart + s.duration)
    }

    private func accompany(_ way: CGRect, until end: CFTimeInterval) {
        guard let s = step, carried == nil else { return }
        let near = way.contains(NSEvent.mouseLocation), left = end - CACurrentMediaTime()
        if near { hit.show(box(position, right: s.facingRight)) }
        guard near ? left > 0 : left > 0.5 else { hit.show(box(s.to, right: s.facingRight)); return }
        let t = Timer(timeInterval: near ? 1 / 30 : 0.2, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.accompany(way, until: end) }
        }
        RunLoop.main.add(t, forMode: .common)
        follower = t
    }

    /// The mouse, for tests.
    var mouse: HitPanel { hit }

    /// Debug: where the animal can be clicked, and which window the system would click at `p`.
    public var clickableBox: CGRect? { hit.frame }
    public func isClickable(at p: CGPoint) -> Bool { NSWindow.windowNumber(at: p, belowWindowWithWindowNumber: 0) == hit.windowNumber }
    /// False while a full-screen Space is in front.
    public var isOnActiveSpace: Bool { stage.window.isOnActiveSpace }
    public func isOwnWindow(at p: CGPoint) -> Bool {
        [hit.windowNumber, stage.window.windowNumber].contains(NSWindow.windowNumber(at: p, belowWindowWithWindowNumber: 0))
    }

    private func clicked() {
        onClick?()
        guard absence.isEmpty, !isDead, let s = step, !isMeal(s) else { return }
        if halt() { run(brain.stay(.petted, 1.5)) } else { petNext = true }
    }

    private func lift() -> Bool {
        guard absence.isEmpty, !isDead else { return false }
        let p = position, m = NSEvent.mouseLocation
        for t in [timer, follower] { t?.invalidate() }
        timer = nil; follower = nil
        petNext = false
        bowl?.isKnown = false
        stopPlay()
        step = nil
        endOuting()
        carried = p
        stage.setFront(true, soft: false); hit.setFront(true)
        grab = CGPoint(x: p.x - m.x, y: p.y - m.y)
        stage.open()
        stage.place(p, carried: true)
        pet.play(.held, duration: 60)
        return true
    }

    /// What of a carried animal has to stay on the screen.
    private var grip: (half: CGFloat, height: CGFloat) {
        let b = PetShape.body(look)
        return (max(-b.minX, b.maxX) * unit, PetShape.height(look.species) * unit)
    }

    private func carry(_ m: CGPoint) {
        guard carried != nil else { return }
        let p = Carry.feet(mouse: m, grab: &grab, hold: 48 * unit, half: grip.half, height: grip.height, screen: brain.world.screen)
        carried = p
        stage.place(p, carried: true)
        keepNameOnScreen(at: p.x)
    }

    private func letGo() {
        guard let p = carried else { return }
        carried = nil
        run(brain.drop(at: p))
    }

    // MARK: The Dock and the screens

    /// The planner learns about the Dock and the screen while the animal stands (or will land) at a place.
    private func takeWorld() {
        let s = screen
        use(s)
        _ = brain.update(world: PetWorld(screen: s, dock: dock.frame), now: brain.position)
    }

    private func use(_ s: CGRect) {
        stage.layout(s)
        let all = dock.screens(), here = all.first { $0.frame == s }
        lookout.screen = DockTrack.flip(s, mainHeight: all.first?.frame.height ?? s.height)
        lookout.canBeFilled = here.map { $0.visible.maxY >= $0.frame.maxY - 1 } ?? false
    }

    /// Displays were connected, removed or changed.
    func screensChanged() { dock.screensChanged(); worldChanged() }

    func worldChanged() {
        if absence == .buried { worldChangedBehindWindows(); return }
        guard absence.isEmpty else { return }           // `enter` looks again
        let old = brain.world, s = screen
        // An animal hanging from the mouse falls onto whatever is there when it is let go.
        if let p = carried {
            takeWorld()
            if old.screen != s {
                stage.open()
                let q = Carry.keep(p, half: grip.half, height: grip.height, screen: s)
                carried = q
                stage.place(q, carried: true)
            }
            moveBowl(always: old.screen != s)
            return
        }
        let now = position
        if s != old.screen, !s.insetBy(dx: -1, dy: -1).contains(now) {
            // The Dock went to another display, or the display is gone: a new entrance there.
            takeWorld()
            stage.place(brain.position)
            moveBowl(always: true)
            if isStill || brain.reduceMotion { settle() } else { comeFromAbove() }
            return
        }
        use(s)
        if old.dock == nil, dock.frame != nil { stage.raise(); hit.raise() }
        let next = brain.update(world: PetWorld(screen: s, dock: dock.frame), now: now)
        moveBowl(always: s != old.screen)
        if var next {
            bowl?.isKnown = false
            if isStill { next = lifted(next) }
            run(next)
        } else if s != old.screen {
            // The layers are placed relative to the window: put the animal back where it was.
            stage.place(brain.position)
            settle()
        }
    }

    /// The Dock lifts a sleeping animal and sets it down again.
    private func lifted(_ s: PetStep) -> PetStep {
        PetStep(pose: isDead ? .dead : .sleep, from: brain.reduceMotion ? s.to : s.from, to: s.to, apex: 0, duration: 0.25, facingRight: s.facingRight)
    }

    /// The Dock slid out in front of the windows that cover the animal: it comes out on top of it.
    private func worldChangedBehindWindows() {
        let s = screen
        use(s)
        let next = brain.update(world: PetWorld(screen: s, dock: dock.frame), now: brain.position)
        stage.place(brain.position)
        moveBowl(always: true)
        hit.show(box(brain.position, right: brain.facingRight))
        guard let next, Layering.isOn(dock.frame, brain.position) else { return }
        entrance = isStill ? lifted(next) : next
        away(.buried, false)
    }

    // MARK: Notifications

    private func on(_ c: NotificationCenter, _ n: Notification.Name, _ f: @escaping @MainActor (PetController) -> Void) {
        observers.append((c, c.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { f(self) } }
        }))
    }

    private func observeDisplays() {
        on(.default, NSApplication.didChangeScreenParametersNotification) { $0.screensChanged() }
        on(NSWorkspace.shared.notificationCenter, NSWorkspace.accessibilityDisplayOptionsDidChangeNotification) {
            $0.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }
    }

    private func observeAbsence() {
        let w = NSWorkspace.shared.notificationCenter
        on(w, NSWorkspace.screensDidSleepNotification) { $0.away(.displayOff, true) }
        on(w, NSWorkspace.screensDidWakeNotification) { $0.away(.displayOff, false) }
        on(w, NSWorkspace.willSleepNotification) { $0.away(.sleeping, true) }
        on(w, NSWorkspace.didWakeNotification) { $0.away(.sleeping, false) }
        on(w, NSWorkspace.sessionDidResignActiveNotification) { $0.away(.session, true) }
        on(w, NSWorkspace.sessionDidBecomeActiveNotification) { $0.away(.session, false) }
        let d = DistributedNotificationCenter.default()
        on(d, Session.locked) { $0.away(.locked, true) }
        // Somebody typed the password: the Mac and its display are on, whatever was missed.
        on(d, Session.unlocked) { $0.away([.locked, .sleeping, .displayOff], false) }
        // Occlusion is reported when it changes. A window that was ordered in while a full-screen Space was in front
        // has never been visible, so nothing is reported at all; `beat` finds that out.
        on(.default, NSWindow.didChangeOcclusionStateNotification) { $0.occlusionChanged() }
        on(w, NSWorkspace.activeSpaceDidChangeNotification) { $0.occlusionChanged() }
    }

    private func occlusionChanged() {
        guard stage.visible, !ignoresOcclusion else { return }
        away(.occluded, stage.occluded)
        if absence == .buried { if !hit.isCovered { away(.buried, false) } } else { buryIfCovered() }
    }

    isolated deinit {
        for (c, o) in observers { c.removeObserver(o) }
        for t in [timer, follower, bowlTimer, outingTimer, redrawTimer, nudgeTimer, toyTimer] { t?.invalidate() }
        lookout.stop(); dock.stop(); hit.hide()
        stage.window.orderOut(nil)
    }
}
