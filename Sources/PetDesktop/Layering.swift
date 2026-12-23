import CoreGraphics

/// Whether the animal is in front of or behind the windows of apps. On the ground it lives on the desktop, so
/// windows cover it. The Dock is in front of windows, and so is whoever stands on it. Pure decisions; all
/// rectangles in Cocoa coordinates.
enum Layering {
    /// - `was`: whether it is in front now. In the air it stays as it was: let go by the mouse or left without its Dock
    ///   it falls in front, coming in from above it falls behind. On the ground it then goes where it belongs.
    static func isInFront(from: CGPoint, to: CGPoint, dock: CGRect?, ground: CGFloat, was: Bool) -> Bool {
        if isOn(dock, from) || isOn(dock, to) { return true }
        return from.y > ground + 1 && was
    }

    static func isOn(_ dock: CGRect?, _ p: CGPoint) -> Bool {
        guard let d = dock else { return false }
        return abs(p.y - d.maxY) < 1 && p.x > d.minX - 1 && p.x < d.maxX + 1
    }

    static func touches(_ r: CGRect, _ windows: [CGRect]) -> Bool { windows.contains { $0.intersects(r) } }

    /// The nearest place where a covered animal could be seen: on the Dock, or on the ground beside the windows.
    /// `half`, `height`: its size. nil when there is none.
    static func freeSpot(near x: CGFloat, half: CGFloat, height: CGFloat, windows: [CGRect], dock: CGRect?, screen s: CGRect) -> CGFloat? {
        var spots: [CGFloat] = []
        if let d = dock, d.width > 2 * half { spots.append(min(d.maxX - half, max(d.minX + half, x))) }
        // Walk along the ground from window to window. Behind the Dock there is no ground.
        var walls = windows.filter { $0.minY < s.minY + height / 2 && $0.maxY > s.minY }.map { ($0.minX, $0.maxX) }
        if let d = dock { walls.append((d.minX, d.maxX)) }
        walls.append((s.maxX, .infinity))
        var from = s.minX
        for (a, b) in walls.sorted(by: { $0.0 < $1.0 }) {
            let to = min(a, s.maxX)
            if to - from >= 2 * half { spots.append(min(to - half, max(from + half, x))) }
            from = max(from, b)
        }
        return spots.min { abs($0 - x) < abs($1 - x) }
    }
}
