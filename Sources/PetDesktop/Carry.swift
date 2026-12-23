import CoreGraphics

/// Where the animal hangs while it is carried.
enum Carry {
    /// `mouse` holds it by the scruff, `hold` above its feet. The way it was grabbed (`grab`: feet minus mouse at
    /// the start) fades out with each move, so it does not jump into the hand. Never leaves the screen: not
    /// sideways, not below, and the head stays under the menu bar.
    static func feet(mouse: CGPoint, grab: inout CGPoint, hold: CGFloat, half: CGFloat, height: CGFloat, screen s: CGRect) -> CGPoint {
        grab.x *= 0.8
        grab.y += (-hold - grab.y) * 0.2
        return keep(CGPoint(x: mouse.x + grab.x, y: mouse.y + grab.y), half: half, height: height, screen: s)
    }

    static func keep(_ p: CGPoint, half: CGFloat, height: CGFloat, screen s: CGRect) -> CGPoint {
        CGPoint(x: min(s.maxX - half, max(s.minX + half, p.x)), y: min(max(s.minY, s.maxY - height - 30), max(s.minY, p.y)))
    }
}
