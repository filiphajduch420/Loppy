import CoreGraphics
import PetCore

/// Dresses the shared skeleton: everything of a cat or dog except its head. All pieces are painted where they are on the
/// standing animal, so that markings run across the seams.
struct QuadCoat {
    let look: PetAppearance
    let q: Quad
    let rest: Quad.Joints
    private let box: CGRect
    /// How far up the legs the color of the paws reaches.
    var sock: Double
    /// Size of the ruff, 1 = ordinary long hair.
    let ruff: Double

    init(_ look: PetAppearance, _ q: Quad, sock: Double = 11, ruff: Double = 1) {
        self.look = look; self.q = q; self.sock = sock; self.ruff = ruff; rest = q.joints(RigPose()); box = q.trunk.boundingBoxOfPath
    }

    var long: Bool { look.fur == .long }
    var curly: Bool { look.fur == .curly }
    /// Tufts of a curly dog; other animals only get soft waves.
    var tuft: Double { look.species == .dog ? 2.7 : 1.5 }
    /// Curls all around a piece.
    func curled(_ p: CGPath, _ size: Double = 1, where on: (CGPoint) -> Bool = { _ in true }) -> CGPath {
        curly ? Shape.furry(p, every: look.species == .dog ? 6 : 7, curls: true) { on($0) ? tuft * size : 0 } : p
    }
    var back: PetColor { look[.back] }
    /// The dark mask, ears, legs and tail of a pointed coat.
    var points: PetColor? { look.pattern == .points ? look.patternColor : nil }
    var white: PetColor? { look.pattern == .bicolor ? look.patternColor : nil }
    static func far(_ c: PetColor) -> PetColor { c.mixed(c.shade, 0.3) }

    // MARK: Markings

    /// `limb`: on a thigh or shoulder only the markings continue, not the light belly.
    private func trunkCoat(_ c: CGContext, limb: Bool = false) {
        let y0 = box.minY, h = box.height, second = look.patternColor
        if !limb {
            Paint.linear(c, [look[.belly].cg(1), look[.belly].cg(0.9), look[.belly].cg(0)], [0, 0.4, 1],
                         from: CGPoint(2, y0 + h * 0.04), to: CGPoint(0, y0 + h * 0.46))
        }
        switch look.pattern {
        case .solid: break
        case .points:
            Paint.linear(c, [second.cg(0.3), second.cg(0)], [0, 1], from: CGPoint(box.minX, 0), to: CGPoint(box.minX + 22, 0))
        case .bicolor:      // chest, belly and a bib
            if !limb { Paint.linear(c, [second.cg, second.cg, second.cg(0)], [0, 0.86, 1], from: CGPoint(0, y0), to: CGPoint(-1, y0 + h * 0.36)) }
            Paint.blob(c, second, center: CGPoint(box.maxX - 7, y0 + h * 0.36), rx: 20, ry: h * 0.66, soft: 0.88)
        case .patches:
            var rng = SeededRandom(look.patternSeed)
            for i in 0..<4 {
                let x = box.minX + box.width * (0.08 + 0.21 * Double(i)) + Double.random(in: -4...4, using: &rng)
                let y = y0 + h * Double.random(in: 0.5...1, using: &rng), r = Double.random(in: 7...11, using: &rng) * (look.build == .slim ? 0.8 : 1)      // on a thin trunk large patches would be stripes
                for _ in 0..<3 {
                    let ox = Double.random(in: -0.6...0.6, using: &rng) * r, oy = Double.random(in: -0.4...0.4, using: &rng) * r
                    Paint.blob(c, second, center: CGPoint(x + ox, y + oy), rx: r, ry: r * 0.8, soft: 0.88)
                }
            }
        case .tabby:
            c.setFillColor(second.cg(0.62))
            for i in 0..<7 {        // tapering from the spine down
                let x = box.minX + 5 + Double(i) * (box.width - 12) / 6.4, w = 2.3, low = y0 + h * (i % 2 == 0 ? 0.3 : 0.42), top = box.maxY + 2
                c.addPath(Shape.closed((x - w, top), [(x + 1.5 - w, top - h * 0.3, x - w, low + h * 0.2, x - 4, low),
                                                      (x + 0.6 + w, low + h * 0.18, x + 2.6 + w, top - h * 0.3, x + w + 0.6, top),
                                                      (x + w, top, x, top, x - w, top)]))
                c.fillPath()
            }
            Paint.linear(c, [second.cg(0), second.cg(0.5)], [0, 1], from: CGPoint(0, box.maxY - 5.5), to: CGPoint(0, box.maxY - 1))
        }
        if curly { Paint.curls(c, box, on: back, soft: look.species != .dog) }
    }

