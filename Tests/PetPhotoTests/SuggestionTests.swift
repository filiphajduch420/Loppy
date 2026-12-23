import CoreGraphics
import PetCore
import Testing
import PetArt
@testable import PetPhoto

private func reading(_ colors: [CoatRegion: UInt32], ears: EarStyle? = nil, marks: ((inout CoatMarks) -> Void)? = nil) -> PhotoReading {
    var r = PhotoReading()
    for (k, h) in colors { r.samples[k] = .init(color: OKLab(PetColor(h)), weight: 1) }
    r.ears = ears
    var m = CoatMarks()
    marks?(&m)
    r.marks = m
    return r
}

private func pattern(_ s: Species, _ r: PhotoReading...) -> CoatPattern { PhotoAnalyzer.suggest(s, from: r).pattern }

// MARK: Bicolor

@Test func whiteChestAndPawsMakeATuxedo() {
    let tuxedo = reading([.back: 0x25232A, .face: 0x25232A, .ears: 0x2A282E, .belly: 0xEDEAE6, .paws: 0xF2F0EC, .muzzle: 0xF0EDE8])
    for s in [Species.cat, .dog] {
        let l = PhotoAnalyzer.suggest(s, from: [tuxedo])
        #expect(l.pattern == .bicolor && OKLab(l.patternColor).L > 0.9 && Drawn.off(l[.back], PetColor(0x25232A)) < 0.01)
    }
    #expect(pattern(.rabbit, tuxedo) == .bicolor)          // a Dutch rabbit
}

@Test func aPaleBellyIsNotDutch() {
    let wild = reading([.back: 0xA67C52, .belly: 0xF3E7D6, .muzzle: 0xE9D7C0, .paws: 0xB99468])
    #expect(pattern(.rabbit, wild) == .solid)
}

@Test func oneLightSpotIsNotAPattern() {
    #expect(pattern(.cat, reading([.back: 0x6F737D, .belly: 0xEDEAE6, .muzzle: 0x787C86, .paws: 0x666A74])) == .solid)
}

// MARK: Points

@Test func aDarkMaskOnADogIsNotPoints() {
    #expect(pattern(.dog, reading([.back: 0xD9B98C, .ears: 0x3A3030, .muzzle: 0x332B2B, .paws: 0xD6B88E])) == .solid)
    #expect(pattern(.dog, reading([.back: 0xD9B98C, .ears: 0x3A3030, .muzzle: 0x332B2B])) == .solid)
}

@Test func siameseCatsHaveBlueEyesAndDarkUnseenEnds() {
    let l = PhotoAnalyzer.suggest(.cat, from: [reading([.back: 0xE8DCCB, .ears: 0x4B3A35, .muzzle: 0x54423C])])
    #expect(l.pattern == .points && l[.eyes].b > l[.eyes].r && OKLab(l[.paws]).L < 0.5)
}

// MARK: Patches and stripes

private let split = CoatMarks.Split(light: OKLab(PetColor(0xF4F0EA)), dark: OKLab(PetColor(0x2A2628)), darkShare: 0.35, darkAbove: 0.4,
                                    darkBelow: 0.3, areas: 3)

@Test func patchesNeedMostPhotosToAgree() {
    let c: [CoatRegion: UInt32] = [.back: 0xF4F0EA]
    let yes = reading(c) { $0.split = split }, no = reading(c)
    #expect(pattern(.dog, yes) == .patches && pattern(.dog, yes, no) == .patches && pattern(.dog, yes, no, no) == .solid)
    #expect(pattern(.dog, reading(c) { $0.split = split; $0.split?.areas = 1 }) == .solid)
    // Dark below is the shade of the animal itself.
    #expect(pattern(.cat, reading(c) { $0.split = split; $0.split?.darkAbove = 0.02; $0.split?.darkBelow = 0.6 }) == .solid)
}

@Test func theLargerColorIsTheCoat() {
    let l = PhotoAnalyzer.suggest(.cat, from: [reading([.back: 0x2A2628]) { $0.split = split; $0.split?.darkShare = 0.8 }])
    #expect(l.pattern == .patches && OKLab(l[.back]).L < 0.4 && OKLab(l.patternColor).L > 0.8)
}

