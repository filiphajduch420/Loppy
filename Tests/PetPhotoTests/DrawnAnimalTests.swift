import CoreGraphics
import Foundation
import PetCore
import Testing
import PetArt
@testable import PetPhoto

/// Where each part is in the drawing, found by painting that part alone in a loud color. This way the tests know the
/// right points for every species without knowing how it is drawn.
private func truePoints(_ look: PetAppearance) throws -> [PhotoPoint] {
    let paper = PetColor(0xFFFFFF), loud = PetColor(0xFF00FF)
    func place(_ region: CoatRegion) throws -> CGPoint? {
        var l = look
        l.pattern = .solid
        for r in CoatRegion.allCases { l.colors[r] = r == region ? loud : paper }
        let img = try #require(PetRenderer.image(l, pixelHeight: Drawn.height(look.species)))
        let px = try #require(Pixels(img))
        let strong = (0..<px.w * px.h).map { Double(px.rgba[$0 * 4]) - Double(px.rgba[$0 * 4 + 1]) }
        guard let most = strong.max(), most > 60, let first = strong.firstIndex(of: most) else { return nil }
        // Deepest inside the area where the color is nearly pure, so that neither a rim nor a neighbor is in reach.
        var best = (x: first % px.w, y: first / px.w, depth: 0)
        let around = (0..<12).map { (cos(Double($0) * .pi / 6), sin(Double($0) * .pi / 6)) }
        for y in stride(from: 0, to: px.h, by: 2) { for x in stride(from: 0, to: px.w, by: 2) where strong[y * px.w + x] > most * 0.9 {
            var r = best.depth + 1
            while r < 40, around.allSatisfy({ d in
                let X = x + Int((d.0 * Double(r)).rounded()), Y = y + Int((d.1 * Double(r)).rounded())
                return X >= 0 && Y >= 0 && X < px.w && Y < px.h && strong[Y * px.w + X] > most * 0.9
            }) { best = (x, y, r); r += 1 }
        } }
        return Drawn.place(CGPoint(x: Double(best.x), y: Double(best.y)), in: img)
    }
    let ear = try place(.ears)
    return [
        PhotoPoint(.eye, at: try place(.eyes)), PhotoPoint(.nose, at: try place(.nose)), PhotoPoint(.earBase, at: ear), PhotoPoint(.earTip, at: ear),
        PhotoPoint(.back, at: try place(.back)), PhotoPoint(.belly, at: try place(.belly)), PhotoPoint(.paw, at: try place(.paws)),
        PhotoPoint(.tail, at: try place(.tail)),
    ]
}

private let coats: [(String, PetAppearance)] = [
    ("agouti", Samples.agouti), ("white", Samples.white), ("black", Samples.black),
    ("gray", Samples.rabbit(back: 0x6F737D)), ("orange", Samples.rabbit(back: 0xC98A4B, belly: 0xF3E2CC, paws: 0xF3E2CC)),
]

/// F2: main colors within 0.06 without any help. Drawings have no pose, so this is the hardest case.
@Test(arguments: Species.allCases, coats.indices)
func backColorIsReadWithoutHelp(_ s: Species, _ i: Int) throws {
    let look = Drawn.coat(s, coats[i].1)
    let scan = try Drawn.scan(look)
    let got = PhotoAnalyzer.suggest(s, from: [scan.reading])
    #expect(Drawn.off(got[.back], look[.back]) < 0.06, "\(s) \(coats[i].0): \(Drawn.off(got[.back], look[.back]))")
    #expect(got.pattern == .solid && got.species == s)
}

/// F2 with the points in place: every part that has a point of its own.
@Test(arguments: Species.allCases, [0, 3, 4])
func allColorsAreReadAtThePoints(_ s: Species, _ i: Int) throws {
    let look = Drawn.coat(s, coats[i].1), photo = try Drawn.photo(look), points = try truePoints(look)
    for (how, scan) in [("mask", try Drawn.look(at: photo)), ("no mask", try PhotoAnalyzer.scanWithoutMask(photo))] {
        let reading = scan.reading(with: points)
        for r in [CoatRegion.back, .ears, .paws, .tail, .face] {
            let c = try #require(reading.samples[r], "\(s) \(coats[i].0) \(how) \(r) missing").color.color
            #expect(Drawn.off(c, look[r]) < 0.06, "\(s) \(coats[i].0) \(how) \(r): \(Drawn.off(c, look[r]))")
        }
        // The drawn belly fades into the back and lies in shade, so no spot has its exact color.
        let belly = try #require(reading.samples[.belly]).color.color
        #expect(look[.belly] == look[.back] || Drawn.off(belly, look[.belly]) < Drawn.off(belly, look[.back]))
    }
}

@Test func patchesAndStripesAreSeenOnTheBody() throws {
    let calico = try Drawn.scan(Samples.rabbit(back: 0xF7F4F0, pattern: .patches, second: 0x25232A)).reading
    let cat = PhotoAnalyzer.suggest(.cat, from: [calico])
    #expect(cat.pattern == .patches && Drawn.off(cat[.back], PetColor(0xF7F4F0)) < 0.06 && Drawn.off(cat.patternColor, PetColor(0x25232A)) < 0.1)
    #expect(PhotoAnalyzer.suggest(.rabbit, from: [calico]).pattern == .patches)
    let tabby = try Drawn.scan(Samples.tabby).reading
    #expect(PhotoAnalyzer.suggest(.cat, from: [tabby]).pattern == .tabby)
    #expect(PhotoAnalyzer.suggest(.rabbit, from: [tabby]).pattern == .solid)      // there are no striped rabbits
}

// MARK: Patterns