    /// Coat of a leg by height above the ground.
    private func legCoat(_ c: CGContext, front: Bool, far: Bool) {
        func tone(_ p: PetColor) -> PetColor { far ? Self.far(p) : p }
        if look.pattern == .patches, front, !far {      // white legs under a patched coat stay white
            Paint.linear(c, [look[.belly].cg(0.6), look[.belly].cg(0)], [0, 1], from: CGPoint(0, sock * 2), to: CGPoint(0, sock * 3))
        }
        if look.pattern == .tabby {
            c.setStrokeColor(tone(look.patternColor).cg(0.6)); c.setLineWidth(2.2); c.setLineCap(.round)
            for k in 0..<3 {
                let y = sock * 0.95 + Double(k) * 5.2
                c.move(to: CGPoint(-60, y - 1)); c.addLine(to: CGPoint(60, y + 1)); c.strokePath()
            }
        }
        let paw = tone(points ?? white ?? look[.paws]), high = points != nil ? sock * 2.3 : white != nil ? sock * (front ? 5 : 1.1) : sock
        let hard = white != nil ? 0.8 : points != nil ? 0.3 : 0.45
        Paint.linear(c, [paw.cg, paw.cg, paw.cg(0)], [0, hard, 1], from: .zero, to: CGPoint(0, high * 1.25))
    }

    // MARK: Pieces

    private func leg(_ i: Int) -> [RigPart] {
        let far = i % 2 == 1, front = i < 2, l = rest.legs[i], ids = Quad.legParts[i]
        let w = front ? q.arm : q.leg, base = far ? Self.far(back) : back
        let line = back.contour, pawLine = (points ?? white)?.contour ?? line
        let full = curly && look.species == .dog ? (front ? 1.06 : 1.18) : 1        // legs like columns
        let ankle = min(w.2 * full, l.end.y + 1.2)           // thick short legs end at the ground
        let pawPath = q.pawPath(l.paw, ankle: l.end, radius: min(w.2, ankle))
        let lowPath = curled(Shape.limb(l.bend, w.1 * full, l.end, ankle), front ? 0.6 : 0.8) { p in
            p.y > max(l.end.y, q.paw.height) + 1 && p.y < l.bend.y && (!front || p.x > l.end.x)      // the front legs lie on their back side
        }
        var topPath = Shape.limb(l.top, w.0, l.bend, w.1)
        if long, !front {
            topPath = Shape.furry(topPath, every: 5.5) { p in p.x < l.top.x - w.0 * 0.2 && p.y < l.top.y + 3 ? 3.4 : 0 }
        }
        if !front { topPath = curled(topPath) { p in p.x < l.top.x - w.0 * 0.3 && p.y < l.top.y + 3 } }
        let paw = RigPart(id: ids.2, path: pawPath, outline: pawLine) { c in
            Paint.fur(c, pawPath, base: base, depth: 0.45, edge: 0.8, open: [.init(l.end, w.2 * 2)]) { c in
                legCoat(c, front: front, far: far)
                c.setStrokeColor((points ?? white ?? look[.paws]).shade.cg(0.32)); c.setLineWidth(0.8); c.setLineCap(.round)
                for dx in [0.42, 0.72] {        // toes
                    let x = l.paw.x + q.paw.front * dx
                    c.move(to: CGPoint(x, 1.2)); c.addQuadCurve(to: CGPoint(x + 0.7, 3.4), control: CGPoint(x - 0.3, 2.4)); c.strokePath()
                }
            }
        }
        let low = RigPart(id: ids.1, path: lowPath, outline: line) { c in
            Paint.fur(c, lowPath, base: base, depth: 0, edge: 0.8, open: [.init(l.bend, w.1 * 2), .init(l.end, w.2 * 2)]) { legCoat($0, front: front, far: far) }
        }
        let top = RigPart(id: ids.0, path: topPath, outline: line) { c in
            let melt: [Paint.Joint] = far ? [] : front ? [.init(l.top + CGPoint(0, w.0 * 0.75), w.0 * 1.15)] : [.init(l.top + CGPoint(-w.0 * 0.2, w.0 * 0.75), w.0 * 1.15)]
            Paint.fur(c, topPath, base: base, depth: 0, edge: front ? 0.7 : 0.62, open: [.init(l.bend, w.1 * 2)] + (front ? [.init(l.top, w.0 * 1.7)] : []), melt: melt) { c in
                if !far { trunkCoat(c, limb: true) }
                legCoat(c, front: front, far: far)
            }
        }
        return [paw, low, top]
    }

