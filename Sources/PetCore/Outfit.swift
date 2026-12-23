import Foundation

/// What the animal wears. Part of its appearance, so that every picture of it shows the same.
public struct Outfit: Codable, Hashable, Sendable {
    public enum Neck: String, Codable, CaseIterable, Sendable { case none, collar, scarf, bandana, bowTie }
    public enum Hat: String, Codable, CaseIterable, Sendable { case none, santa, beanie, party, bow, flower }

    public var neck: Neck
    public var neckColor: PetColor
    public var hat: Hat
    public var hatColor: PetColor

    public static let red = PetColor(0xD9453F), blue = PetColor(0x3F7FD1)
    public static let colors = [red, PetColor(0xEE8A3C), PetColor(0xF2C14B), PetColor(0x4FA66A), blue, PetColor(0x8A63C9), PetColor(0xEC84B0), PetColor(0x3B3E4A)]

    public init(neck: Neck = .none, neckColor: PetColor = Outfit.red, hat: Hat = .none, hatColor: PetColor = Outfit.red) {
        self.neck = neck; self.neckColor = neckColor; self.hat = hat; self.hatColor = hatColor
    }

    public var isEmpty: Bool { neck == .none && hat == .none }

    /// Something a later version has thought of is simply not worn: no reason to lose the animal over a hat.
    public init(from d: any Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self), plain = Outfit()
        neck = (try? c.decode(Neck.self, forKey: .neck)) ?? plain.neck
        neckColor = (try? c.decode(PetColor.self, forKey: .neckColor)) ?? plain.neckColor
        hat = (try? c.decode(Hat.self, forKey: .hat)) ?? plain.hat
        hatColor = (try? c.decode(PetColor.self, forKey: .hatColor)) ?? plain.hatColor
    }
}

/// Days on which the animals dress up by themselves.
public enum Feast: Equatable, Sendable {
    case christmas
    /// So many years since it moved in.
    case anniversary(Int)

    public static func on(_ day: Date, since: Date?, calendar: Calendar = .current) -> Feast? {
        if let since, let n = anniversary(day, since: since, calendar: calendar) { return .anniversary(n) }
        return calendar.dateComponents([.month], from: day).month == 12 ? .christmas : nil
    }

    private static func anniversary(_ day: Date, since: Date, calendar: Calendar) -> Int? {
        let years = calendar.component(.year, from: day) - calendar.component(.year, from: since)
        // Moved in on 29 February: celebrated on the 28th when there is no 29th.
        guard years > 0, let then = calendar.date(byAdding: .year, value: years, to: since) else { return nil }
        return calendar.isDate(then, inSameDayAs: day) ? years : nil
    }
}

extension SavedPet {
    public func feast(on day: Date, calendar: Calendar = .current) -> Feast? {
        celebrates ? .on(day, since: since, calendar: calendar) : nil
    }

    /// How it looks on that day. In December a hat of its own stays on; the party hat is only for one day a year.
    public func look(on day: Date, calendar: Calendar = .current) -> PetAppearance { dressed(appearance, on: day, calendar: calendar) }

    /// The same for a look that is only being tried out.
    public func dressed(_ look: PetAppearance, on day: Date, calendar: Calendar = .current) -> PetAppearance {
        var l = look
        switch feast(on: day, calendar: calendar) {
        case .anniversary: l.outfit.hat = .party
        case .christmas where l.outfit.hat == .none: l.outfit.hat = .santa; l.outfit.hatColor = Outfit.red
        default: break
        }
        return l
    }
}
