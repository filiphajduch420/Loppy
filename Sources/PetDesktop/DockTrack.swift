import CoreGraphics

struct ScreenInfo: Equatable, Sendable {
    var frame: CGRect
    var visible: CGRect
}

/// The Dock's preferences that matter here.
struct DockPrefs: Equatable, Sendable {
    enum Edge: String, Sendable { case bottom, left, right }
    var edge = Edge.bottom
    var autohides = false
    var magnifies = false
    var tile: CGFloat = 48
}

/// Decides from single readings of the Dock where the animal can stand. Pure, so every case can be tested.
/// All rectangles in global Cocoa coordinates.
struct DockTrack: Equatable {
    /// The Dock to stand on; nil while it is hidden, at the side or unknown.
    private(set) var frame: CGRect?
    /// The screen the Dock was last seen on.
    private(set) var screen: CGRect?
    /// The Dock is moving: read it again very soon.
    private(set) var unsettled = false
    /// Where an auto-hiding Dock stands when it is out.
    private var rest: CGRect?
    private var last: CGRect?

    /// One exact reading (Accessibility). While an auto-hiding Dock slides, its frame slides along.
    mutating func read(_ raw: CGRect?, prefs: DockPrefs, screens: [CGRect], cursor: CGPoint) {
        let before = last
        last = raw
        unsettled = false
        guard let raw, let s = Self.screen(of: raw, edge: prefs.edge, in: screens) else { frame = nil; return }
        if s != screen { screen = s; frame = nil; rest = nil }
        guard prefs.edge == .bottom else { frame = nil; rest = nil; return }
        guard raw.maxY >= s.minY + 12 else { frame = nil; return }          // below the edge: hidden
        guard let before else { unsettled = true; return }
        if prefs.autohides {
            let moved = raw.minY - before.minY
            // On its way: up counts as already there, down as already gone. The animal leaves with the first
            // sign of a move instead of standing in the air until the Dock is gone.
            if moved < -1 { frame = nil; unsettled = true; return }
            if moved > 1 {
                unsettled = true
                if let rest { frame = CGRect(x: raw.minX, y: rest.minY, width: raw.width, height: rest.height) }
                return
            }
        }
        // Grown under the cursor: the real Dock is the smaller one, and the icons fall back soon.
        if prefs.magnifies, let frame, raw.insetBy(dx: -8, dy: -8).contains(cursor), raw.maxY >= frame.maxY { return }
        guard Self.same(raw, before) else { unsettled = true; return }
        rest = raw
        if frame.map({ !Self.same($0, raw) }) ?? true { frame = raw }
    }

    /// An estimate: known to be either out or not.
    mutating func guess(_ f: CGRect?, screen s: CGRect?) {
        last = nil; rest = nil; unsettled = false
        if let s { screen = s }
        if let f, let frame, Self.same(f, frame) { return }
        frame = f
    }

    /// Nothing seen for a while (locked, hidden animal): an auto-hiding Dock has surely gone.
    mutating func forget() { last = nil; unsettled = false; frame = nil }

    /// Screens were connected, removed or changed.
    mutating func keep(only screens: [CGRect]) {
        guard let s = screen, !screens.contains(s) else { return }
        self = DockTrack()
    }

    static func same(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 2 && abs(a.maxX - b.maxX) < 2 && abs(a.maxY - b.maxY) < 1
    }

    /// The screen at whose edge the Dock is, also when it is hidden just outside of it.
    static func screen(of dock: CGRect, edge: DockPrefs.Edge, in screens: [CGRect]) -> CGRect? {
        let reach = min(dock.width, dock.height) + 40
        func gap(_ s: CGRect) -> CGFloat {
            switch edge {
            case .bottom: dock.midX >= s.minX && dock.midX <= s.maxX ? abs(dock.midY - s.minY) : .infinity
            case .left: dock.midY >= s.minY && dock.midY <= s.maxY ? abs(dock.midX - s.minX) : .infinity
            case .right: dock.midY >= s.minY && dock.midY <= s.maxY ? abs(dock.midX - s.maxX) : .infinity
            }
        }
        return screens.min { gap($0) < gap($1) }.flatMap { gap($0) <= reach ? $0 : nil }
    }