/// The body as a flat picture: `color` gives the fur at a place (fractions), `shade` multiplies its light.
private func marks(_ color: (Double, Double) -> UInt32, shade: (Double, Double) -> Double = { _, _ in 1 }) throws -> CoatMarks {
    let c = try Drawn.canvas(300, 240)
    for y in 0..<120 { for x in 0..<150 {
        let u = (Double(x) + 0.5) / 150, v = (Double(y) + 0.5) / 120, o = OKLab(PetColor(color(u, v))), k = shade(u, v)
        c.setFillColor(Drawn.cg(OKLab(L: o.L * k, a: o.a * k, b: o.b * k).color)); c.fill(CGRect(x: x * 2, y: 238 - y * 2, width: 2, height: 2))
    } }
    let img = try #require(c.makeImage()), px = try #require(Pixels(img))
    return CoatMarks(px, body: [Bool](repeating: true, count: px.w * px.h), size: 270)
}

/// "A wrong pattern is worse than solid": light and shadow on one coat, soft or hard, from either side.
@Test func lightAndShadeAreNotMarkings() throws {
    for coat: UInt32 in [0xF7F4F0, 0xC98A4B, 0x6F737D, 0x25232A] {
        for (i, m) in [try marks({ _, _ in coat }, shade: { _, v in 1 - 0.45 * v }),
                       try marks({ _, _ in coat }, shade: { u, _ in 1 - 0.45 * u }),
                       try marks({ _, _ in coat }, shade: { u, v in u + v > 1 ? 0.62 : 1 }),
                       try marks({ _, _ in coat }, shade: { u, v in 1 + 0.02 * sin(u * 900) * cos(v * 700) })].enumerated() {
            #expect(m.split == nil && m.stripes.map { !PhotoAnalyzer.stripesCount($0, .cat, on: OKLab(PetColor(coat))) } ?? true, "\(String(coat, radix: 16)) light \(i)")
        }
    }
}

@Test func realMarkingsAreFoundInTheShadeToo() throws {
    let spots = [(0.2, 0.3), (0.7, 0.25), (0.5, 0.75)]
    let cow = try marks({ u, v in spots.contains { hypot($0.0 - u, $0.1 - v) < 0.15 } ? 0x25232A : 0xF4F0EA }, shade: { _, v in 1 - 0.25 * v })
    let s = try #require(cow.split)
    #expect(s.areas == 3 && !s.darkIsBelow && !s.lightIsBelow && Drawn.off(s.dark.color, PetColor(0x25232A)) < 0.1)
    // Orange on white differs in hue rather than in lightness.
    #expect(try marks({ u, v in spots.contains { hypot($0.0 - u, $0.1 - v) < 0.15 } ? 0xD08A45 : 0xF4F0EA }).split?.areas == 3)
    let tabby = try marks({ u, v in sin((u + 0.1 * sin(v * 4)) * 70) > 0.2 ? 0x4A3C30 : 0x9A866E }, shade: { _, v in 1 - 0.25 * v })
    #expect(tabby.stripes.map { PhotoAnalyzer.stripesCount($0, .cat, on: $0.light) } == true)
}

@Test func whiteLegsAreNotPatches() throws {
    let m = try marks { _, v in v > 0.7 ? 0xF4F0EA : 0x25232A }
    #expect(m.split.map(\.lightIsBelow) == true)
}

// MARK: Species

@Test func speciesFillInWhatPhotosDoNotShow() {
    let back = reading([.back: 0xD9B98C])
    let cat = PhotoAnalyzer.suggest(.cat, from: [back]), dog = PhotoAnalyzer.suggest(.dog, from: [back]), rabbit = PhotoAnalyzer.suggest(.rabbit, from: [back])
    #expect(cat.ears == .upright && rabbit.ears == .upright && cat[.eyes] != dog[.eyes])
    #expect(OKLab(dog[.nose]).L < 0.35 && OKLab(cat[.nose]).L > 0.6)
    let wild = PhotoAnalyzer.suggest(.rabbit, from: [reading([.back: 0xA67C52])])
    #expect(OKLab(wild[.belly]).L > OKLab(wild[.back]).L + 0.1 && OKLab(wild[.tail]).L > OKLab(wild[.back]).L + 0.1)
    // One photo from above must not fold a cat's ears; two agreeing ones may.
    let folded = reading([.back: 0xD9B98C], ears: .floppy)
    #expect(PhotoAnalyzer.suggest(.cat, from: [folded]).ears == .upright && PhotoAnalyzer.suggest(.cat, from: [folded, folded]).ears == .floppy)
    #expect(PhotoAnalyzer.suggest(.rabbit, from: [folded]).ears == .floppy)
}

