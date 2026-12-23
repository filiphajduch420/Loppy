import AppKit
import PetArt
import PetCore

/// What there is of the animal on the screen.
enum Sight {
    case seen
    /// For the long run (`scripts/soak.sh`): everything happens in a window nobody can see or click.
    case unseen
    /// For tests: no window at all.
    case none
}

/// A still, transparent strip along the bottom of the screen. The animal's layers move inside it, so the
/// window server does the work and this process sleeps.
@MainActor
final class Stage {
    let pet: PetLayer
    let window: NSWindow
    private var screen: CGRect
    var unit: CGFloat { didSet { if unit != oldValue { fit(stripHeight) } } }
    private let sight: Sight
    /// Room above the feet: the tallest pose and the name.
    private var room: CGFloat { 130 * unit + 30 }
    private var stripHeight: CGFloat { 100 + room }
    private let content = CALayer()
    private var props: [String: CALayer] = [:]

    /// The Dock's own level: above all app windows, below the menu bar and menus. Not one higher – iSnow (and
    /// others) take any window between the Dock and the menus for an open menu and clear the space under it,
    /// which here would be the whole bottom of the screen.
    static let frontLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)))
    /// Behind every ordinary window, in front of the wallpaper, desktop icons and widgets.
    static let backLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.normalWindow)) - 1)

    init(pet: PetLayer, screen: CGRect, unit: CGFloat, sight: Sight = .seen) {
        self.pet = pet; self.screen = screen; self.unit = unit; self.sight = sight
        window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.level = Self.backLevel
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenNone, .ignoresCycle]
        window.animationBehavior = .none
        if sight == .unseen { window.alphaValue = 0 }
        let v = NSView()
        v.layer = content               // layer-hosting: AppKit never draws into it
        v.wantsLayer = true
        window.contentView = v
        content.addSublayer(pet.root)
        fit(stripHeight)
    }

    func layout(_ screen: CGRect) {
        guard screen != self.screen else { return }
        self.screen = screen
        fit(stripHeight)
    }
    /// The whole screen while the animal is carried, so that the window does not change with every mouse move.
    func open() { fit(screen.height) }

    private func fit(_ h: CGFloat) {
        let f = CGRect(x: screen.minX, y: screen.minY, width: screen.width, height: min(h, screen.height))
        if window.frame != f { window.setFrame(f, display: false) }
    }

    var visible: Bool {
        get { window.isVisible }
        set { if newValue, sight != .none { window.orderFrontRegardless() } else { window.orderOut(nil) } }
    }
    /// A full-screen Space is in front, our window does not exist there. (Whether windows cover the animal is asked
    /// of the click panel: the strip can be seen as long as any bit of it can.)
    var occluded: Bool { window.isVisible && !window.isOnActiveSpace && !window.occlusionState.contains(.visible) }
    /// In front of the Dock, whose window comes to the front of the same level each time it slides out.
    func raise() { if window.isVisible, isFront { window.orderFrontRegardless() } }

    private(set) var isFront = false
    private var changes = 0

    /// In front of the windows of apps, or behind them. `soft`: a window is in the way, so the animal fades instead
    /// of popping up or being gone at once.
    func setFront(_ on: Bool, soft: Bool) {
        guard on != isFront else { return }
        isFront = on; changes += 1
        content.removeAnimation(forKey: "fade")
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard soft else { content.opacity = 1; window.level = on ? Self.frontLevel : Self.backLevel; return }
        if on {
            content.opacity = 0
            window.level = Self.frontLevel
            fade(content, to: 1, 0.15)
        } else {
            let n = changes
            fade(content, to: 0, 0.15)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.changes == n else { return }
                    CATransaction.begin(); CATransaction.setDisableActions(true)
                    self.content.removeAnimation(forKey: "fade")
                    self.window.level = Self.backLevel
                    self.content.opacity = 1
                    CATransaction.commit()
                }
            }
        }
    }

    func run(_ s: PetStep) {
        // Dropped from high up: make room for the whole fall.
        fit(max(stripHeight, max(s.from.y, s.to.y) + s.apex + room - screen.minY))
        pet.travel(s, origin: window.frame.origin)
    }

    /// `carried`: the window is open already.
    func place(_ p: CGPoint, carried: Bool = false) {
        if !carried { fit(max(stripHeight, p.y + room - screen.minY)) }
        pet.place(p, origin: window.frame.origin)
    }

    /// Puts a thing (a bowl) with its bottom centre at `p`, behind the animal; nil takes it away.
    /// For tests.
    func hasProp(_ key: String) -> Bool { props[key] != nil }

    func setProp(_ key: String, _ image: (image: CGImage, size: CGSize)?, at p: CGPoint = .zero) {
        CATransaction.begin()
        defer { CATransaction.commit() }
        CATransaction.setDisableActions(true)
        let old = props.removeValue(forKey: key)
        guard let image else {
            guard let old else { return }
            CATransaction.setCompletionBlock { MainActor.assumeIsolated { old.removeFromSuperlayer() } }
            fade(old, to: 0)
            return
        }
        old?.removeFromSuperlayer()
        let l = CALayer()
        l.contents = image.image
        l.contentsScale = 2
        l.bounds = CGRect(origin: .zero, size: image.size)
        l.anchorPoint = CGPoint(x: 0.5, y: 0)
        l.position = CGPoint(x: p.x - window.frame.minX, y: p.y - window.frame.minY)
        content.insertSublayer(l, below: pet.root)
        props[key] = l
        if old == nil { l.opacity = 0; fade(l, to: 1) }
    }

    /// Moves a thing along `points`, evenly in time, and turns it as a ball of that radius would roll. The last point is
    /// where it stays; its place is the middle of its lower edge as in `setProp`.
    func moveProp(_ key: String, along points: [CGPoint], _ seconds: Double, radius: CGFloat) {
        guard let l = props[key], let last = points.last else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        func local(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x - window.frame.minX, y: p.y - window.frame.minY + l.bounds.height / 2) }
        l.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        l.position = local(last)
        let way = CAKeyframeAnimation(keyPath: "position"), turn = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        way.values = points.map { NSValue(point: local($0)) }
        turn.values = points.map { NSNumber(value: Double((last.x - $0.x) / radius)) }
        for a in [way, turn] {
            a.duration = seconds; a.calculationMode = .linear
            a.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: pet.maxFPS, preferred: pet.maxFPS)
        }
        l.add(way, forKey: "path"); l.add(turn, forKey: "roll")
    }

    func hideProp(_ key: String, _ on: Bool) {
        guard let l = props[key], l.isHidden != on else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        l.isHidden = on
        CATransaction.commit()
    }

    private func fade(_ l: CALayer, to v: Float, _ seconds: Double = 0.25) {
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = l.opacity; a.toValue = v; a.duration = seconds
        l.opacity = v
        l.add(a, forKey: "fade")
    }

    /// Debug: what the layers show right now, drawn at their place on screen.
    func snapshot(in c: CGContext) {
        c.saveGState()
        c.translateBy(x: window.frame.minX, y: window.frame.minY)
        (content.presentation() ?? content).render(in: c)
        c.restoreGState()
    }
}
