import CoreGraphics
import Foundation
import ImageIO
import PetCore
import Vision

/// What one photo says about the animal. Points are fractions of the image, origin at the top left.
public struct PhotoReading: Sendable {
    public struct Sample: Sendable { public var color: OKLab; public var weight: Double }
    public var joints: [String: CGPoint] = [:]
    public var confidence: [String: Double] = [:]
    public var samples: [CoatRegion: Sample] = [:]
    public var ears: EarStyle?
    /// Share of the picture covered by the animal; 0 when it could not be cut out.
    public var coverage = 0.0
    /// Two clearly different coat colors on the body.
    public var bodySplit: (light: OKLab, dark: OKLab, darkShare: Double)?
    /// What Vision calls the animal, with confidences from 0 to 1. `PhotoAnalyzer.kind` makes sense of it.
    public var labels: [String: Double] = [:]
    var marks: CoatMarks?
    /// Seen from the front, where the chest hides most of the back.
    var isHeadOn: Bool { Anatomy.eyes.allSatisfy { (confidence[$0] ?? 0) >= 0.3 } }
    public var usedPose: Bool { !joints.isEmpty }

    /// What the markings were judged by, for the debug report.
    public var evidence: String {
        func text(_ s: CoatMarks.Split?) -> String { s.map { String(format: "dark %.0f %% (above %.0f, below %.0f), %d areas, bend %.3f%@", $0.darkShare * 100, $0.darkAbove * 100, $0.darkBelow * 100, $0.areas, $0.bend, $0.isCertain ? "" : $0.isCredible ? " likely" : " doubtful") } ?? "no" }
        let stripes = marks?.stripes.map { String(format: "%d, on %.0f %%, contrast %.3f", $0.count, $0.cover * 100, $0.contrast) }
        return "two coats: \(text(marks?.whole)), on the body: \(text(marks?.split)), stripes: \(stripes ?? "?")"
    }
}

public enum PhotoError: Error, Equatable {
    /// Not a picture, or a damaged one.
    case unreadable
    /// Nothing stands out from the background. `scanWithoutMask` can still read colors at points the user places.
    case noAnimal
}

/// Reads coat colors from photos. Everything happens on this Mac.
///
/// All of it is slow enough to be called off the main thread, and nothing here needs an actor: the functions depend
/// only on their arguments and the results are `Sendable`.
public enum PhotoAnalyzer {
    public static let maxPixels = 2048
    static let minConfidence = 0.15
    /// One photo at a time: several at once are no faster and need several times the memory.
    private static let vision = NSLock()

    /// The photo turned upright and at most `maxPixels` long. Only files: ImageIO would also download a web address.
    public static func load(_ url: URL) throws -> CGImage {
        guard url.isFileURL, let s = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateThumbnailAtIndex(s, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maxPixels, kCGImageSourceShouldCacheImmediately: true,
              ] as CFDictionary) else { throw PhotoError.unreadable }
        return img
    }

    /// The short way: what the photo says without any help.
    public static func read(_ image: CGImage) throws -> PhotoReading { try scan(image).reading }

    /// Finds the animal, its points and its colors. Throws `PhotoError.noAnimal` when nothing stands out.
    public static func scan(_ image: CGImage) throws -> PhotoScan { try scan(image, patience: Labels.patience) }

    /// `patience`: seconds the labels may take, nil to do without them.
    static func scan(_ image: CGImage, patience: Double?) throws -> PhotoScan {
        let cut = CutOut(image), photo = cut?.image ?? image
        guard let px = Pixels(photo) else { throw PhotoError.unreadable }
        var (masks, poses) = look(at: photo, px)
        if let cut {
            for m in masks.indices { for k in masks[m].indices where masks[m][k] && !cut.isSubject(k) { masks[m][k] = false } }
            // A picture that is already cut out needs nobody to find the subject.
            if masks.isEmpty { masks = [(0..<px.w * px.h).map(cut.isSubject)] }
        }
        masks = masks.map { Mask.eroded($0, w: px.w, h: px.h, by: 3) }.filter { m in m.reduce(0) { $0 + ($1 ? 1 : 0) } > 150 }
        guard !masks.isEmpty else { throw PhotoError.noAnimal }
        return PhotoScan(photo: photo, px: px, masks: masks, poses: poses) { labels(photo, $0, patience) }
    }

    /// For photos where `scan` finds nothing: no candidates, the whole picture counts as animal, and only colors around
    /// the points are read. The points are a rough guess unless Vision knew the pose; let the user place them.
    public static func scanWithoutMask(_ image: CGImage) throws -> PhotoScan {
        let photo = CutOut(image)?.image ?? image
        guard let px = Pixels(photo) else { throw PhotoError.unreadable }
        return PhotoScan(photo: photo, px: px, masks: [], poses: look(at: photo, nil).poses) { labels(photo, $0, Labels.patience) }
    }

    private static func labels(_ photo: CGImage, _ boxes: [CGRect], _ patience: Double?) -> [[String: Double]] {
        guard let patience else { return boxes.map { _ in [:] } }
        let W = Double(photo.width), H = Double(photo.height)
        vision.lock(); defer { vision.unlock() }
        return Labels.of(photo, in: boxes.map { CGRect(x: $0.minX * W, y: $0.minY * H, width: $0.width * W, height: $0.height * H) }, within: patience)
    }

    /// Outlines and poses. `VNRecognizeAnimalsRequest` is left out on purpose: it waits for a thread of
    /// Swift's shared pool, so analysing as many photos at once as there are cores blocked all of them forever.
    private static func look(at photo: CGImage, _ px: Pixels?) -> (masks: [[Bool]], poses: [Anatomy]) {
        vision.lock(); defer { vision.unlock() }
        let handler = VNImageRequestHandler(cgImage: photo)
        var masks: [[Bool]] = []
        if let px {
            let request = VNGenerateForegroundInstanceMaskRequest()
            try? handler.perform([request])
            if let o = request.results?.first {
                for i in o.allInstances.prefix(12) {
                    guard let b = try? o.generateScaledMaskForImage(forInstances: IndexSet(integer: i), from: handler) else { continue }
                    masks.append(Mask.resample(b, w: px.w, h: px.h))
                }
            }
        }
        return (masks, poses(handler))
    }

    /// Every animal pose in the picture. Made for cats and dogs, but it reads rabbits as well.
    private static func poses(_ handler: VNImageRequestHandler) -> [Anatomy] {
        let request = VNDetectAnimalBodyPoseRequest()
        try? handler.perform([request])
        return (request.results ?? []).compactMap { try? $0.recognizedPoints(.all) }.map { all in
            var a = Anatomy()
            for (k, v) in all where Double(v.confidence) >= minConfidence {
                let name = k.rawValue.rawValue.replacingOccurrences(of: "animal_joint_", with: "")
                a.joints[name] = CGPoint(x: v.location.x, y: 1 - v.location.y)
                a.confidence[name] = Double(v.confidence)
            }
            return a
        }.filter { !$0.joints.isEmpty }
    }
}