// MARK: Eyes

private func eye(iris: UInt32?, fur: UInt32, pupil: Double = 0.4) throws -> OKLab? {
    let c = try Drawn.canvas(800, 800, floor: fur)
    func round(_ h: UInt32, _ r: Double, dx: Double = 0) {
        c.setFillColor(Drawn.cg(h)); c.fillEllipse(in: CGRect(x: 400 + dx - r, y: 400 - r, width: 2 * r, height: 2 * r))
    }
    if let iris { round(0x1A1414, 46); round(iris, 42); round(0x0C0A0A, 42 * pupil + 5); round(0xFFFFFF, 6, dx: 14) }
    let r = EyeReader(photo: try #require(c.makeImage()), face: OKLab(PetColor(fur)))
    return r.read([(CGPoint(x: 0.5, y: 0.5), 0.9)], nose: CGPoint(x: 0.72, y: 0.72))?.color
}

@Test func aLargeEyeGivesItsColor() throws {
    for iris: UInt32 in [0x8FB04A, 0xD9A62E, 0x5E93C9] {
        for fur: UInt32 in [0xE8E0D6, 0x6F737D] {
            let seen = try eye(iris: iris, fur: fur)
            let got = try #require(seen, "\(String(iris, radix: 16)) on \(String(fur, radix: 16))")
            #expect(got.distance(OKLab(PetColor(iris))) < 0.06)
        }
    }
}

@Test func doubtfulEyesAreLeftToTheDefault() throws {
    #expect(try eye(iris: nil, fur: 0xC98A4B) == nil)               // the point is not on the eye
    #expect(try eye(iris: 0x2A1C14, fur: 0xC98A4B) == nil)          // dark brown looks like one large pupil
    #expect(try eye(iris: 0xD04040, fur: 0xE8E0D6) == nil)          // flash
}

// MARK: White balance

@Test func temperatureMovesTheCoatBetweenBlueAndYellow() {
    let l = Samples.agouti
    #expect(PhotoAnalyzer.adjusted(l, temperature: 0) == l && PhotoAnalyzer.adjusted(l, temperature: .nan) == l)
    let warm = PhotoAnalyzer.adjusted(l, temperature: 1), cool = PhotoAnalyzer.adjusted(l, temperature: -1), half = PhotoAnalyzer.adjusted(l, temperature: 0.5)
    #expect(PhotoAnalyzer.adjusted(l, temperature: 40) == warm)
    let b = [cool, l, half, warm].map { OKLab($0[.back]).b }
    #expect(b == b.sorted() && b[3] - b[0] > 0.05)
    #expect(abs(OKLab(warm[.back]).L - OKLab(l[.back]).L) < 0.01)
    #expect(warm[.eyes] == l[.eyes] && warm.pattern == l.pattern && warm.patternColor != l.patternColor)
    for look in [Samples.white, Samples.black] {
        for t in [-1.0, 1] { for c in PhotoAnalyzer.adjusted(look, temperature: t).colors.values {
            #expect([c.r, c.g, c.b].allSatisfy { $0 >= 0 && $0 <= 1 })
        } }
    }
}

/// The editor shows shifted colors and stores the original one behind them.
@Test(arguments: [-1.0, -0.4, 0.7, 1]) func theOppositeTemperatureTakesAColorBack(_ t: Double) {
    for hex in [0x8A7462, 0x565A68, 0x2B2A2E, 0xB9AFA6] as [UInt32] {
        let c = PetColor(hex), back = PhotoAnalyzer.adjusted(PhotoAnalyzer.adjusted(c, temperature: t), temperature: -t)
        #expect(abs(back.r - c.r) < 0.01 && abs(back.g - c.g) < 0.01 && abs(back.b - c.b) < 0.01)
    }
}

@Test(arguments: [0xFFFFFF, 0xF1E6D4, 0xA0A0A0, 0x8A7462, 0x101010] as [UInt32]) func aNewPatternCanBeSeen(_ hex: UInt32) {
    for p in CoatPattern.allCases where p != .solid {
        let a = OKLab(PetColor(hex)), b = OKLab(PhotoAnalyzer.secondColor(for: p, on: PetColor(hex)))
        #expect(abs(a.L - b.L) > 0.15, "\(p)")
    }
}
