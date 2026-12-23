/// Why the animal is not on the desktop right now. The reasons overlap (locked while a film covers the screen,
/// unlocked before the display is on …), so each one comes and goes on its own.
struct Absence: OptionSet, Equatable {
    let rawValue: Int
    /// Hidden by the owner.
    static let user = Absence(rawValue: 1)
    static let locked = Absence(rawValue: 2)
    static let displayOff = Absence(rawValue: 4)
    static let sleeping = Absence(rawValue: 8)
    /// Another user is in front.
    static let session = Absence(rawValue: 16)
    /// A full-screen Space is in front.
    static let occluded = Absence(rawValue: 32)
    /// Password, Touch ID, Apple Pay (see `SecureWatch`).
    static let secure = Absence(rawValue: 64)
    /// An app covers the screen on its own, without a full-screen Space.
    static let covered = Absence(rawValue: 128)

    /// Behind the windows of apps. The Dock is still watched: when it slides out, the animal comes out on top of it.
    static let buried = Absence(rawValue: 256)

    /// Only true while somebody looks.
    static let watched: Absence = [.secure, .covered, .buried]
    /// The windows are taken off the screen. For the others they stay: only a window that is there is told when
    /// it can be seen again.
    var takesWindowsAway: Bool { !isDisjoint(with: [.user, .secure, .covered]) }
    /// Nothing but looking can end this absence, or there is none.
    var needsLookout: Bool { isSubset(of: Self.watched) }
    var needsDock: Bool { isSubset(of: .buried) }

    var names: [String] {
        let all: [(Absence, String)] = [(.user, "hidden"), (.locked, "locked"), (.displayOff, "display off"), (.sleeping, "sleeping"),
            (.session, "another user"), (.occluded, "not visible"), (.secure, "authorization UI"), (.covered, "screen covered"), (.buried, "behind windows")]
        return all.filter { contains($0.0) }.map(\.1)
    }

    /// Returns whether anything changed. What was only seen by looking is forgotten when nobody looks any more;
    /// occlusion says nothing about a window that is off the screen.
    mutating func set(_ r: Absence, _ on: Bool) -> Bool {
        let before = self
        if on { insert(r) } else { subtract(r) }
        if !needsLookout { subtract(Self.watched) }
        if takesWindowsAway { subtract([.occluded, .buried]) }
        return self != before
    }
}
