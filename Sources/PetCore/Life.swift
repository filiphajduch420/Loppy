import Foundation

public enum LifeMode: String, Codable, CaseIterable, Sendable { case immortal, survival }

/// What the owner can serve.
public enum Treat: String, Codable, CaseIterable, Sendable { case food, water }

public enum LifeAlert: String, CaseIterable, Sendable { case hungry, thirsty, ill, died }

public struct Vitals: Codable, Equatable, Sendable {
    /// All 0...100.
    public var food, water, health: Double
    public var isDead: Bool
    public init(food: Double = 100, water: Double = 100, health: Double = 100, isDead: Bool = false) {
        self.food = food; self.water = water; self.health = health; self.isDead = isDead
    }
}

/// Hunger, thirst and health. Knows no clock: whoever owns it reports active time.
public struct Life: Codable, Equatable, Sendable {
    /// Every number of the survival mode. Times are active seconds.
    public enum Rules {
        static let hour = 3600.0
        /// From 100 to 0.
        public static let foodLasts = 8 * hour, waterLasts = 6 * hour
        /// Health from 100 to 0 with one or both supplies at zero.
        public static let starvesWithoutOne = 12 * hour, starvesWithoutBoth = 6 * hour
        /// Health from 0 to 100 while both supplies are above `recoversAbove`.
        public static let recovers = 4 * hour, recoversAbove = 25.0
        public static let serving = 50.0, bite = 10.0, revived = 60.0
        /// Alerts are raised below these; an animal with health below `lowHealth` is also weak.
        public static let lowSupply = 20.0, lowHealth = 25.0
    }

    public private(set) var mode: LifeMode
    public private(set) var vitals: Vitals

    public init(mode: LifeMode = .immortal, vitals: Vitals = Vitals()) {
        func fit(_ v: Double) -> Double { v > 0 ? min(100, v) : 0 }          // also turns NaN into 0
        self.mode = mode
        self.vitals = Vitals(food: fit(vitals.food), water: fit(vitals.water), health: fit(vitals.health), isDead: vitals.isDead)
    }

    /// A file edited by hand cannot bring values out of range.
    public init(from d: any Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init(mode: try c.decode(LifeMode.self, forKey: .mode), vitals: try c.decode(Vitals.self, forKey: .vitals))
    }

    // MARK: Time

    /// `seconds` of active time have passed. The result does not depend on how the time is split up:
    /// it goes from one moment where a rate can change to the next, and is linear in between.
    public mutating func advance(active seconds: TimeInterval) {
        guard mode == .survival, seconds > 0 else { return }
        var left = seconds
        while left > 0, !vitals.isDead {
            let stretch = min(left, untilNextMark)
            move(stretch)
            left -= stretch
        }
    }

    /// A value on its way to the next level that matters.
    private struct Trend {
        var value, rate: Double
        var mark: Double?
        var time: Double { mark.map { ($0 - value) / rate } ?? .infinity }

        func after(_ t: Double) -> Double {
            guard let mark else { return min(100, max(0, value + rate * t)) }
            return t >= time ? mark : value + rate * t                      // exactly on the mark, no rounding error
        }
    }

    private func supply(_ v: Double, lasts: Double) -> Trend {
        Trend(value: v, rate: -100 / lasts, mark: [Rules.recoversAbove, Rules.lowSupply, 0].first { $0 < v })
    }
    private var food: Trend { supply(vitals.food, lasts: Rules.foodLasts) }
    private var water: Trend { supply(vitals.water, lasts: Rules.waterLasts) }

    private var health: Trend {
        let h = vitals.health, empty = [vitals.food, vitals.water].count { $0 <= 0 }
        if empty > 0 {
            return Trend(value: h, rate: -100 / (empty == 2 ? Rules.starvesWithoutBoth : Rules.starvesWithoutOne),
                         mark: h > Rules.lowHealth ? Rules.lowHealth : 0)
        }
        // With a supply between 0 and `recoversAbove` it neither suffers nor recovers.
        guard min(vitals.food, vitals.water) > Rules.recoversAbove, h < 100 else { return Trend(value: h, rate: 0) }
        return Trend(value: h, rate: 100 / Rules.recovers, mark: h < Rules.lowHealth ? Rules.lowHealth : 100)
    }

    /// Infinite only when the animal is dead or nothing moves any more, which cannot happen to a living one.
    private var untilNextMark: Double { min(food.time, water.time, health.time) }

    /// `t` is at most `untilNextMark`.
    private mutating func move(_ t: Double) {
        let h = health
        vitals = Vitals(food: food.after(t), water: water.after(t), health: h.after(t))
        vitals.isDead = h.rate < 0 && vitals.health <= 0
    }

    // MARK: Care

    /// Nothing to fill up in Immortal mode, where feeding is only for fun, and nobody to feed when it is dead.
    public mutating func serve(_ t: Treat) {
        guard mode == .survival, !vitals.isDead else { return }
        switch t {
        case .food: vitals.food = min(100, vitals.food + Rules.serving)
        case .water: vitals.water = min(100, vitals.water + Rules.serving)
        }
    }

    /// A treat is a bite, not a meal.
    public mutating func snack() {
        guard mode == .survival, !vitals.isDead else { return }
        vitals.food = min(100, vitals.food + Rules.bite)
    }

    /// Only for a dead animal; a living one would lose what it has.
    public mutating func revive() {
        guard vitals.isDead else { return }
        vitals = Vitals(food: Rules.revived, water: Rules.revived, health: Rules.revived)
    }

    /// Survival starts at 100; Immortal freezes the values and brings a dead animal back.
    public mutating func setMode(_ m: LifeMode) {
        guard m != mode else { return }                     // choosing Survival again is not a free refill
        mode = m
        switch m {
        case .survival: vitals = Vitals()
        case .immortal: revive()
        }
    }

    // MARK: State

    /// Always empty in Immortal mode. A dead animal is no longer hungry.
    public var alerts: Set<LifeAlert> {
        guard mode == .survival else { return [] }
        if vitals.isDead { return [.died] }
        var a = Set<LifeAlert>()
        if vitals.food < Rules.lowSupply { a.insert(.hungry) }
        if vitals.water < Rules.lowSupply { a.insert(.thirsty) }
        if vitals.health < Rules.lowHealth { a.insert(.ill) }
        return a
    }

    public var isWeak: Bool { mode == .survival && !vitals.isDead && vitals.health < Rules.lowHealth }
    public var isDead: Bool { mode == .survival && vitals.isDead }

    /// Active seconds until `alerts` or `isWeak` changes on its own; nil when nothing is due.
    /// A second is added to the exact moment, so that a single timer never fires just before the change.
    public var untilNextChange: TimeInterval? {
        guard mode == .survival, !vitals.isDead else { return nil }
        let margin = 1.0
        var later = self, passed = 0.0
        while !later.vitals.isDead {
            var beyond = later
            beyond.advance(active: margin)
            if beyond.alerts != alerts || beyond.isWeak != isWeak { return passed + margin }
            let t = later.untilNextMark
            later.move(t)
            passed += t
        }
        return passed + margin
    }
}
