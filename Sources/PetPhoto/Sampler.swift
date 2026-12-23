import CoreGraphics
import Foundation
import PetCore

/// Reads the colors of one animal at the places its anatomy gives. No Vision here, so it can run again
/// whenever the user moves a point.
struct Sampler {
    let px: Pixels
    let mask: [Bool]
    /// The photo itself, for the eyes, which are only a few pixels wide in the small picture.
    let photo: CGImage?
    let anatomy: Anatomy
    /// False when the photo could not be cut out: then only places the anatomy names are read, never "the rest".
    let hasMask: Bool
    /// Points guessed from the outline, for animals without a pose.
    var guess: [PhotoPoint.Part: CGPoint] = [:]

    /// The color of lit fur: shadows between hairs and glints are left out. A black coat's sheen misleads more than its
    /// shadows, so on the open `body` the range taken moves down with the lightness.
    static func furColor(_ list: [OKLab], body: Bool = false) -> OKLab? {
        guard list.count >= 12 else { return nil }
        let s = list.sorted { $0.L < $1.L }
        let light = body ? min(1, max(0, (s[s.count / 2].L - 0.28) / 0.17)) : 1
        let low = Int(Double(s.count) * (0.2 + 0.25 * light)), high = Int(Double(s.count) * (0.55 + 0.3 * light))
        return OKLab.mean(s[low..<max(low + 1, high)].map { ($0, 1) })
    }