    private func tail() -> [RigPart] {
        let n = q.tailAngles.count, second = look.patternColor, bushy = look.shape.tail == .curled
        return (0..<n).map { i in
            let a = rest.tail[i], b = rest.tail[i + 1], u = Double(i) / Double(n), v = Double(i + 1) / Double(n)
            let ra = q.tailThickness(u), rb = q.tailThickness(v)
            var path = Shape.limb(a, ra, b, rb)
            let dir = b - a
            if long {       // hair hangs from the lower side and the tip
                let across = CGPoint(-dir.y, dir.x) * (1 / dir.length)
                if i == n - 1 { path = Shape.limb(a, ra * (bushy ? 1 : 1.3), b + dir * 0.7, bushy ? 3 : 0.7) }      // the tip runs out in a point
                path = Shape.furry(path, every: bushy ? 4.5 : 6.5, lay: dir * ((bushy ? 0.7 : 1.1) / dir.length)) { p in
                    let s = (p.x - a.x) * across.x + (p.y - a.y) * across.y
                    let t = ((p.x - a.x) * dir.x + (p.y - a.y) * dir.y) / (dir.length * dir.length)
                    return t > 0.02 && t < 1 ? (bushy ? (s > 0 ? 3 : 1) : s > 0 ? 4.4 : 2.4) * (i == n - 1 ? 0.6 : 1) : 0
                }
            }
            path = curled(path, n < 5 && i == n - 1 ? 1.2 : 0.8) { i == n - 1 || ($0 - a).length > ra * 0.9 && ($0 - b).length > rb * 0.9 }
            var color = points ?? look[.tail]
            if look.pattern == .patches, i < n / 2 { color = second }
            if look.pattern == .bicolor, i >= n - max(1, n / 4) { color = second }
            let shape = path
            return RigPart(id: PartID.tails[i], path: shape, outline: color.contour) { c in
                Paint.fur(c, shape, base: color, depth: 0, edge: 0.8,
                          open: (i > 0 ? [.init(a, ra * 2)] : []) + (i < n - 1 ? [.init(b, rb * 2)] : [])) { c in
                    guard look.pattern == .tabby else { return }
                    if i == n - 1 || (i > 0 && (n - i) % 2 == 1) { c.setFillColor(second.cg(i == n - 1 ? 0.8 : 0.62)); c.fill(shape.boundingBoxOfPath.insetBy(dx: -2, dy: -2)) }
                }
            }
        }
    }

    /// The trunk and everything behind the head, back to front.
    func body() -> [RigPart] {
        let line = back.contour, h = box.height
        var trunk = q.trunk
        if long {
            trunk = Shape.furry(trunk) { p in
                p.y < box.minY + h * 0.3 ? min(3.6, max(0, box.minY - 1)) : p.x > box.maxX - 9 && p.y < box.minY + h * 0.8 ? 4.2 * ruff : 0
            }
        }
        let torso = curled(trunk)
        var neck = Shape.limb(rest.neck, q.neckRadius.0, rest.head, q.neckRadius.1)
        let axis = rest.head - rest.neck
        if long {
            neck = Shape.furry(neck, every: 5.5) { p in
                (p.x - rest.neck.x) * axis.y - (p.y - rest.neck.y) * axis.x > q.neckRadius.1 * 5 && p.y < rest.head.y ? 5 * ruff : 0
            }
        }
        neck = curled(neck, 0.9)
        let collar = neck, nape = back.contour
        // Twice: whole behind the trunk, and in front of it dissolving into the shoulder.
        func neckPart(_ id: PartID, melt: [Paint.Joint]) -> RigPart {
            RigPart(id: id, path: collar, outline: id == .neckBack ? nape : nil) { c in
                Paint.fur(c, collar, base: back, depth: 0, edge: 0.7, open: [.init(rest.head, q.neckRadius.1 * 1.4), .init(rest.neck, q.neckRadius.0 * 1.8)],
                          melt: melt) { c in
                    trunkCoat(c, limb: true)
                    guard let white else { return }
                    let side = CGPoint(axis.y, -axis.x) * (1 / axis.length), mid = (rest.neck + rest.head) * 0.5
                    Paint.linear(c, [white.cg(0), white.cg], [0, 1], from: mid + side * 1, to: mid + side * 2.5)
                }
            }
        }
        let body = RigPart(id: .torso, path: torso, outline: line) { c in Paint.fur(c, torso, base: back) { trunkCoat($0) } }
        return leg(3) + leg(1) + tail().reversed() + [neckPart(.neckBack, melt: []), body, neckPart(.neck, melt: [.init(rest.neck, q.neckRadius.0 * 1.5)])] + leg(2) + leg(0)
            + (neckwear.map { [$0] } ?? [])
    }

    private var neckwear: RigPart? {
        let axis = rest.head - rest.neck, along = axis * (1 / axis.length), out = CGPoint(along.y, -along.x)
        let at = rest.neck + axis * Quad.collarAt, r = q.neckRadius.0 + (q.neckRadius.1 - q.neckRadius.0) * Quad.collarAt + q.mane * 0.4
        return Wear.neck(look.outfit, nape: at - out * (r * 0.98), throat: at + out * (r * 1.02), sag: along * (-r * 0.55), size: r / 11)
    }
}
