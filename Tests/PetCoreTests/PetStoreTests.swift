import Foundation
import Testing
@testable import PetCore

/// A folder of its own for each test, removed afterwards.
private func withStore(_ body: (PetStore) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "loppy-tests-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(PetStore(folder: folder))
}
private func write(_ text: String, _ s: PetStore) throws {
    try FileManager.default.createDirectory(at: s.folder, withIntermediateDirectories: true)
    try Data(text.utf8).write(to: s.file)
}

private let look = PetAppearance(species: .cat, colors: [.back: PetColor(0x804020), .eyes: PetColor(0x40A060)], pattern: .tabby,
                                 patternColor: PetColor(0x301808), ears: .upright, fur: .long, build: .chubby, patternSeed: .max)

/// Exactly what the prototype wrote; `extra` stands for the two keys it got later.
private func version1(_ extra: String = "") -> String {
    """
    {
      "appearance" : {
        "build" : "normal",
        "colors" : {
          "back" : { "b" : 0.5, "g" : 0.625, "r" : 0.75 },
          "ears" : { "b" : 0.25, "g" : 0.25, "r" : 0.25 }
        },
        "ears" : "floppy",
        "fur" : "short",
        "pattern" : "points",
        "patternColor" : { "b" : 0.125, "g" : 0.25, "r" : 0.375 },
        "patternSeed" : 7,
        "species" : "rabbit"
      },\(extra)
      "name" : "Ušák",
      "version" : 1
    }
    """
}

@Test func savesAndLoadsEverything() throws {
    try withStore { s in
        #expect(s.load() == .none)
        var life = Life(mode: .survival)
        life.advance(active: 12_345)
        let p = SavedPet(name: "Micka „Žlutá“ 🐈", appearance: look, height: 101.5, showsName: true, activity: .playful, life: life,
                         since: Date(timeIntervalSinceReferenceDate: 800_000_000), celebrates: false)
        try s.save(p)
        #expect(s.load() == .pet(p))
        try s.delete()
        try s.delete()
        #expect(s.load() == .none)
    }
}

@Test func opensFilesOfThePrototype() throws {
    try withStore { s in
        try write(version1(), s)
        guard case .pet(let p) = s.load() else { Issue.record("not loaded"); return }
        #expect(p.name == "Ušák" && p.appearance.species == .rabbit && p.appearance.ears == .floppy && p.appearance.patternSeed == 7)
        #expect(p.appearance[.back] == PetColor(r: 0.75, g: 0.625, b: 0.5))
        #expect(p.height == 72 && !p.showsName && p.activity == .normal && p.life == Life())

        try write(version1(#" "height" : 96, "showsName" : true, "#), s)
        guard case .pet(let q) = s.load() else { Issue.record("not loaded"); return }
        #expect(q.height == 96 && q.showsName)
        try s.save(q)
        #expect(s.load() == .pet(q))
        #expect(try String(contentsOf: s.file, encoding: .utf8).contains("\"version\" : 2"))
    }
}

@Test func brokenFilesAreKept() throws {
    try withStore { s in
        let bad = ["", "{ \"version\": 2, \"name\": ", "[]", "{\"version\":2}", version1().replacingOccurrences(of: "rabbit", with: "dragon")]
        for (i, text) in bad.enumerated() {
            try write(text, s)
            guard case .broken(let url) = s.load() else { Issue.record("\(text) was not reported"); return }
            #expect(url.lastPathComponent == (i == 0 ? "pet.json.broken" : "pet.json.broken-\(i + 1)"))
            #expect(s.load() == .none, "set aside")
        }
        try s.save(SavedPet(name: "A", appearance: look))
        for (i, text) in bad.enumerated() {
            let name = i == 0 ? "pet.json.broken" : "pet.json.broken-\(i + 1)"
            #expect(try Data(contentsOf: s.folder.appending(path: name)) == Data(text.utf8))
        }
    }
}

@Test func newerFilesAreLeftAlone() throws {
    try withStore { s in
        let text = #"{ "version" : 3, "pets" : [ "something else" ] }"#
        try write(text, s)
        #expect(s.load() == .newer)
        #expect(throws: PetStore.Failure.self) { try s.save(SavedPet(name: "A", appearance: look)) }
        #expect(throws: PetStore.Failure.self) { try s.delete() }
        #expect(try String(contentsOf: s.file, encoding: .utf8) == text)
        #expect(try FileManager.default.contentsOfDirectory(atPath: s.folder.path) == ["pet.json"])
    }
}

@Test func valuesOutOfRangeAreCorrected() throws {
    try withStore { s in
        try write(version1(#" "height" : 900, "life" : { "mode" : "survival", "vitals" : { "food" : 500, "water" : -3, "health" : 50, "isDead" : false } }, "#), s)
        guard case .pet(let p) = s.load() else { Issue.record("not loaded"); return }
        #expect(p.height == 120 && p.life.vitals == Vitals(food: 100, water: 0, health: 50) && p.life.mode == .survival)
    }
}

/// Wrong permissions, for example after moving to a new Mac: the animal must be there again once they are right.
@Test func aFileThatCannotBeReadStaysWhereItIs() throws {
    try withStore { s in
        let p = SavedPet(name: "Test", appearance: look, since: Date(timeIntervalSinceReferenceDate: 800_000_000))
        try s.save(p)
        let fm = FileManager.default
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: s.file.path)
        #expect(s.load() == .unreadable)
        #expect(throws: PetStore.Failure.unreadable) { try s.save(p) }
        #expect(throws: PetStore.Failure.unreadable) { try s.delete() }
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: s.file.path)
        #expect(s.load() == .pet(p))
    }
}

@Test func everyReadyMadeBodyIsDifferentAndFits() {
    for s in Species.allCases {
        for k in BodyKind.all(s) {
            var l = look; l.species = s; l.take(k)
            #expect(l.kind == k && l.colors == look.colors)
            #expect(SavedPet.heights.contains(k.traits.height))
        }
    }
    #expect(Set(Species.allCases.flatMap(BodyKind.all)) == Set(BodyKind.allCases))
}
