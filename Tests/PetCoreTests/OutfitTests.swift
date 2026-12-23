import Foundation
import Testing
@testable import PetCore

private var prague: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Prague")!; return c }
private func day(_ y: Int, _ m: Int, _ d: Int) -> Date { prague.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }

@Test func decemberIsChristmasAndTheDayItMovedInComesFirst() {
    func on(_ d: Date, _ since: Date?) -> Feast? { Feast.on(d, since: since, calendar: prague) }
    #expect(on(day(2026, 12, 1), nil) == .christmas && on(day(2026, 12, 31), nil) == .christmas)
    #expect(on(day(2026, 11, 30), nil) == nil && on(day(2027, 1, 1), nil) == nil)
    let since = day(2026, 12, 23)
    #expect(on(since, since) == .christmas)                             // it has only just come
    #expect(on(day(2027, 12, 23), since) == .anniversary(1) && on(day(2029, 12, 23), since) == .anniversary(3))
    #expect(on(day(2027, 12, 22), since) == .christmas && on(day(2025, 12, 23), since) == .christmas)
    let leap = day(2028, 2, 29)
    #expect(on(day(2029, 2, 28), leap) == .anniversary(1) && on(day(2032, 2, 29), leap) == .anniversary(4) && on(day(2032, 2, 28), leap) == nil)
}

private var plain: PetAppearance {
    PetAppearance(species: .cat, colors: [.back: PetColor(0x808080)], pattern: .solid, patternColor: PetColor(0x202020), ears: .upright, fur: .short, build: .normal, patternSeed: 1)
}

@Test func theOwnersHatStaysOnAtChristmas() {
    var p = SavedPet(name: "Micka", appearance: plain, since: day(2026, 3, 1))
    #expect(p.look(on: day(2026, 12, 24)).outfit.hat == .santa && p.look(on: day(2026, 6, 1)).outfit.isEmpty)
    #expect(p.appearance.outfit.isEmpty)                                 // dressed, not changed
    p.appearance.outfit.hat = .flower
    #expect(p.look(on: day(2026, 12, 24)).outfit.hat == .flower && p.look(on: day(2027, 3, 1)).outfit.hat == .party)
    p.celebrates = false
    #expect(p.look(on: day(2027, 3, 1)).outfit.hat == .flower)
}

@Test func anUnknownAccessoryIsLeftOutAndNothingElse() throws {
    var p = SavedPet(name: "Rex", appearance: plain)
    p.appearance.outfit = Outfit(neck: .scarf, neckColor: Outfit.blue, hat: .bow)
    let d = try JSONEncoder().encode(p)
    #expect(try JSONDecoder().decode(SavedPet.self, from: d) == p)
    let text = String(decoding: d, as: UTF8.self)
    #expect(text.contains("\"bow\""))
    let q = try JSONDecoder().decode(SavedPet.self, from: Data(text.replacingOccurrences(of: "\"bow\"", with: "\"crown\"").utf8))
    #expect(q.appearance.outfit.hat == .none && q.appearance.outfit.neck == .scarf && q.name == "Rex")
}

@Test func anOlderPetGetsTheDayItsFolderWasMade() throws {
    let f = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), store = PetStore(folder: f)
    defer { try? FileManager.default.removeItem(at: f) }
    try store.save(SavedPet(name: "Evička", appearance: plain))
    guard case .pet(let p) = store.load() else { Issue.record("not loaded"); return }
    #expect(abs(try #require(p.since).timeIntervalSinceNow) < 60)
}

@Test func aBiteIsNotAMeal() {
    var l = Life(mode: .survival, vitals: Vitals(food: 50, water: 50))
    l.snack()
    #expect(l.vitals.food == 60 && l.vitals.water == 50)
    var i = Life(); i.snack()
    #expect(i.vitals.food == 100)
}
