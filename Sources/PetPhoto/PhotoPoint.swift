import CoreGraphics
import Foundation

/// A place on the animal that the user can correct by hand.
public struct PhotoPoint: Identifiable, Hashable, Sendable {
    public enum Part: String, CaseIterable, Sendable { case eye, nose, earBase, earTip, back, belly, paw, tail }
    public let part: Part
    /// Fraction of the image, origin at the top left; nil = not visible in this photo.
    public var position: CGPoint?
    public var id: Part { part }
    public init(_ part: Part, at position: CGPoint?) { self.part = part; self.position = position }
}

/// Where things are on the animal: what Vision found, changed by what the user corrected.
struct Anatomy: Sendable {
    /// Vision's joint names without their prefix, fractions of the image from the top left.
    var joints: [String: CGPoint] = [:]
    var confidence: [String: Double] = [:]
    /// Only set by hand; otherwise the whole body counts as back and the chest is found between nose and paws.
    var back: CGPoint?, belly: CGPoint?
    var bellyConfidence = 0.0
    /// Parts placed or hidden by the user: their colors count fully, or not at all.
    var confirmed: Set<PhotoPoint.Part> = []
    var hidden: Set<PhotoPoint.Part> = []

    static let eyes = ["left_eye", "right_eye"]
    static let frontPaws = ["left_front_paw", "right_front_paw"]
    static let paws = frontPaws + ["left_back_paw", "right_back_paw"]
    static let tail = ["tail_bottom", "tail_middle", "tail_top"]

    /// How well the pose fits this photo as a whole: a few sure-looking joints among many missing ones
    /// are usually in the wrong place (small animal, seen from above).
    var trust: Double { min(1, pow(confidence.values.reduce(0, +) / 25 / 0.45, 2)) }

    /// A single tail joint is mostly a hind paw, so at least two have to be seen.
    var tailJoints: [String] {
        let seen = Self.tail.filter { (confidence[$0] ?? 0) >= 0.3 }
        return seen.count >= 2 || confirmed.contains(.tail) ? seen : []
    }

    private func surest(_ names: [String]) -> CGPoint? {
        names.max { (confidence[$0] ?? 0) < (confidence[$1] ?? 0) }.flatMap { joints[$0] }
    }

    /// The better seen ear.
    private var earSide: String {
        func sum(_ s: String) -> Double { ["bottom", "middle", "top"].reduce(0) { $0 + (confidence["\(s)_ear_\($1)"] ?? 0) } }
        return sum("left") >= sum("right") ? "left" : "right"
    }

    /// The points a pose stands for. `bodyCenter` is any place on the body away from head, ears and paws.
    func points(bodyCenter: CGPoint?) -> [PhotoPoint] {
        PhotoPoint.Part.allCases.map { part in
            switch part {
            case .eye: PhotoPoint(part, at: surest(Self.eyes))
            case .nose: PhotoPoint(part, at: joints["nose"])
            case .earBase: PhotoPoint(part, at: joints["\(earSide)_ear_bottom"])
            case .earTip: PhotoPoint(part, at: joints["\(earSide)_ear_top"])
            case .back: PhotoPoint(part, at: bodyCenter)
            case .belly: PhotoPoint(part, at: chest?.at)
            case .paw: PhotoPoint(part, at: surest(Self.paws))
            case .tail: PhotoPoint(part, at: surest(tailJoints))
            }
        }
    }

    /// The chest, halfway from the nose to the front paws.
    var chest: (at: CGPoint, confidence: Double)? {
        guard let nose = joints["nose"] else { return nil }
        let front = Self.frontPaws.compactMap { n in joints[n].map { ($0, confidence[n] ?? 0) } }
        guard front.count == 2 else { return nil }
        let paws = front[0].0.mid(front[1].0)
        return (nose.mid(paws), min(front[0].1, front[1].1))
    }

    /// Applies the user's points. A part left where it was found keeps all of its joints; a moved one is replaced.
    func corrected(_ points: [PhotoPoint], found: [PhotoPoint], guessed: Bool) -> Anatomy {
        var a = self
        var new: [PhotoPoint.Part: CGPoint?] = [:]
        for f in found { new[f.part] = .some(f.position) }
        var moved: Set<PhotoPoint.Part> = []
        for p in points {
            let old = found.first { $0.part == p.part }?.position
            let same = old.map { o in p.position.map { hypot(o.x - $0.x, o.y - $0.y) < 0.002 } ?? false } ?? (p.position == nil)
            if !same { moved.insert(p.part) }
            new[p.part] = .some(p.position)
        }
        func place(_ part: PhotoPoint.Part, instead names: [String], as name: String) {
            guard moved.contains(part) || guessed else { return }
            for n in names { a.joints[n] = nil; a.confidence[n] = nil }
            guard let p = new[part] ?? nil else { a.hidden.insert(part); return }
            a.joints[name] = p
            a.confidence[name] = moved.contains(part) ? 1 : 0.3      // a guess that was only looked at
            a.confirmed.insert(part)
        }
        place(.eye, instead: Self.eyes, as: "left_eye")
        place(.nose, instead: ["nose"], as: "nose")
        place(.paw, instead: Self.paws, as: "left_front_paw")
        place(.tail, instead: Self.tail, as: "tail_bottom")
        if guessed || moved.contains(.earBase) || moved.contains(.earTip) {
            let base = new[.earBase] ?? nil, tip = new[.earTip] ?? nil
            let sure = moved.contains(.earBase) || moved.contains(.earTip) ? 1 : 0.3
            for n in a.joints.keys where n.contains("_ear_") { a.joints[n] = nil; a.confidence[n] = nil }
            for (n, p) in [("bottom", base), ("middle", base.flatMap { b in tip.map(b.mid) }), ("top", tip)] {
                if let p { a.joints["left_ear_\(n)"] = p; a.confidence["left_ear_\(n)"] = sure }
            }
            if base == nil, tip == nil { a.hidden.insert(.earBase) } else { a.confirmed.insert(.earBase) }
        }
        if moved.contains(.back) {
            if let p = new[.back] ?? nil { a.back = p; a.confirmed.insert(.back) } else { a.hidden.insert(.back) }
        }
        if let p = new[.belly] ?? nil {
            // Kept as a point, because the nose or the paws it was derived from may have moved.
            a.belly = p; a.bellyConfidence = moved.contains(.belly) ? 1 : chest?.confidence ?? 0.3
            if moved.contains(.belly) || guessed { a.confirmed.insert(.belly) }
        } else {
            a.hidden.insert(.belly)
        }
        return a
    }

