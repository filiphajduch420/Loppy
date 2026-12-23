import AppKit
import PetArt
import PetCore
import PetPhoto
import Testing
import UniformTypeIdentifiers
@testable import Loppy

private func same(_ a: PetColor, _ b: PetColor) -> Bool { abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b) < 0.02 }

/// With real pictures, seen by Vision.
@Suite(.serialized) @MainActor struct DraftTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "loppy-photos-\(UUID().uuidString)")

    private func ready(_ d: PetDraft) async -> Bool { await eventually(30) { !d.photos.isBusy } }

    private var special: PetAppearance {
        var l = Samples.standard(.rabbit)
        l.fur = .long; l.build = .round; l.pattern = .patches; l.patternSeed = 42
        return l
    }

    // MARK: Photos and the look

    @Test func editingOnlyCompares() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let d = PetDraft(special, height: 100, isEditing: true)
        d.photos.add([try Pictures.write([Samples.dutch], to: folder)])
        #expect(await ready(d))
        #expect(d.photos.readings.count == 1 && d.look.look == special && d.fromPhotos != special)

        d.usePhotos()
        #expect(d.look.look == d.fromPhotos && d.look.look.colors != special.colors)
        #expect(d.look.look.fur == .long && d.look.look.build == .round && d.look.look.patternSeed == 42 && d.look.look.ears == special.ears)
        #expect(d.height == 100)

        // The only photo goes away: the animal looks as before, except for what was changed by hand since.
        d.look.pick(PetColor(0x102030), for: .eyes)
        d.photos.remove(d.photos.photos[0])
        var expected = special; expected.colors[.eyes] = PetColor(0x102030)
        #expect(d.look.look == expected)
    }

    @Test func addingFollowsThePhotos() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let d = PetDraft(Samples.standard(.rabbit)), before = d.look.look
        d.look[\.fur] = .long; d.look[\.build] = .chubby
        d.photos.add([try Pictures.write([Samples.dutch], to: folder)])
        #expect(await ready(d))
        #expect(d.look.look.colors != before.colors && d.look.look.fur == .long && d.look.look.build == .chubby && d.look.look.patternSeed == before.patternSeed)
        d.photos.remove(d.photos.photos[0])
        #expect(d.look.look.colors == before.colors && d.look.look.fur == .long)
    }

    // MARK: The large photo

    @Test func choosesAnotherObjectAndCorrectsPoints() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let d = PetDraft(Samples.standard(.rabbit))
        d.photos.add([try Pictures.write([Samples.dutch, Samples.agouti], to: folder)])
        #expect(await ready(d))
        #expect(d.photos.hasChoice && d.photos.help != nil)
        let first = d.look.look
        d.photos.open(d.photos.photos[0])
        let e = try #require(d.photos.opened)
        await e.load()
        #expect(e.candidates.count == 2 && e.points.count == PhotoPoint.Part.allCases.count && !e.isCorrected)
        let other = try #require(e.candidates.first { $0.id != e.scan?.chosen })
        e.choose(at: CGPoint(x: other.box.midX, y: other.box.midY))
        #expect(await eventually { e.scan?.chosen == other.id && d.look.look.colors != first.colors })

        // A point follows the mouse, stays inside the photo, and comes back to where it was.
        let chosen = d.look.look
        e.place(.back, at: CGPoint(x: 5, y: -3)); #expect(e.position(.back) == CGPoint(x: 1, y: 0))
        e.setVisible(.back, false); #expect(e.position(.back) == nil && e.isCorrected)
        e.setVisible(.back, true); #expect(e.position(.back) == CGPoint(x: 1, y: 0))
        #expect(await eventually { d.look.look != chosen })
        e.reset(); #expect(!e.isCorrected)
        #expect(await eventually { d.look.look == chosen })
        e.setVisible(.tail, false)
        e.done()
        #expect(d.photos.opened == nil && !d.photos.hasChoice)
        #expect(await eventually { d.photos.photos[0].points != nil })

        // Opened again it is as it was left, and Cancel takes back only what came after.
        let left = d.look.look
        d.photos.open(d.photos.photos[0])
        let again = try #require(d.photos.opened)
        await again.load()
        #expect(again.scan?.chosen == other.id && again.position(.tail) == nil)
        again.place(.back, at: again.position(.nose))
        #expect(await eventually { d.look.look != left })
        again.cancel()
        #expect(d.look.look == left && d.photos.opened == nil)
    }

    @Test func goesOnWithoutAnAnimal() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let d = PetDraft(Samples.standard(.rabbit)), before = d.look.look
        let url = try Pictures.write([], to: folder)
        d.photos.add([url])
        #expect(await ready(d))
        #expect(d.photos.hasNothing && d.photos.readings.isEmpty && d.look.look == before)
        try FileManager.default.removeItem(at: url)     // the small copy has to do
        d.photos.open(d.photos.photos[0])
        let e = try #require(d.photos.opened)
        await e.load()
        #expect(e.scan?.hasMask == false && e.candidates.isEmpty)
        e.place(.back, at: CGPoint(x: 0.5, y: 0.5))
        #expect(await eventually { d.photos.readings.count == 1 && d.look.look.colors != before.colors })
        e.cancel()
        #expect(d.photos.hasNothing && d.look.look == before)
    }

    // MARK: What is taken as a photo

    @Test func neverOpensAWebAddress() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let web = URL(string: "https://example.invalid/cat.jpg")!
        #expect(PhotoTray.open(.file(web)) == nil)
        let t = PhotoTray()
        t.add([web]); #expect(t.photos.isEmpty && t.refusedLink && t.help != nil)
        #expect(await PhotoDrop.sources([NSItemProvider(object: web as NSURL)]).count == 1)

        // The picture itself, as a browser gives it along.
        let data = try Data(contentsOf: try Pictures.write([Samples.dutch], to: folder))
        let i = NSItemProvider(object: web as NSURL)
        i.registerDataRepresentation(for: .png, visibility: .all) { $0(data, nil); return nil }
        t.add(await PhotoDrop.sources([i]))
        #expect(t.photos.count == 1 && !t.refusedLink)
        #expect(await eventually(30) { !t.isBusy })
        #expect(t.readings.count == 1 && t.photos[0].source == nil)
        let size = t.photos[0].picture.map { max($0.width, $0.height) }
        #expect(size == PhotoTray.pictureSize)
    }

    @Test func fiveAtMostAndUnreadableOnes() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let bad = folder.appending(path: "note.jpg"); try Data("no picture".utf8).write(to: bad)
        let t = PhotoTray()
        t.add(Array(repeating: bad, count: 9))
        #expect(t.photos.count == PhotoTray.limit && t.isFull)
        #expect(await eventually { !t.isBusy })
        #expect(t.hasUnreadable && t.readings.isEmpty)
        t.open(t.photos[0]); #expect(t.opened == nil)
    }

    // MARK: Type and size

    @Test func aTypeBringsItsSize() {
        let d = PetDraft(Samples.standard(.dog)), coat = d.look.look.colors
        d.choose(.dogLarge)
        #expect(d.look.look.kind == .dogLarge && d.height == BodyKind.dogLarge.traits.height && d.look.look.colors == coat)
        d.start(with: Samples.all(.dog)[1])                 // another coat keeps the type
        #expect(d.look.look.kind == .dogLarge && same(d.look.look[.back], Samples.all(.dog)[1][.back]))
        d.setHeight(50); d.choose(.dogSmall)
        #expect(d.look.look.kind == .dogSmall && d.height == 50)
    }

    /// A clear breed brings its body along, but never over what the owner chose.
    @Test func aClearGuessComesSecond() {
        let old = Samples.standard(.dog)
        var new = old; new.take(.dogSpitz); new.colors[.back] = PetColor(0x111111)
        var d = LookDraft(old)
        d.rebase(from: old, to: new); #expect(d.look.kind == .dogSpitz)
        d = LookDraft(old); d[\.build] = .round; d[\.shape.legs] = .short
        d.rebase(from: old, to: new)
        #expect(d.look.build == .round && d.look.shape.legs == .short && d.look.shape.tail == .curled && d.look.fur == .long)
        d = LookDraft(old); d.take(.dogMedium)          // the usual one, chosen on purpose
        d.rebase(from: old, to: new, keepsBody: true)
        #expect(d.look.kind == .dogMedium && d.look[.back] == PetColor(0x111111))
    }

    @Test func editingKeepsTheSize() {
        let e = PetDraft(Samples.standard(.cat), height: 100, isEditing: true)
        e.choose(.catShortLegged); #expect(e.height == 100)
    }

    @Test func everyBreedHasAName() { for b in PhotoAnalyzer.breeds { #expect(Breed.name(b) != nil, "\(b)") } }
}
