import CoreGraphics

/// Where an animal can stand: the bottom of the screen and the top of the Dock.
struct Ground {
    let screen: CGRect
    /// Cut to the screen; nil when it is not a surface to walk on.
    let dock: CGRect?
    let half: CGFloat

    init(_ w: PetWorld, half: CGFloat) {
        screen = w.screen; self.half = half
        // At the side, hidden, on another screen or too short to stand on: as if it were not there.
        if let d = w.dock?.intersection(w.screen), !d.isNull, d.width > half * 3, d.width > d.height, d.maxY > w.screen.minY + 8 {
            dock = d
        } else { dock = nil }
    }

    private func isOnDock(_ x: CGFloat) -> Bool {
        guard let d = dock else { return false }
        return x > d.minX - half * 0.6 && x < d.maxX + half * 0.6
    }

    func height(at x: CGFloat) -> CGFloat { isOnDock(x) ? dock!.maxY : screen.minY }

    /// The nearest standing place at or around `x`: on the Dock or beside it, never half over its edge.
    func place(_ x: CGFloat) -> CGPoint {
        let s = screen
        var x = min(s.maxX - half, max(s.minX + half, x))
        if let d = dock {
            if isOnDock(x) {
                x = min(d.maxX - half * 0.7, max(d.minX + half * 0.7, x))
            } else if x > d.minX - half, x <= d.minX {
                x = max(s.minX + half, d.minX - half)
                if x > d.minX - half * 0.6 { x = d.minX + half * 0.7 }          // no room beside the Dock
            } else if x < d.maxX + half, x >= d.maxX {
                x = min(s.maxX - half, d.maxX + half)
                if x < d.maxX + half * 0.6 { x = d.maxX - half * 0.7 }
            }
            x = min(s.maxX - half, max(s.minX + half, x))
        }
        return CGPoint(x: x, y: height(at: x))
    }

    /// Everything that can be reached on foot from the standing place `x`.
    func stretch(at x: CGFloat) -> ClosedRange<CGFloat> {
        var a = screen.minX + half, b = screen.maxX - half
        if let d = dock {
            if isOnDock(x) { a = max(a, d.minX + half * 0.7); b = min(b, d.maxX - half * 0.7) }
            else if x < d.midX { b = d.minX - half }
            else { a = d.maxX + half }
        }
        // A gap just wide enough to stand in, or a screen that is hardly there.
        return min(a, x)...max(b, x)
    }
}
