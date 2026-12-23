import CoreGraphics
import Foundation
import PetCore

/// One analysed photo with everything needed to read it again: after another object was chosen or a point was moved.
/// Those two take a few hundredths of a second, because Vision does not run again. It holds the photo and a few
/// megabytes more, so do not keep it after the editor closes.
///
///     let scan = try PhotoAnalyzer.scan(image)
///     scan.reading                                 // goes to PhotoAnalyzer.suggest
///     let other = scan.choosing(1)                 // the user meant the other animal
///     let better = other.reading(with: points)     // points = other.points with some positions changed
public struct PhotoScan: Sendable {
    /// An object that stands out from the background.
    public struct Candidate: Identifiable, Sendable {
        /// What `choosing` takes. The most likely animal is 0.
        public let id: Int
        /// Fractions of the image, origin at the top left.
        public let box: CGRect
        /// Vision found an animal's pose on it. Often missing on rabbits, so a hint at most.
        public let looksLikeAnimal: Bool
    }

    public let candidates: [Candidate]
    /// The candidate being read; nil when the photo was scanned without a mask.
    public let chosen: Int?
    public var hasMask: Bool { chosen != nil }
    /// One for every `PhotoPoint.Part`, in that order.
    public let points: [PhotoPoint]
    /// The points come from the outline only, so they are just somewhere to start dragging from.
    public let pointsAreGuessed: Bool
    /// The colors read without the user's help.
    public let reading: PhotoReading

    private let photo: CGImage, px: Pixels
    private let objects: [Object]
    private let anatomy: Anatomy

    private struct Object: Sendable { let mask: [Bool]; let box: CGRect; let pose: Anatomy?; let score: Double; let animal: Bool; var labels: [String: Double] = [:] }

    /// `label` names what is in the given boxes. It is asked once, for all objects, or for the whole photo without any.
    init(photo: CGImage, px: Pixels, masks: [[Bool]], poses: [Anatomy], label: ([CGRect]) -> [[String: Double]] = { $0.map { _ in [:] } }) {
        var objects = masks.compactMap { Self.object($0, px, poses) }.sorted { $0.score > $1.score }
        let labels = label(objects.isEmpty ? [CGRect(x: 0, y: 0, width: 1, height: 1)] : objects.map(\.box))
        for i in objects.indices where i < labels.count { objects[i].labels = labels[i] }
        self.init(photo: photo, px: px, objects: objects, chosen: objects.isEmpty ? nil : 0,
                  pose: objects.isEmpty ? poses.max { $0.trust < $1.trust } : nil, labels: labels.first ?? [:])
    }

    private init(photo: CGImage, px: Pixels, objects: [Object], chosen: Int?, pose: Anatomy? = nil, labels: [String: Double] = [:]) {
        self.photo = photo; self.px = px; self.objects = objects; self.chosen = chosen
        candidates = objects.enumerated().map { Candidate(id: $0.offset, box: $0.element.box, looksLikeAnimal: $0.element.animal) }
        let found = chosen.flatMap { objects[$0].pose } ?? pose
        anatomy = found ?? Anatomy()
        pointsAreGuessed = found == nil
        var sampler = Sampler(px: px, mask: Self.mask(objects, chosen, px), photo: photo, anatomy: anatomy, hasMask: chosen != nil)
        if found != nil {
            points = anatomy.points(bodyCenter: chosen == nil ? nil : sampler.bodyCenter())
        } else {
            points = Anatomy.guess(chosen == nil ? Self.middle(px) : sampler.mask, w: px.w, h: px.h)
            for p in points { sampler.guess[p.part] = p.position }
        }
        var r = sampler.read()
        r.labels = chosen.map { objects[$0].labels } ?? labels
        reading = r
    }

    /// The same photo with another object taken for the animal. Unknown numbers change nothing.
    public func choosing(_ candidate: Int) -> PhotoScan {
        guard objects.indices.contains(candidate), candidate != chosen else { return self }
        return PhotoScan(photo: photo, px: px, objects: objects, chosen: candidate)
    }

    /// Reads the colors again with corrected points. Moved points count fully, points marked as not visible leave their
    /// color to the other photos, and parts missing in `points` stay as found. Without any change the result is `reading`.
    /// Guessed points count (a little) as soon as one of them has been changed, so show them all.
    public func reading(with points: [PhotoPoint]) -> PhotoReading {
        var new = self.points
        for p in points {
            var p = p
            p.position = p.position.flatMap { $0.x.isFinite && $0.y.isFinite ? CGPoint(x: min(1, max(0, $0.x)), y: min(1, max(0, $0.y))) : nil }
            if let i = new.firstIndex(where: { $0.part == p.part }) { new[i] = p }
        }
        guard new != self.points else { return reading }
        let a = anatomy.corrected(new, found: self.points, guessed: pointsAreGuessed)
        var r = Sampler(px: px, mask: Self.mask(objects, chosen, px), photo: photo, anatomy: a, hasMask: hasMask).read()
        r.labels = reading.labels
        return r
    }

    private static func mask(_ objects: [Object], _ chosen: Int?, _ px: Pixels) -> [Bool] {
        chosen.map { objects[$0].mask } ?? [Bool](repeating: true, count: px.w * px.h)
    }

    /// Stands in for the outline when there is none.
    private static func middle(_ px: Pixels) -> [Bool] {
        (0..<px.w * px.h).map { i in
            let x = (Double(i % px.w) + 0.5) / Double(px.w) - 0.5, y = (Double(i / px.w) + 0.5) / Double(px.h) - 0.5
            return x * x + y * y < 0.09
        }
    }

    /// How much an object looks like the animal the photo was taken of.
    private static func object(_ mask: [Bool], _ px: Pixels, _ poses: [Anatomy]) -> Object? {
        guard let b = Mask.box(mask, w: px.w, h: px.h) else { return nil }
        let W = Double(px.w), H = Double(px.h)
        let box = CGRect(x: Double(b.x0) / W, y: Double(b.y0) / H, width: Double(b.x1 - b.x0 + 1) / W, height: Double(b.y1 - b.y0 + 1) / H)
        let size = Double(Mask.count(mask)) / (W * H)
        func holds(_ p: CGPoint) -> Bool {
            let x = Int(p.x * W), y = Int(p.y * H)
            return x >= 0 && y >= 0 && x < px.w && y < px.h && mask[y * px.w + x]
        }
        // The pose lying on this object. Some joints always miss it by a little.
        var pose: Anatomy?, joints = 0.0
        for p in poses {
            let all = p.confidence.values.reduce(0, +)
            let inside = p.joints.reduce(0) { $0 + (holds($1.value) ? p.confidence[$1.key] ?? 0 : 0) }
            if inside > all * 0.4, inside > joints { pose = p; joints = inside }
        }
        // People photograph their animal large and in the middle; a toy behind it may well have a pose, too.
        let central = 1 - min(1, hypot(box.midX - 0.5, box.midY - 0.5))
        let score = (joints + 0.5) * size.squareRoot() * (0.5 + central / 2)
        return Object(mask: mask, box: box, pose: pose, score: score, animal: joints > 2)
    }
}