    private func at(_ n: String) -> CGPoint? { anatomy.joints[n].map(pixel) }
    private func pixel(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * Double(px.w), y: p.y * Double(px.h)) }
    private func conf(_ n: String) -> Double { anatomy.confidence[n] ?? 0 }

    /// Fur within `radius`, without the part nearer than `hole`.
    private func disc(_ c: CGPoint, _ radius: Double, hole: Double = 0) -> [OKLab] {
        let R = min(4096, max(2, radius))
        guard c.x > -R, c.y > -R, c.x < Double(px.w) + R, c.y < Double(px.h) + R else { return [] }
        let x0 = max(0, Int(c.x - R)), x1 = min(px.w - 1, Int(c.x + R)), y0 = max(0, Int(c.y - R)), y1 = min(px.h - 1, Int(c.y + R))
        guard x0 <= x1, y0 <= y1 else { return [] }
        var out: [OKLab] = []
        for y in y0...y1 { for x in x0...x1 where mask[y * px.w + x] {
            let dx = Double(x) - c.x, dy = Double(y) - c.y, d = dx * dx + dy * dy
            if d <= R * R, d >= hole * hole { out.append(px.lab(y * px.w + x)) }
        } }
        return out
    }

    func read() -> PhotoReading {
        var r = PhotoReading()
        r.joints = anatomy.joints; r.confidence = anatomy.confidence
        let area = Mask.count(mask)
        r.coverage = hasMask ? Double(area) / Double(px.w * px.h) : 0
        // Without a mask the animal's size is unknown; assume it fills a good part of the picture.
        let size = hasMask ? Double(area).squareRoot() : Double(min(px.w, px.h)) * 0.5
        let trust = anatomy.trust, sure = anatomy.confirmed, hidden = anatomy.hidden

        func put(_ region: CoatRegion, _ color: OKLab?, _ weight: Double, _ part: PhotoPoint.Part) {
            guard !hidden.contains(part), let color, weight > 0 else { return }
            r.samples[region] = .init(color: color, weight: sure.contains(part) ? weight : weight * (region == .back ? 1 : trust))
        }

        // Ears: along each ear; a tip below its root means hanging ears.
        var earPixels: [OKLab] = [], earWeight = 0.0, drop = 0.0
        for side in ["left", "right"] {
            let names = ["bottom", "middle", "top"].map { "\(side)_ear_\($0)" }
            let c = names.map(conf).filter { $0 > 0 }
            if c.count == 3, let root = at(names[0]), let m = at(names[1]), let tip = at(names[2]) {
                for p in [root.toward(m, 0.6), m, m.mid(tip)] { earPixels += disc(p, size * 0.035) }
                let w = c.reduce(0, +) / 3
                earWeight += w
                drop += w * (tip.y - root.y) / size
            } else if sure.contains(.earBase), let p = at(names[0]) ?? at(names[2]) {
                earPixels += disc(p, size * 0.035); earWeight += conf(names[0]) + conf(names[2])
            }
        }
        put(.ears, Self.furColor(earPixels), earWeight, .earBase)
        if earWeight > 0.15, drop != 0 { r.ears = drop / earWeight > 0.02 ? .floppy : .upright }

        // Head.
        let eyes = Anatomy.eyes.compactMap(at)
        let nose = at("nose")
        let e = eyes.count == 2 ? eyes[0].mid(eyes[1]) : eyes.first
        if let nose {
            // Around the nose, not on it: a dog's nose is black whatever its muzzle.
            let leather = min(size * 0.022, e.map { hypot($0.x - nose.x, $0.y - nose.y) * 0.25 } ?? .infinity)
            put(.muzzle, Self.furColor(disc(nose, size * 0.055, hole: leather)), conf("nose"), .nose)
        }
        if let nose, let e {
            let brow = CGPoint(x: e.x + (e.x - nose.x) * 0.5, y: e.y + (e.y - nose.y) * 0.5)
            // Two eyes and a nose in plausible places, or the guess counts for little.
            let two = eyes.count == 2 ? min(conf("left_eye"), conf("right_eye")) : sure.contains(.eye) ? conf("left_eye") : 0.1
            put(.face, Self.furColor(disc(brow, size * 0.08)), two * min(1, conf("nose") * 2.5), .eye)
        }

        // Paws, chest and tail.
        var paws: [OKLab] = [], pawWeight = 0.0
        for n in Anatomy.paws {
            guard let p = at(n), conf(n) >= 0.25 else { continue }
            paws += disc(p, size * 0.03); pawWeight += conf(n) / 2
        }
        put(.paws, Self.furColor(paws), pawWeight, .paw)
        if let c = anatomy.belly.map({ ($0, anatomy.bellyConfidence) }) ?? anatomy.chest {
            // The strip of belly seen from the side is narrow, but a point placed by hand is on it.
            put(.belly, Self.furColor(disc(pixel(c.0), size * (sure.contains(.belly) ? 0.04 : 0.07))), c.1, .belly)
        }
        let tail = anatomy.tailJoints
        put(.tail, Self.furColor(tail.compactMap(at).flatMap { disc($0, size * 0.03) }),
            tail.map(conf).reduce(0, +) / Double(max(1, tail.count)), .tail)

        // The body: everything that is not near the head, the ears or the paws.
        if hasMask {
            let body = bodyMask(size: size)
            let marks = CoatMarks(px, body: body, whole: mask, size: size)
            r.marks = marks
            r.bodySplit = marks.split.map { ($0.light, $0.dark, $0.darkShare) }
            var fur: [OKLab] = []
            for y in stride(from: 0, to: px.h, by: 2) { for x in stride(from: 0, to: px.w, by: 2) where body[y * px.w + x] {
                fur.append(px.lab(y * px.w + x))
            } }
            var color = Self.furColor(fur, body: true)
            // On a two-colored animal the mean could be a color it does not have.
            if let s = marks.split { color = s.darkShare > 0.5 ? s.dark : s.light } else if let s = marks.whole, s.isCertain { color = s.coat(of: fur) ?? color }
            if anatomy.joints.isEmpty, let s = marks.whole, s.isCredible {
                let found = ends(s, back: s.coat(of: fur), marks: marks, size: size)
                for (region, c) in found { r.samples[region] = .init(color: c, weight: 0.3) }
                if !found.isEmpty { color = s.coat(of: fur) ?? color }
            }
            // Head-on photos show little of the back, so they count less.
            put(.back, color, min(1, Double(fur.count * 4) / Double(max(1, area)) * 2), .back)
        }
        if let b = anatomy.back { put(.back, Self.furColor(disc(pixel(b), size * 0.1)), 1, .back) }

        if let photo, !hidden.contains(.eye), let nose = anatomy.joints["nose"] {
            r.samples[.eyes] = EyeReader(photo: photo, face: r.samples[.face]?.color)
                .read(Anatomy.eyes.compactMap { n in anatomy.joints[n].map { ($0, anatomy.confidence[n] ?? 0) } }, nose: nose)
        }
        return r
    }

    /// Without a pose the ends of the animal are only guessed, but when it wears two clearly different coats, a guess is
    /// good enough to tell which of the two is there. Used only when together they make a coat animals have; anything
    /// else is more likely a wrong guess or a shadow.
    private func ends(_ s: CoatMarks.Split, back: OKLab?, marks: CoatMarks, size: Double) -> [CoatRegion: OKLab] {
        let places: [(PhotoPoint.Part, CoatRegion, Double)] = [(.earTip, .ears, 0.035), (.nose, .muzzle, 0.055), (.paw, .paws, 0.03), (.belly, .belly, 0.07)]
        var out: [CoatRegion: OKLab] = [:]
        for (part, region, radius) in places { out[region] = guess[part].flatMap { s.coat(of: disc(pixel($0), size * radius)) } }
        if (marks.split?.areas ?? 0) >= 2 { return out }                              // patches
        guard out[.ears] == s.dark else { return [:] }
        if [out[.muzzle], out[.paws], out[.belly]].filter({ $0 == s.light }).count >= 2 {
            // White (or tan) in front and below: on a dark animal, or on a light one with a saddle.
            return s.darkShare >= 0.5 ? (back == s.dark ? out : [:]) : (marks.split?.isCertain == true ? out : [:])
        }
        guard out[.muzzle] == s.dark, out[.paws] == s.dark, back == s.light else { return [:] }
        out[.belly] = nil
        return out                                                                   // points
    }

    func bodyMask(size: Double) -> [Bool] {
        var out = mask
        // Head and legs are unknown without a pose, so only the middle of the rump is safe to call body.
        if anatomy.joints.isEmpty, let g = guess[.back].map(pixel) {
            out = [Bool](repeating: false, count: mask.count)
            let R = size * 0.4
            for y in stride(from: max(0, Int(g.y - R)), through: min(px.h - 1, Int(g.y + R)), by: 1) {
                let dy = Double(y) - g.y, half = (max(0, R * R - dy * dy)).squareRoot()
                let x0 = max(0, Int((g.x - half).rounded(.up))), x1 = min(px.w - 1, Int(g.x + half))
                if abs(dy) <= R, x0 <= x1 { let row = y * px.w; out.replaceSubrange(row + x0...row + x1, with: mask[row + x0...row + x1]) }
            }
        }
        for (n, joint) in anatomy.joints {
            let R: Double
            if n.contains("ear") { R = size * 0.13 } else if n.contains("eye") || n == "nose" { R = size * 0.24 }
            else if n.contains("paw") || n.contains("knee") { R = size * 0.11 } else { continue }
            let c = pixel(joint)
            let x0 = max(0, Int(c.x - R)), x1 = min(px.w - 1, Int(c.x + R)), y0 = max(0, Int(c.y - R)), y1 = min(px.h - 1, Int(c.y + R))
            guard x0 <= x1, y0 <= y1 else { continue }
            for y in y0...y1 { for x in x0...x1 {
                let dx = Double(x) - c.x, dy = Double(y) - c.y
                if dx * dx + dy * dy < R * R { out[y * px.w + x] = false }
            } }
        }
        return out
    }

    /// The body pixel closest to the body's middle.
    func bodyCenter() -> CGPoint? {
        let body = bodyMask(size: Double(Mask.count(mask)).squareRoot())
        var x = 0.0, y = 0.0, n = 0.0
        for i in body.indices where body[i] { x += Double(i % px.w); y += Double(i / px.w); n += 1 }
        guard n > 0 else { return nil }
        return Anatomy.snap(CGPoint(x: x / n, y: y / n), to: body, w: px.w, h: px.h).map {
            CGPoint(x: ($0.x + 0.5) / Double(px.w), y: ($0.y + 0.5) / Double(px.h))
        }
    }
}

