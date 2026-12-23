import Foundation
import PetArt
import PetCore
import Testing
@testable import Loppy

@Suite(.serialized) @MainActor struct MovingTests {
    @Test func aPetMovesToAnotherMac() throws {
        let one = Bench(), two = Bench()
        one.model.start(); two.model.start()
        try one.adopt("Evička", Samples.lop)
        one.pet.change { $0.appearance.outfit = Outfit(neck: .collar, hat: .bow); $0.height = 101; $0.showsName = true; $0.activity = .playful }
        one.live(minutes: 30)
        let file = one.folder.appending(path: "Evička.loppy")
        try PetFile.data(one.pet.saved).write(to: file)
        #expect(try Data(contentsOf: file).count < 10_000)
        #expect(PetFile.bringIn(file, two.model) == nil)
        #expect(two.pet.saved == one.pet.saved && two.disk == one.pet.saved)
        #expect(one.model.pets.count == 1)
    }

    @Test func filesThatAreNoPets() throws {
        let b = Bench(); b.model.start()
        try FileManager.default.createDirectory(at: b.folder, withIntermediateDirectories: true)
        let f = b.folder.appending(path: "x.loppy")
        func problem(_ d: Data) throws -> String? { try d.write(to: f); return PetFile.bringIn(f, b.model) }
        let good = try PetFile.data(SavedPet(name: "Rex", appearance: Samples.standard(.dog)))
        #expect(try problem(Data()) != nil && problem(Data("hello".utf8)) != nil && problem(Data(repeating: 32, count: PetFile.limit) + good) != nil)
        let text = String(decoding: good, as: UTF8.self)
        #expect(throws: PetFile.Problem.newer) { try PetFile.read(Data(text.replacingOccurrences(of: "\"version\" : 2", with: "\"version\" : 3").utf8)) }
        #expect(throws: PetFile.Problem.notAPet) { try PetFile.read(Data(text.replacingOccurrences(of: "\"Rex\"", with: "\"  \"").utf8)) }
        #expect(PetFile.bringIn(b.folder, b.model) != nil && PetFile.bringIn(b.folder.appending(path: "none.loppy"), b.model) != nil)
        #expect(b.model.pets.isEmpty)
        // Wild values are put right.
        let wild = text.replacingOccurrences(of: "\"Rex\"", with: "\"\(String(repeating: "x", count: 5000))\"").replacingOccurrences(of: "\"height\" : 72", with: "\"height\" : 9e99")
        let p = try PetFile.read(Data(wild.utf8))
        #expect(p.name.count == 60 && p.height == 120)
    }

    @Test func aFullHouseTakesNobodyIn() throws {
        let b = Bench(); b.model.start()
        for i in 0..<AppModel.limit { try b.adopt("\(i)") }
        let f = b.folder.appending(path: "x.loppy")
        try PetFile.data(b.pet.saved).write(to: f)
        #expect(PetFile.bringIn(f, b.model) != nil && b.model.pets.count == AppModel.limit)
    }

    @Test func namesOfFiles() {
        func t(_ n: String) -> String { PetFile.title(SavedPet(name: n, appearance: Samples.standard(.cat))) }
        #expect(t("Evička") == "Evička" && t("a/b:c") == "a-b-c" && t(".x") == "_.x")
    }

    @Test func aTreatFeedsALittle() throws {
        let b = Bench(); b.model.start(); try b.adopt()
        b.live(minutes: 120)
        let was = b.pet.life.vitals.food
        b.model.play(b.pet) { $0.snack() }
        #expect(abs(b.pet.life.vitals.food - was - 10) < 0.01 && b.disk?.life == b.pet.life)
    }

    @Test func theHatComesAndGoesWithTheDay() throws {
        let b = Bench(); b.model.start(); try b.adopt()
        let c = Calendar.current
        b.model.today = c.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 9))!
        #expect(b.controller?.shownLook?.outfit.hat == .santa && b.pet.saved.appearance.outfit.isEmpty)
        b.model.today = c.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 9))!
        #expect(b.controller?.shownLook?.outfit.hat == Outfit.Hat.none)
    }
}
