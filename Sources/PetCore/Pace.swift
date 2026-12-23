import CoreGraphics

/// How a species gets about, at scale 1.
struct Pace {
    /// Hops, or walks at a steady speed.
    var hops: Bool
    /// Points per second on foot.
    var speed: CGFloat = 0
    /// The leap of joy leaves the ground, a stretch or a chase after the own tail does not.
    var specialApex: CGFloat = 0
    var specialDuration: Double

    static func of(_ s: Species) -> Pace {
        switch s {
        case .rabbit: Pace(hops: true, specialApex: 30, specialDuration: 0.8)
        case .cat: Pace(hops: false, speed: 55, specialDuration: 2.2)
        case .dog: Pace(hops: false, speed: 75, specialDuration: 1.8)
        }
    }

    static let walk = 1.0...4.0, weakWalk = 1.5...3.0        // seconds without a break
    static let hop: ClosedRange<CGFloat> = 34...52, weakHop: ClosedRange<CGFloat> = 14...22
    static let hopTime = 0.46, weakHopTime = 0.8
    static let weakSpeed: CGFloat = 0.45
    static let fade = 0.6
    /// Running after a ball or another animal.
    static let rush: CGFloat = 2.1, rushHopTime = 0.36, rushHop: ClosedRange<CGFloat> = 56...78
}

/// How the time is divided. Rests are drawn at random; what an outing costs in rest keeps the share of motion.
struct Temper {
    /// The share of time in motion.
    var motion: Double
    /// Hops, or walks in one go.
    var hops: ClosedRange<Int>, walks: ClosedRange<Int>
    /// Seconds without any attention after which it sleeps longer, and for how long.
    var quiet: Double, longSleep: ClosedRange<Double>
    var nap: ClosedRange<Double>
    /// With Reduce Motion: the chance that it turns up elsewhere after a rest.
    var relocates: Double

    /// The same animal when it is tired: 0 by day, 1 at night.
    func drowsy(_ d: Double) -> Temper {
        guard d > 0 else { return self }
        func longer(_ r: ClosedRange<Double>) -> ClosedRange<Double> { r.lowerBound * (1 + d)...r.upperBound * (1 + d) }
        var t = self
        t.motion *= 1 - 0.55 * d; t.relocates *= 1 - 0.55 * d
        t.quiet /= 1 + 2 * d; t.longSleep = longer(longSleep); t.nap = longer(nap)
        return t
    }

    static func of(_ a: Activity) -> Temper {
        switch a {
        case .calm: Temper(motion: 0.15, hops: 3...8, walks: 1...2, quiet: 240, longSleep: 90...180, nap: 25...60, relocates: 0.06)
        case .normal: Temper(motion: 0.30, hops: 4...12, walks: 1...3, quiet: 360, longSleep: 75...150, nap: 25...60, relocates: 0.12)
        case .playful: Temper(motion: 0.50, hops: 6...16, walks: 2...4, quiet: 600, longSleep: 60...100, nap: 15...30, relocates: 0.2)
        }
    }
}