/// The color of the iris, only when there is no doubt: a colored ring around a black pupil, large enough to see.
struct EyeReader {
    let photo: CGImage
    let face: OKLab?

    /// Joints are fractions of the photo from its top left.
    func read(_ eyes: [(CGPoint, Double)], nose: CGPoint) -> PhotoReading.Sample? {
        let W = Double(photo.width), H = Double(photo.height)
        var found: [(OKLab, Double)] = []
        for (p, confidence) in eyes where confidence >= 0.4 {
            // An eye is roughly a third as wide as its distance from the nose; the joint may be a little off.
            let c = CGPoint(x: p.x * W, y: p.y * H), reach = hypot(c.x - nose.x * W, c.y - nose.y * H) * 0.3
            guard reach >= 14, reach < 600 else { continue }
            let rect = CGRect(x: c.x - reach, y: c.y - reach, width: reach * 2, height: reach * 2).integral
                .intersection(CGRect(x: 0, y: 0, width: W, height: H))
            guard !rect.isEmpty, let crop = photo.cropping(to: rect), let px = Pixels(crop, maxWidth: 96, maxHeight: 96),
                  px.w > 12, px.h > 12, let iris = iris(px) else { continue }
            found.append((iris, confidence))
        }
        // Two eyes that disagree were not both eyes.
        if found.count == 2, found[0].0.distance(found[1].0) > 0.15 { return nil }
        return OKLab.mean(found).map { .init(color: $0, weight: found.map(\.1).max() ?? 0) }
    }