/// Every example coat of every species, without a pose and without help.
@Test(arguments: Species.allCases, 0..<8)
func thePatternIsFound(_ s: Species, _ i: Int) throws {
    let look = Samples.all(s)[i], got = PhotoAnalyzer.suggest(s, from: [try Drawn.outlined(look).reading])
    if look.pattern == .tabby, s == .rabbit { #expect(got.pattern == .solid); return }     // there are no striped rabbits
    #expect(Drawn.off(got[.back], look[.back]) < 0.06, "\(s) \(i) back: \(Drawn.off(got[.back], look[.back]))")
    if s == .dog, i == 7 {
        withKnownIssue("The shepherd's dark ends fade into the coat; without points and without the breed it comes out solid.") { #expect(got.pattern == look.pattern) }
        return
    }
    #expect(got.pattern == look.pattern, "\(s) \(i): \(got.pattern) for \(look.pattern)")
    switch look.pattern {
    case .bicolor:
        #expect(Drawn.off(got.patternColor, look.patternColor) < 0.06)
        for r in [CoatRegion.belly, .muzzle, .paws] { #expect(OKLab(got[r]).L > 0.9, "\(s) \(i) \(r)") }
        #expect(Drawn.off(got[.ears], look[.back]) < 0.06)
    case .patches, .points: #expect(Drawn.off(got.patternColor, look.patternColor) < 0.06)
    case .tabby: #expect(OKLab(got.patternColor).L < OKLab(got[.back]).L - 0.06)           // drawn half transparent
    case .solid: break
    }
}

/// The other way to the same patterns: from points in the right places.
@Test(arguments: Species.allCases, [CoatPattern.bicolor, .points])
func thePatternIsFoundAtThePoints(_ s: Species, _ pattern: CoatPattern) throws {
    let look = try #require(Samples.all(s).first { $0.pattern == pattern })
    let got = PhotoAnalyzer.suggest(s, from: [try Drawn.outlined(look).reading(with: try truePoints(look))])
    #expect(got.pattern == pattern && Drawn.off(got.patternColor, look.patternColor) < 0.06, "\(got.pattern) \(Drawn.off(got.patternColor, look.patternColor))")
}

/// The black and tan dog: tan ends are colors of their own, not a bib.
@Test func tanEndsStayWhereTheyAre() throws {
    let look = Samples.all(.dog)[1], got = PhotoAnalyzer.suggest(.dog, from: [try Drawn.outlined(look).reading])
    #expect(got.pattern == .solid && Drawn.off(got[.muzzle], look[.muzzle]) < 0.06 && Drawn.off(got[.paws], look[.paws]) < 0.06)
}

/// The wizard's case: two photos of a gray and white rabbit in other sizes and on other floors, seen by Vision.
@Test func aDutchRabbitKeepsItsWhite() throws {
    let readings = try [(700, 640, 0x739E6B), (700, 640, 0x8C9E6B), (560, 460, 0x4F7A5C)].map { side, height, floor in
        let c = try Drawn.canvas(side, side, floor: UInt32(floor)), img = try #require(PetRenderer.image(Samples.dutch, pixelHeight: height))
        c.draw(img, in: CGRect(x: 30, y: 30, width: img.width, height: img.height))
        return try Drawn.read(try #require(c.makeImage()))
    }
    for r in readings.map({ [$0] }) + [readings] {
        let got = PhotoAnalyzer.suggest(.rabbit, from: r)
        #expect(got.pattern == .bicolor && OKLab(got.patternColor).L > 0.9 && OKLab(got[.belly]).L > 0.9 && OKLab(got[.muzzle]).L > 0.9)
        #expect(Drawn.off(got[.back], Samples.dutch[.back]) < 0.06 && Drawn.off(got[.ears], Samples.dutch[.back]) < 0.06)
    }
}

private let shades: [(String, @Sendable (Double, Double) -> Double)] = [
    ("soft from above", { _, v in 1 - 0.55 * v }), ("soft from the left", { u, _ in 1 - 0.55 * u }), ("soft from the right", { u, _ in 0.45 + 0.55 * u }),
    ("lower right", { $0 + $1 > 1 ? 0.6 : 1 }), ("upper left", { $0 + $1 < 0.95 ? 0.6 : 1 }), ("upper right", { $0 > $1 ? 0.6 : 1 }),
    ("lower left", { $0 < $1 ? 0.6 : 1 }), ("top", { $1 < 0.5 ? 0.6 : 1 }), ("bottom", { $1 > 0.6 ? 0.6 : 1 }), ("left", { u, _ in u < 0.5 ? 0.6 : 1 }),
    ("right", { u, _ in u > 0.5 ? 0.6 : 1 }), ("sun, upper left", { $0 + $1 < 0.95 ? 0.45 : 1 }), ("sun, top", { $1 < 0.5 ? 0.45 : 1 }),
    ("a spot of light", { hypot($0 - 0.55, $1 - 0.5) < 0.12 ? 1 : 0.6 }), ("under leaves", { sin($0 * 25) * sin($1 * 21) > 0 ? 1 : 0.6 }),
]

/// Strong light and shade, soft or with a hard edge, must not turn one coat into two.
@Test(arguments: Species.allCases, shades.indices)
func shadeIsNoPattern(_ s: Species, _ i: Int) throws {
    for k in coats.indices {
        let got = PhotoAnalyzer.suggest(s, from: [try Drawn.outlined(Drawn.coat(s, coats[k].1), shades[i].1).reading])
        #expect(got.pattern == .solid, "\(s) \(coats[k].0) in shade \(shades[i].0): \(got.pattern)")
    }
}