    /// Accessibility and the window list count from the top left of the main screen, Cocoa from its bottom left.
    static func flip(_ r: CGRect, mainHeight h: CGFloat) -> CGRect {
        CGRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height)
    }

    // MARK: Without the permission

    /// What the preferences and the running apps say about the length of the Dock.
    struct Contents: Equatable, Sendable {
        /// Pinned apps and folders, spacers count half.
        var pinned: CGFloat = 0
        /// Running (or shown recent) apps that are not pinned.
        var others: CGFloat = 0
    }

    /// Centred, one tile per item plus Finder and Trash (formula and paddings measured in iSnow).
    /// `out`: the screen an auto-hiding Dock is out on.
    static func estimate(_ c: Contents, prefs: DockPrefs, screens: [ScreenInfo], out: CGRect?) -> (frame: CGRect?, screen: CGRect?) {
        switch prefs.edge {
        case .left: return (nil, screens.first { $0.visible.minX - $0.frame.minX > 20 }?.frame)
        case .right: return (nil, screens.first { $0.frame.maxX - $0.visible.maxX > 20 }?.frame)
        case .bottom: break
        }
        let screen: CGRect, height: CGFloat
        if prefs.autohides {
            guard let out else { return (nil, nil) }
            screen = out; height = prefs.tile + 20
        } else {
            guard let s = screens.first(where: { $0.visible.minY - $0.frame.minY > 20 }) else { return (nil, nil) }
            screen = s.frame; height = s.visible.minY - s.frame.minY
        }
        let tile = min(prefs.tile, max(8, height - 20))         // a full Dock shrinks
        let width = min((2 + c.pinned + c.others) * tile * 1.12 + (c.others > 0 ? 1 : 0.5) * tile + 24, screen.width)
        return (CGRect(x: screen.midX - width / 2, y: screen.minY + 2, width: width, height: height - 2), screen)
    }

    /// The estimate takes an auto-hiding Dock for out when its window is on screen. A Dock that seems to be out for
    /// long without the cursor is probably not: better an animal in front of a Dock than one standing in the air.
    static func believable(now: Double, listedSince: Double?, lastNear: Double) -> Bool {
        guard let listedSince else { return true }
        return now - max(listedSince, lastNear) < 5
    }

    // MARK: How often to look

    /// An auto-hiding Dock comes out when the cursor is at the edge, and goes when it leaves.
    static func near(_ cursor: CGPoint, frame: CGRect?, screens: [CGRect]) -> Bool {
        if let f = frame { return f.insetBy(dx: -30, dy: -14).contains(cursor) || cursor.y < f.minY && cursor.x > f.minX && cursor.x < f.maxX }
        return screens.contains { $0.insetBy(dx: -1, dy: -1).contains(cursor) && cursor.y < $0.minY + 6 }
    }

    /// Seconds until the next tick. `since`: how long the cursor and the Dock have been as they are.
    /// `far`: the cursor is nowhere near the edge and needs a moment to get there.
    static func pause(autohides: Bool, unsettled: Bool, near: Bool, far: Bool = false, out: Bool, since: Double) -> Double {
        if unsettled { return 0.08 }
        guard autohides else { return 3 }
        // Something is about to happen, but not for ever: the cursor may rest at the edge of a screen without a Dock.
        if near != out, since < 2.5 { return 0.08 }
        return far && !out ? 1 : 0.3
    }

    static func far(_ cursor: CGPoint, screens: [CGRect]) -> Bool {
        !screens.contains { $0.insetBy(dx: -1, dy: -1).contains(cursor) && cursor.y < $0.minY + 250 }
    }
}