    func iris(_ px: Pixels) -> OKLab? {
        var pupil: (x: Double, y: Double, n: Double) = (0, 0, 0)
        for i in 0..<px.w * px.h where px.lab(i).L < 0.27 { pupil.x += Double(i % px.w); pupil.y += Double(i / px.w); pupil.n += 1 }
        let all = Double(px.w * px.h)
        guard pupil.n > all * 0.015, pupil.n < all * 0.45 else { return nil }
        let c = (x: pupil.x / pupil.n, y: pupil.y / pupil.n), r = (pupil.n / .pi).squareRoot()
        // The pupil is one dark spot, not a dark eyelid line or black fur at the side.
        var inside = 0.0, ring: [OKLab] = [], ringSize = 0.0
        for y in 0..<px.h { for x in 0..<px.w {
            let d = hypot(Double(x) - c.x, Double(y) - c.y), p = px.lab(y * px.w + x)
            if d < r, p.L < 0.27 { inside += 1 }
            if d > r, d < r * 1.9 {
                ringSize += 1
                if p.L > 0.35, p.L < 0.88, p.chroma > 0.055, face.map({ p.distance($0) > 0.09 }) ?? true { ring.append(p) }
            }
        } }
        guard inside > pupil.n * 0.6, ring.count >= 40, Double(ring.count) > ringSize * 0.45, let m = OKLab.mean(ring.map { ($0, 1) })
        else { return nil }
        // One color all around; hues no iris has are flash, skin or a toy.
        guard ring.reduce(0, { $0 + hypot($1.a - m.a, $1.b - m.b) }) / Double(ring.count) < 0.045 else { return nil }
        let hue = atan2(m.b, m.a) * 180 / .pi
        return (hue > 40 || hue < -80) ? m : nil        // amber, yellow, green, blue
    }
}
