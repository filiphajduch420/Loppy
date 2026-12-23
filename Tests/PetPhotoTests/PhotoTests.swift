import CoreGraphics
import PetCore
import Testing
import PetArt
@testable import PetPhoto

@Test func colorsSurviveTheRoundTrip() {
    for h: UInt32 in [0x000000, 0xFFFFFF, 0xB8B0AB, 0x123456, 0xFF0000] {
        let c = PetColor(h), d = OKLab(c).color
        #expect(abs(c.r - d.r) < 0.002 && abs(c.g - d.g) < 0.002 && abs(c.b - d.b) < 0.002)
    }
}

@Test func oneBadPhotoDoesNotTintTheResult() throws {
    let gray = OKLab(L: 0.75, a: 0, b: 0), wrong = OKLab(L: 0.2, a: 0, b: 0)
    let m = try #require(PhotoAnalyzer.merged([(gray, 1), (gray, 0.8), (wrong, 0.7)]))
    #expect(m.distance(gray) < 0.001)
}

@Test func darkEarsNoseAndPawsBecomePoints() {
    var r = PhotoReading()
    let body = OKLab(PetColor(0xD8CFC4)), dark = OKLab(PetColor(0x50545E))
    for k in [CoatRegion.ears, .muzzle, .paws] { r.samples[k] = .init(color: dark, weight: 1) }
    r.samples[.back] = .init(color: body, weight: 1)
    r.ears = .floppy
    let look = PhotoAnalyzer.suggest(.rabbit, from: [r])
    #expect(look.pattern == .points && look.ears == .floppy)
    #expect(OKLab(look.patternColor).distance(dark) < 0.01 && OKLab(look[.back]).distance(body) < 0.01)
}

@Test func aPlainAnimalStaysPlain() {
    var r = PhotoReading()
    for k in [CoatRegion.ears, .muzzle, .paws, .back, .face, .belly] { r.samples[k] = .init(color: OKLab(PetColor(0xA67C52)), weight: 1) }
    #expect(PhotoAnalyzer.suggest(.rabbit, from: [r]).pattern == .solid)
}

@Test func anEmptyPictureHasNoAnimal() throws {
    let c = try Drawn.canvas(800, 600, floor: 0x8899AA)
    let img = try #require(c.makeImage())
    #expect(throws: PhotoError.noAnimal) { try Drawn.read(img) }
}

/// A drawn rabbit with known colors on a plain floor, read back from the picture.
@Test(arguments: [0xA67C52, 0xF7F4F0, 0x6F737D, 0xC98A4B] as [UInt32])
func bodyColorIsReadBack(_ hex: UInt32) throws {
    let r = try Drawn.read(try Drawn.photo(Samples.rabbit(back: hex)))
    let got = try #require(r.samples[.back]).color
    print("body \(String(hex, radix: 16)): off by", got.distance(OKLab(PetColor(hex))))
    #expect(got.distance(OKLab(PetColor(hex))) < 0.06)
}
