import CoreGraphics
import Foundation
import PetCore
import Testing
import UniformTypeIdentifiers
import PetArt
@testable import PetPhoto

private let brown = Samples.rabbit(back: 0xA67C52), white = Samples.white

// MARK: Several objects

@Test func theLargeAnimalInTheMiddleIsChosenAndTheOtherOneCanBe() throws {
    let c = try Drawn.canvas(1600, 900)
    Drawn.put(Samples.rabbit(back: 0x6F737D), in: c, x: 1300, y: 80, unit: 4)
    Drawn.put(brown, in: c, x: 560, y: 120, unit: 6)
    let scan = try Drawn.look(at: try #require(c.makeImage()))
    #expect(scan.candidates.count == 2 && scan.chosen == 0 && scan.hasMask)
    #expect(scan.candidates.map(\.id) == [0, 1])
    #expect(scan.candidates[0].box.contains(CGPoint(x: 0.35, y: 0.6)) && scan.candidates[1].box.minX > 0.65)
    #expect(try #require(scan.reading.samples[.back]).color.distance(OKLab(brown[.back])) < 0.06)

    let other = scan.choosing(1)
    #expect(other.chosen == 1 && other.candidates.map(\.box) == scan.candidates.map(\.box))
    #expect(try #require(other.reading.samples[.back]).color.distance(OKLab(PetColor(0x6F737D))) < 0.06)
    #expect(other.points.compactMap(\.position).allSatisfy { scan.candidates[1].box.insetBy(dx: -0.01, dy: -0.01).contains($0) })
    #expect(scan.choosing(7).chosen == 0 && scan.choosing(-1).chosen == 0)
}

// MARK: Points

@Test func untouchedPointsChangeNothing() throws {
    let scan = try Drawn.look(at: try Drawn.photo(brown))
    #expect(scan.points.map(\.part) == PhotoPoint.Part.allCases)
    let same = scan.reading(with: scan.points)
    #expect(same.samples.mapValues(\.color) == scan.reading.samples.mapValues(\.color) && same.usedPose == scan.reading.usedPose)
    #expect(scan.reading(with: []).samples.count == scan.reading.samples.count)
}

@Test func aHiddenPartHasNoColorAndNonsenseIsHarmless() throws {
    let scan = try Drawn.look(at: try Drawn.photo(brown))
    let all: [(PhotoPoint.Part, CoatRegion)] = [(.back, .back), (.belly, .belly), (.paw, .paws), (.tail, .tail), (.nose, .muzzle), (.eye, .face)]
    for (part, region) in all { #expect(scan.reading(with: [PhotoPoint(part, at: nil)]).samples[region] == nil, "\(part)") }
    #expect(scan.reading(with: [PhotoPoint(.earBase, at: nil), PhotoPoint(.earTip, at: nil)]).samples[.ears] == nil)
    #expect(scan.reading(with: PhotoPoint.Part.allCases.map { PhotoPoint($0, at: nil) }).samples.isEmpty)
    for p in [CGPoint(x: -9, y: 40), CGPoint(x: Double.nan, y: 0.5), CGPoint(x: Double.infinity, y: -Double.infinity), .zero, CGPoint(x: 1, y: 1)] {
        _ = scan.reading(with: PhotoPoint.Part.allCases.map { PhotoPoint($0, at: p) })
    }
}

@Test func earPointsTellHowTheEarsHang() throws {
    let scan = try Drawn.look(at: try Drawn.photo(brown))
    func ears(_ base: CGPoint, _ tip: CGPoint) -> EarStyle? {
        scan.reading(with: [PhotoPoint(.earBase, at: base), PhotoPoint(.earTip, at: tip)]).ears
    }
    #expect(ears(CGPoint(x: 0.6, y: 0.45), CGPoint(x: 0.6, y: 0.25)) == .upright)
    #expect(ears(CGPoint(x: 0.6, y: 0.25), CGPoint(x: 0.6, y: 0.45)) == .floppy)
}

@Test func aPoseGivesItsPoints() {
    var a = Anatomy()
    let all: [(String, Double, Double, Double)] = [
        ("left_eye", 0.4, 0.2, 0.9), ("right_eye", 0.5, 0.2, 0.5), ("nose", 0.45, 0.3, 0.8), ("left_ear_bottom", 0.35, 0.1, 0.3),
        ("right_ear_bottom", 0.55, 0.1, 0.9), ("right_ear_middle", 0.56, 0.08, 0.9), ("right_ear_top", 0.57, 0.05, 0.9),
        ("left_front_paw", 0.4, 0.9, 0.7), ("right_front_paw", 0.5, 0.9, 0.9), ("tail_top", 0.4, 0.88, 0.5),
    ]
    for (n, x, y, c) in all { a.joints[n] = CGPoint(x: x, y: y); a.confidence[n] = c }
    let found = a.points(bodyCenter: CGPoint(x: 0.7, y: 0.6))
    func at(_ p: PhotoPoint.Part) -> CGPoint? { found.first { $0.part == p }?.position }
    #expect(at(.eye)?.x == 0.4 && at(.earBase)?.x == 0.55 && at(.earTip)?.x == 0.57 && at(.paw)?.x == 0.5 && at(.back)?.x == 0.7)
    #expect(at(.belly).map { abs($0.y - 0.6) < 1e-9 } == true && at(.tail) == nil)       // one tail joint is not enough

    // Moving the eye replaces both eyes and touches nothing else; the chest stays where it was seen.
    var moved = found
    moved[0].position = CGPoint(x: 0.2, y: 0.2)
    let b = a.corrected(moved, found: found, guessed: false)
    #expect(b.joints["right_eye"] == nil && b.joints["left_eye"]?.x == 0.2 && b.joints["nose"] == a.joints["nose"])
    #expect(b.joints.filter { $0.key.contains("ear_") } == a.joints.filter { $0.key.contains("ear_") } && b.belly == at(.belly))
    #expect(b.confirmed == [.eye] && b.hidden.isEmpty)
}

// MARK: No mask

@Test func withoutAMaskColorsComeFromThePoints() throws {
    let c = try Drawn.canvas(800, 600, floor: 0x8899AA)
    let img = try #require(c.makeImage())
    let scan = try PhotoAnalyzer.scanWithoutMask(img)
    #expect(!scan.hasMask && scan.candidates.isEmpty && scan.pointsAreGuessed && scan.reading.samples.isEmpty)
    #expect(scan.points.contains { $0.position != nil })
    let r = scan.reading(with: [PhotoPoint(.back, at: CGPoint(x: 0.3, y: 0.3))])
    #expect(try #require(r.samples[.back]).color.distance(OKLab(PetColor(0x8899AA))) < 0.01)
    #expect(PhotoAnalyzer.suggest(.dog, from: [scan.reading]).species == .dog)         // nothing read: a default coat
    #expect(PhotoAnalyzer.suggest(.cat, from: []).pattern == .solid)
}

// MARK: Files and odd pictures

@Test func everyOrientationIsTurnedUpright() throws {
    // Quarters of the stored picture, top left, top right, bottom left, bottom right.
    let c = try Drawn.canvas(300, 200), colors: [UInt32] = [0xFF0000, 0x00FF00, 0x0000FF, 0xFFFF00]
    for (i, h) in colors.enumerated() {
        c.setFillColor(Drawn.cg(h)); c.fill(CGRect(x: i % 2 * 150, y: (1 - i / 2) * 100, width: 150, height: 100))
    }
    let img = try #require(c.makeImage())
    // Which stored quarter must appear at the top left and top right (EXIF 2.3, tag 0x0112).
    let expected = [1: (0, 1), 2: (1, 0), 3: (3, 2), 4: (2, 3), 5: (0, 2), 6: (2, 0), 7: (3, 1), 8: (1, 3)]
    try Drawn.inFolder { dir in
        for (o, want) in expected {
            let url = dir.appending(path: "\(o).jpg")
            try Drawn.write(img, .jpeg, orientation: o, to: url)
            let up = try PhotoAnalyzer.load(url), px = try #require(Pixels(up))
            #expect(o < 5 ? up.width == 300 && up.height == 200 : up.width == 200 && up.height == 300, "\(o)")
            for (x, q) in [(px.w / 4, want.0), (px.w * 3 / 4, want.1)] {
                #expect(px.lab(px.h / 4 * px.w + x).distance(OKLab(PetColor(colors[q]))) < 0.05, "orientation \(o)")
            }
        }
    }
}

@Test func damagedFilesAreUnreadable() throws {
    try Drawn.inFolder { dir in
        let text = dir.appending(path: "a.jpg"), empty = dir.appending(path: "b.png"), cut = dir.appending(path: "c.jpg")
        try Data("this is no picture".utf8).write(to: text)
        try Data().write(to: empty)
        for url in [text, empty, dir, dir.appending(path: "missing.heic")] {
            #expect(throws: PhotoError.unreadable) { try PhotoAnalyzer.load(url) }
        }
        // The start of a photo whose copying broke off may still open, but must not crash.
        let whole = dir.appending(path: "d.jpg")
        try Drawn.write(try Drawn.photo(brown), .jpeg, to: whole)
        try Data(contentsOf: whole).prefix(3000).write(to: cut)
        if let img = try? PhotoAnalyzer.load(cut) { _ = try? Drawn.read(img) }
    }
}

@Test func hugePhotosAreReduced() throws {
    let c = try #require(CGContext(data: nil, width: 9000, height: 7000, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
    c.setFillColor(gray: 0.7, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: 9000, height: 7000))
    try Drawn.inFolder { dir in
        let url = dir.appending(path: "huge.jpg")
        try Drawn.write(try #require(c.makeImage()), .jpeg, to: url)
        let img = try PhotoAnalyzer.load(url)
        #expect(img.width == PhotoAnalyzer.maxPixels && img.height < PhotoAnalyzer.maxPixels)
    }
}

@Test(arguments: [(1, 1), (3, 200), (12, 12), (900, 4), (40, 30)])
func tinyPicturesHaveNoAnimal(_ w: Int, _ h: Int) throws {
    let img = try #require(try Drawn.canvas(w, h).makeImage())
    #expect(throws: PhotoError.noAnimal) { try Drawn.look(at: img) }
    let scan = try PhotoAnalyzer.scanWithoutMask(img)
    _ = scan.reading(with: PhotoPoint.Part.allCases.map { PhotoPoint($0, at: CGPoint(x: 0.5, y: 0.5)) })
}

@Test func aGrayscalePhotoGivesGrays() throws {
    let color = try Drawn.photo(brown)
    let c = try #require(CGContext(data: nil, width: color.width, height: color.height, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!, bitmapInfo: CGImageAlphaInfo.none.rawValue))
    c.draw(color, in: CGRect(x: 0, y: 0, width: color.width, height: color.height))
    let r = try Drawn.read(try #require(c.makeImage()))
    let back = try #require(r.samples[.back]).color
    #expect(back.chroma < 0.01 && abs(back.L - OKLab(brown[.back]).L) < 0.06)
}

/// The clear part must neither count as (black) fur nor hide the animal.
@Test(arguments: [Samples.white, Samples.black, Samples.rabbit(back: 0xA67C52)])
func cutOutPicturesWork(_ look: PetAppearance) throws {
    try Drawn.inFolder { dir in
        let url = dir.appending(path: "cut.png")
        try Drawn.write(try Drawn.photo(look, floor: nil), .png, to: url)
        let scan = try Drawn.look(at: try PhotoAnalyzer.load(url))
        #expect(try #require(scan.reading.samples[.back]).color.distance(OKLab(look[.back])) < 0.06)
        #expect(scan.reading.coverage > 0.05 && scan.reading.coverage < 0.6)
    }
}
