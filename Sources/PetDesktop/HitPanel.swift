import AppKit

/// An almost invisible panel over the animal that takes clicks and drags. Everything around it goes through
/// to the app below.
@MainActor
final class HitPanel {
    private final class HitView: NSView {
        weak var owner: HitPanel?
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { owner?.down(NSEvent.mouseLocation) }
        override func mouseDragged(with event: NSEvent) { owner?.moved(NSEvent.mouseLocation) }
        override func mouseUp(with event: NSEvent) { owner?.up() }
    }

    private enum Press: Equatable { case none, pressed(CGPoint), dragging, ignored }
    private var press = Press.none
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private let view = HitView()
    private let offscreen: Bool
    /// Whether the animal lets itself be picked up right now.
    private let lift: () -> Bool
    private let drag: (CGPoint) -> Void
    private let release: () -> Void
    private let click: () -> Void

    /// `offscreen`: the panel never appears, so it takes no clicks.
    init(offscreen: Bool = false, lift: @escaping () -> Bool, drag: @escaping (CGPoint) -> Void, release: @escaping () -> Void,
         click: @escaping () -> Void) {
        self.offscreen = offscreen
        self.lift = lift; self.drag = drag; self.release = release; self.click = click
        panel.isOpaque = false
        panel.backgroundColor = NSColor(white: 1, alpha: 0.004)     // one step of 255: enough to be hit, not to be seen
        panel.hasShadow = false
        panel.level = Stage.backLevel       // always the animal's own level, so a window over it gets its clicks
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenNone, .ignoresCycle]
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        view.owner = self
        panel.contentView = view
    }

    var windowNumber: Int { panel.windowNumber }
    private(set) var frame: CGRect?

    /// Follows the animal; stays where it is while the animal is carried.
    func show(_ r: CGRect) {
        if press == .dragging { return }
        frame = r
        if panel.frame != r { panel.setFrame(r, display: false) }
        if !panel.isVisible, !offscreen { panel.orderFrontRegardless() }
    }

    /// Takes the panel away, also in the middle of a drag: the rest of that drag is ignored.
    func hide() {
        if press != .none { press = .ignored }
        frame = nil
        panel.orderOut(nil)
    }

    func setFront(_ on: Bool) { panel.level = on ? Stage.frontLevel : Stage.backLevel }
    func raise() { if panel.isVisible, panel.level == Stage.frontLevel { panel.orderFrontRegardless() } }

    /// Windows cover all of the panel, and so the animal. The system tells at once when that changes
    /// (`didChangeOcclusionStateNotification`), at every level and although the panel is hardly visible itself.
    var isCovered: Bool { panel.isVisible && panel.isOnActiveSpace && !panel.occlusionState.contains(.visible) }

    // MARK: The mouse

    func down(_ p: CGPoint) { press = .pressed(p) }

    func moved(_ p: CGPoint) {
        if case .pressed(let start) = press, hypot(p.x - start.x, p.y - start.y) > 4 { press = lift() ? .dragging : .ignored }
        if press == .dragging { drag(p) }
    }

    func up() {
        let was = press
        press = .none
        switch was {
        case .pressed: click()
        case .dragging: release()
        case .none, .ignored: break
        }
    }
}