    // MARK: Without a pose

    /// A first guess from the outline alone, good enough to start dragging from: the head is where the outline
    /// is highest, the nose at its front, the tail at the other end.
    static func guess(_ mask: [Bool], w: Int, h: Int) -> [PhotoPoint] {
        guard let b = Mask.box(mask, w: w, h: h) else { return PhotoPoint.Part.allCases.map { PhotoPoint($0, at: nil) } }
        let bw = Double(b.x1 - b.x0 + 1), bh = Double(b.y1 - b.y0 + 1)
        // A raised tail is as high as the head, but thin: the head is where most of the upper third is.
        var upper = (x: 0.0, n: 0.0)
        for y in b.y0...min(b.y1, b.y0 + Int(bh * 0.35)) { for x in b.x0...b.x1 where mask[y * w + x] { upper.x += Double(x); upper.n += 1 } }
        /// u runs from the front of the animal to its rear, v from top to bottom.
        let middle = Double(b.x0) + bw / 2, headRight = upper.x / max(1, upper.n) > middle
        // The highest place on that side is an ear.
        var peak = CGPoint(x: middle, y: Double(b.y0))
        search: for y in b.y0...b.y1 {
            let row = (b.x0...b.x1).filter { mask[y * w + $0] && (Double($0) > middle) == headRight }
            if row.count >= 3 { peak = CGPoint(x: row[row.count / 2], y: min(b.y1, y + Int(bh * 0.03))); break search }
        }
        func at(_ u: Double, _ v: Double) -> CGPoint {
            CGPoint(x: Double(b.x0) + bw * (headRight ? 1 - u : u), y: Double(b.y0) + bh * v)
        }
        let side = bw > bh * 0.95
        let places: [PhotoPoint.Part: CGPoint] = side
            ? [.eye: at(0.17, 0.42), .nose: at(0.04, 0.48), .earBase: at(0.3, 0.32), .earTip: peak, .back: at(0.62, 0.5),
               .belly: at(0.42, 0.78), .paw: at(0.27, 0.96), .tail: at(0.97, 0.62)]
            : [.eye: at(0.4, 0.24), .nose: at(0.5, 0.33), .earBase: CGPoint(x: peak.x, y: Double(b.y0) + bh * 0.12), .earTip: peak,
               .back: at(0.8, 0.62), .belly: at(0.5, 0.6), .paw: at(0.4, 0.95)]
        return PhotoPoint.Part.allCases.map { part in
            PhotoPoint(part, at: places[part].flatMap { snap($0, to: mask, w: w, h: h) }.map {
                CGPoint(x: ($0.x + 0.5) / Double(w), y: ($0.y + 0.5) / Double(h))
            })
        }
    }

    /// The nearest pixel of the mask.
    static func snap(_ p: CGPoint, to mask: [Bool], w: Int, h: Int) -> CGPoint? {
        guard w > 0, h > 0, mask.count == w * h else { return nil }
        var best = Double.infinity, out: CGPoint?
        // Rows and places from the point outward, until nothing nearer can follow.
        let px = min(w - 1, max(0, Int(p.x.rounded()))), py = min(h - 1, max(0, Int(p.y.rounded())))
        func look(_ x: Int, _ y: Int) -> Bool {
            let dx = Double(x) - p.x, dy = Double(y) - p.y, d = dx * dx + dy * dy
            if d < best, mask[y * w + x] { best = d; out = CGPoint(x: x, y: y) }
            return d < best
        }
        for r in 0..<h where Double(r - 1) * Double(r - 1) < best || r < 2 {
            for y in r == 0 ? [py] : [py - r, py + r] where y >= 0 && y < h {
                var x = px
                while x >= 0, look(x, y) { x -= 1 }
                x = px + 1
                while x < w, look(x, y) { x += 1 }
            }
        }
        return out
    }
}

extension CGPoint {
    func mid(_ o: CGPoint) -> CGPoint { toward(o, 0.5) }
    func toward(_ o: CGPoint, _ t: Double) -> CGPoint { CGPoint(x: x + (o.x - x) * t, y: y + (o.y - y) * t) }
}
