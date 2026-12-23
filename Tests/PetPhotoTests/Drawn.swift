import CoreGraphics
import Foundation
import ImageIO
import PetCore
import Testing
import UniformTypeIdentifiers
import PetArt
@testable import PetPhoto

/// Keeps what was made for a key. Two tests asking at the same moment may both make it; the first one counts.
final class Shared<Key: Hashable & Sendable, Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Key: Value] = [:]
    func value(for key: Key, make: () throws -> Value) rethrows -> Value {
        if let v = lock.withLock({ values[key] }) { return v }
        let new = try make()
        return lock.withLock { if let v = values[key] { return v }; values[key] = new; return new }
    }
}

/// Pictures drawn for the tests: animals with known colors on a plain floor.
enum Drawn {
    static let floor: UInt32 = 0x4F7A5C

    static func canvas(_ w: Int, _ h: Int, floor: UInt32? = floor) throws -> CGContext {
        let c = try #require(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        if let floor { c.setFillColor(cg(floor)); c.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
        return c
    }

    /// One animal, standing in the middle; `floor` nil = transparent. Drawn once, the tests share it.
    static func photo(_ look: PetAppearance, floor: UInt32? = floor) throws -> CGImage {
        try photos.value(for: Key(look: look, floor: floor)) {
            let c = try canvas(side, side, floor: floor)
            let img = try #require(PetRenderer.image(look, pixelHeight: height(look.species)))
            c.draw(img, in: CGRect(x: (side - img.width) / 2, y: (side - img.height) / 2, width: img.width, height: img.height))
            return try #require(c.makeImage())
        }
    }

    /// What Vision and the analyzer make of that picture, looked at once.
    static func scan(_ look: PetAppearance) throws -> PhotoScan {
        try scans.value(for: Key(look: look, floor: floor)) { try Drawn.look(at: try photo(look)) }
    }

    /// `PhotoAnalyzer.scan` and `read` without the labels, which no color depends on: with every thread busy testing,
    /// Vision would let each photo wait for them in vain.
    static func look(at image: CGImage) throws -> PhotoScan { try PhotoAnalyzer.scan(image, patience: nil) }
    static func read(_ image: CGImage) throws -> PhotoReading { try look(at: image).reading }

    /// The same without Vision, for tests of what comes after it: the outline is known from the drawing.
    static func outlined(_ look: PetAppearance, _ shade: ((Double, Double) -> Double)? = nil) throws -> PhotoScan {
        let mask = try outlines.value(for: Key(look: look, floor: nil)) {
            let cut = try #require(Pixels(try photo(look, floor: nil)))
            return Mask.eroded((0..<cut.w * cut.h).map { cut.rgba[$0 * 4 + 3] > 240 }, w: cut.w, h: cut.h, by: 3)
        }
        var img = try photo(look)
        if let shade { img = try shaded(img, shade) }
        return PhotoScan(photo: img, px: try #require(Pixels(img)), masks: [mask], poses: [])
    }

    /// The animal fills the picture in the longer direction.
    static func height(_ s: Species) -> Int {
        let box = PetShape.canvas(s)
        return Int(Double(side) * min(1, box.height / box.width))
    }

    /// A pixel of the animal's own picture as a place in the photo.
    static func place(_ p: CGPoint, in img: CGImage) -> CGPoint {
        CGPoint(x: (p.x + 0.5 + Double((side - img.width) / 2)) / Double(side), y: (p.y + 0.5 + Double(side - (side - img.height) / 2 - img.height)) / Double(side))
    }

    /// Large enough for a hundred cells across the animal, small enough to be quick.
    static let side = 420
    private struct Key: Hashable { let look: PetAppearance; let floor: UInt32? }
    private static let photos = Shared<Key, CGImage>(), scans = Shared<Key, PhotoScan>(), outlines = Shared<Key, [Bool]>()

    /// The same picture under uneven light: `shade` gives the share of lightness kept at a place (fractions, from the top left).
    static func shaded(_ image: CGImage, _ shade: (Double, Double) -> Double) throws -> CGImage {
        let c = try canvas(image.width, image.height, floor: nil), side = 4
        c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        for y in stride(from: 0, to: image.height, by: side) { for x in stride(from: 0, to: image.width, by: side) {
            // Black at this opacity keeps the share of linear light that belongs to the lightness, near enough.
            let k = shade((Double(x) + 2) / Double(image.width), (Double(image.height - y) - 2) / Double(image.height))
            c.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1 - pow(k, 3 / 2.2)))
            c.fill(CGRect(x: x, y: y, width: side, height: side))
        } }
        return try #require(c.makeImage())
    }

    /// Feet at `x`, `y`; `unit` points per rig unit.
    static func put(_ look: PetAppearance, in c: CGContext, x: Double, y: Double, unit: Double) {
        let box = PetShape.canvas(look.species)
        guard let img = PetRenderer.image(look, pixelHeight: Int(box.height * unit)) else { return }
        c.draw(img, in: CGRect(x: x + box.minX * unit, y: y + box.minY * unit, width: Double(img.width), height: Double(img.height)))
    }

    static func cg(_ hex: UInt32) -> CGColor { cg(PetColor(hex)) }
    static func cg(_ c: PetColor) -> CGColor { CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1) }

    static func coat(_ s: Species, _ look: PetAppearance) -> PetAppearance { var l = look; l.species = s; return l }

    static func write(_ image: CGImage, _ type: UTType, orientation: Int = 1, to url: URL) throws {
        let d = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(d, image, [kCGImagePropertyOrientation: orientation, kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        #expect(CGImageDestinationFinalize(d))
    }

    /// A folder of its own that disappears with the test.
    static func inFolder<T>(_ body: (URL) throws -> T) throws -> T {
        let dir = FileManager.default.temporaryDirectory.appending(path: "loppy-photo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        return try body(dir)
    }

    static func off(_ a: PetColor, _ b: PetColor) -> Double { OKLab(a).distance(OKLab(b)) }
}
