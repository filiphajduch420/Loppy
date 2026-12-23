import CoreGraphics
import Foundation
import PetCore
import QuartzCore
import Synchronization
import Testing
@testable import PetArt

/// Pixels that are not transparent, and whether any of them touches the edge.
private func ink(_ img: CGImage) -> (count: Int, touchesEdge: Bool) {
    let w = img.width, h = img.height
    var a = [UInt8](repeating: 0, count: w * h)
    let c = CGContext(data: &a, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                      bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)!
    c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    var n = 0, edge = false
    for y in 0..<h { for x in 0..<w where a[y * w + x] > 20 {
        n += 1
        if x == 0 || y == 0 || x == w - 1 || y == h - 1 { edge = true }
    } }
    return (n, edge)
}

@Test(arguments: PetPose.allCases) func everyPoseIsDrawnInsideItsCanvas(_ pose: PetPose) throws {
    for look in [Samples.agouti, Samples.lop, Samples.mackerel, Samples.terrier] {
        for u in [0.0, 0.14, 0.27, 0.5, 0.72, 0.86, 1] {
            let img = try #require(PetRenderer.image(look, pose: pose, at: u, pixelHeight: 200))
            let i = ink(img)
            #expect(i.count > 3000, "\(pose) at \(u)")
            #expect(!i.touchesEdge, "\(look.species) \(pose) at \(u) is cut off")
        }
    }
}

@Test func markingsAreTheSameEveryTime() throws {
    func bytes() throws -> CFData { try #require(PetRenderer.image(Samples.lop, pixelHeight: 200)?.dataProvider?.data) }
    #expect(try bytes() == bytes())
}

@Test(arguments: Species.allCases) func patchesDependOnTheSeedAlone(_ s: Species) throws {
    var look = Samples.standard(s); look.pattern = .patches
    func bytes(_ l: PetAppearance) throws -> CFData { try #require(PetRenderer.image(l, pixelHeight: 120)?.dataProvider?.data) }
    var other = look; other.patternSeed += 1
    #expect(try bytes(look) == bytes(look))
    #expect(try bytes(look) != bytes(other))
}

/// F6, also when previews are drawn on several threads at once.
@Test func picturesDrawnAtTheSameTimeAreTheSame() throws {
    @Sendable func bytes() -> Data? { (PetRenderer.image(Samples.terrier, pixelHeight: 200)?.dataProvider?.data).map { $0 as Data } }
    let first = try #require(bytes()), different = Mutex(0)
    DispatchQueue.concurrentPerform(iterations: 150) { _ in if bytes() != first { different.withLock { $0 += 1 } } }
    #expect(different.withLock { $0 } == 0)
}

private let shapes: [BodyShape] = BodyShape.Legs.allCases.flatMap { l in BodyShape.Muzzle.allCases.flatMap { m in BodyShape.Tail.allCases.map { BodyShape(legs: l, muzzle: m, tail: $0) } } }

/// Every combination of fur, build and pattern with both kinds of ears in turn. The shapes take turns as well, so that each of
/// them meets every build and fur.
private func looks(_ s: Species) -> [PetAppearance] {
    var all: [PetAppearance] = []
    for f in FurLength.allCases { for b in Build.allCases { for (i, p) in CoatPattern.allCases.enumerated() {
        var l = Samples.standard(s); l.fur = f; l.build = b; l.pattern = p
        l.ears = EarStyle.allCases[(i + all.count / 5) % 2]
        if s != .rabbit { l.shape = shapes[all.count * 7 % shapes.count] }
        all.append(l)
    } } }
    return all
}

/// Every shape with every build; ears and fur take turns.
private func bodies(_ s: Species) -> [PetAppearance] {
    var all: [PetAppearance] = []
    for b in Build.allCases { for (i, shape) in (s == .rabbit ? Array(shapes.prefix(6)) : shapes).enumerated() {
        var l = Samples.standard(s); l.build = b; l.shape = s == .rabbit ? BodyShape() : shape
        l.fur = FurLength.allCases[(i + i / 3 + i / 9 + all.count / 27) % 3]; l.ears = EarStyle.allCases[(i + all.count / 27) % 2]
        all.append(l)
    } }
    return all
}

/// The usual body with every combination of ears, fur and build.
private func usual(_ s: Species) -> [PetAppearance] {
    EarStyle.allCases.flatMap { e in FurLength.allCases.flatMap { f in Build.allCases.map { b in
        var l = Samples.standard(s); l.ears = e; l.fur = f; l.build = b; return l
    } } }
}

private func name(_ l: PetAppearance) -> String { "\(l.shape.legs) legs, \(l.shape.muzzle) muzzle, \(l.shape.tail) tail, \(l.ears) \(l.fur) \(l.build)" }

/// The separate pieces in a picture; more than one is a gap between parts of the body. And whether any of them touches the edge.
private func pieces(_ img: CGImage) -> (sizes: [Int], touchesEdge: Bool) {
    let w = img.width, h = img.height
    var a = [UInt8](repeating: 0, count: w * h)
    let c = CGContext(data: &a, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                      bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)!
    c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    var sizes: [Int] = [], stack: [Int] = [], edge = false
    a.withUnsafeMutableBufferPointer { a in
        for i in 0..<(w * h) where a[i] > 20 {
            var n = 0
            stack.append(i); a[i] = 0
            while let j = stack.popLast() {     // every pixel is pushed once at most
                n += 1
                let x = j % w
                if x == 0 || x == w - 1 || j < w || j >= w * (h - 1) { edge = true; continue }
                for k in [j - 1, j + 1, j - w, j + w] where a[k] > 20 { a[k] = 0; stack.append(k) }
            }
            sizes.append(n)
        }
    }
    return (sizes, edge)
}

/// A pose put together as on the desktop: the bitmaps of the parts are painted once and then only moved.
private func assembled(_ parts: [PetRenderer.PartImage], _ look: PetAppearance, _ pose: RigPose, unit k: CGFloat) -> CGImage? {
    let box = PetShape.canvas(look), t = look.rig.transforms(pose)
    guard let c = PetRenderer.context(Int(box.width * k), Int(box.height * k)) else { return nil }
    c.scaleBy(x: k, y: k); c.translateBy(x: -box.minX, y: -box.minY)
    for p in parts {
        guard let m = t[p.id] else { continue }
        c.saveGState(); c.concatenate(m); c.draw(p.image, in: p.frame); c.restoreGState()
    }
    return c.makeImage()
}

/// A1: every combination of species, ears, fur, build, pattern and pose is one whole animal inside its canvas.
@Test(arguments: Species.allCases, EarStyle.allCases) func everyCombinationIsWhole(_ s: Species, _ e: EarStyle) throws {
    var i = 0
    for look in looks(s) where look.ears == e {
        let unit = 0.55        // finer than the smallest animal on a plain screen
        let parts = PetRenderer.layers(look, unit: unit, scale: 1)
        for pose in PetPose.allCases {
            i += 1
            let u = [0.5, 0.27, 0.14, 0.72, 0.86, 0.35][i % 6]
            let img = try #require(assembled(parts, look, s.rig.pose(pose, at: u), unit: unit)), (n, cut) = pieces(img)
            #expect(n.count == 1 && n[0] > 400, "\(name(look)) \(look.pattern) \(pose) at \(u): \(n)")
            #expect(!cut, "\(name(look)) \(look.pattern) \(pose) at \(u) is cut off")
        }
    }
}

/// The same with something on: every neckwear and hat on every kind of body, in every pose.
@Test(arguments: Species.allCases) func dressedAnimalsAreWholeToo(_ s: Species) throws {
    var i = 0
    for base in [Samples.standard(s)] + Samples.kinds(s).map(\.1) + (s == .rabbit ? [Samples.lop, Samples.dutch] : []) {
        for (n, neck) in Outfit.Neck.allCases.enumerated() {
            var look = base
            look.outfit = Outfit(neck: neck, neckColor: Outfit.red, hat: Outfit.Hat.allCases[(n + i) % Outfit.Hat.allCases.count], hatColor: Outfit.blue)
            let parts = PetRenderer.layers(look, unit: 0.55, scale: 1)
            for pose in PetPose.allCases {
                i += 1
                let u = [0.5, 0.27, 0.72, 0.35][i % 4]
                let img = try #require(assembled(parts, look, s.rig.pose(pose, at: u), unit: 0.55)), (sizes, cut) = pieces(img)
                #expect(sizes.count == 1, "\(name(look)) \(look.outfit.neck) \(look.outfit.hat) \(pose) at \(u): \(sizes)")
                #expect(!cut, "\(name(look)) \(look.outfit.neck) \(look.outfit.hat) \(pose) at \(u) is cut off")
            }
        }
    }
}

@Test func toysAndTreatsAreDrawn() throws {
    let b = try #require(Prop.ball(unit: 0.5, scale: 2))
    #expect(ink(b.image).count > 80 && !ink(b.image).touchesEdge)
    for s in Species.allCases {
        let p = try #require(Prop.snack(s, unit: 0.5, scale: 2))
        #expect(ink(p.image).count > 80, "\(s)")
    }
}

// MARK: Movements over time

/// A step of a species in rig units, as `PetLayer` plays it.
private func walk(_ s: Species, from: RigPose = RigPose(), phase: Double? = nil, way: Double, seconds: Double, tired: Bool = false, pace: Double = 1) -> Movement {
    Movement(s, .walk, from: from, duration: seconds, walk: (phase ?? s.rig.gait.start, way / (s.rig.gait.stride * pace)), tired: tired)
}

private func outline(_ rig: any Rig, _ parts: [RigPart], _ p: RigPose) -> CGRect {
    let t = rig.transforms(p)
    return parts.reduce(CGRect.null) { box, part in
        guard part.id != .eyelid, part.id != .eye, let m = t[part.id] else { return box }
        return box.union(Shape.moved(part.path, m).boundingBoxOfPath)
    }
}

/// The whole movement, with breath, tail and all, stays inside the canvas and above the ground.
@Test(arguments: Species.allCases) func movementsStayInTheCanvasAndAboveTheGround(_ s: Species) {
    let unit = 72 / PetShape.height(s)
    // The lowest arcs the planner makes, at 72 points.
    let hop = PetStep(pose: .walk, from: .zero, to: CGPoint(x: 40, y: 0), apex: 11, duration: 0.46, facingRight: true)
    let jump = PetStep(pose: .jump, from: .zero, to: CGPoint(x: 70, y: 0), apex: 21, duration: 0.6, facingRight: true)
    let binky = PetStep(pose: .special, from: .zero, to: .zero, apex: 30, duration: 0.8, facingRight: true)
    for look in usual(s) + bodies(s) {
        let rig = look.rig, parts = rig.parts(), room = PetShape.canvas(look).insetBy(dx: 1.3, dy: 1.3)
        var moves: [(Movement, PetStep?)] = PetPose.allCases.filter { $0 != .walk && $0 != .jump && !($0 == .special && s == .rabbit) }
            .map { (Movement(s, $0, from: RigPose(), duration: 1.6), nil) }
        moves.append((Movement(s, .jump, from: RigPose(), duration: jump.duration), jump))
        moves.append((walk(s, way: 90, seconds: 1.2, pace: rig.pace), nil))
        moves.append((walk(s, way: 45, seconds: 1.4, tired: true, pace: rig.pace), nil))
        if s == .rabbit {
            moves.append((Movement(s, .walk, from: RigPose(), duration: hop.duration), hop))
            moves.append((Movement(s, .special, from: RigPose(), duration: binky.duration), binky))
        }
        for (move, step) in moves {
            let steps = look.shape == BodyShape() ? 10 : 6
            for i in 0...steps {
                let u = Double(i) / Double(steps), box = outline(rig, parts, move.joints(at: u * move.length))
                #expect(room.contains(box), "\(name(look)) \(move.pose) at \(u): \(box)")
                if move.pose == .held || move.pose == .fall { continue }        // in the air
                #expect(box.minY + (step?.position(at: u).y ?? 0) / unit > -4, "\(name(look)) \(move.pose) at \(u): \(box.minY)")
            }
        }
    }
}

@Test(arguments: Species.allCases) func movementsStartWhereTheLastOneEnded(_ s: Species) {
    for a in PetPose.allCases { for b in PetPose.allCases {
        let end = Movement(s, a, from: RigPose(), duration: 1).joints(at: 1)
        #expect(Movement(s, b, from: end, duration: 1).joints(at: 0) == end)
        #expect(walk(s, from: end, way: 60, seconds: 1).joints(at: 0) == end, "walk after \(a)")
    } }
}

/// Nothing jumps from one frame to the next, not even where one movement interrupts another.
@Test(arguments: Species.allCases) func movementsAreSmooth(_ s: Species) {
    let dt = 1.0 / 120, rigs = ([Samples.standard(s)] + Samples.kinds(s).map(\.1)).map(\.rig)
    var moves: [Movement] = [], last = RigPose()
    for p in [PetPose.sit, .petted, .lie, .idle, .eat, .sleep, .stretch, .special, .yawn, .lounge, .greet, .sniff, .stalk, .nudge, .weak, .jump] {
        let m = Movement(s, p, from: last, duration: 2)
        moves.append(m); last = m.joints(at: p == .petted ? 0.9 : m.length)
    }
    let first = walk(s, from: last, way: 130, seconds: 2), second = walk(s, from: first.joints(at: 2), phase: first.phase(at: 2), way: 70, seconds: 1.1)
    moves += [first, second, Movement(s, .sit, from: second.joints(at: 1.1), duration: 3)]
    for rig in rigs { for m in moves {
        var before = rig.transforms(m.joints(at: 0))
        for i in 1...Int(m.length / dt) {
            let now = rig.transforms(m.joints(at: Double(i) * dt))
            for id in [PartID.head, .torso, .footNear, .footFar, .armNear, .armFar] {
                let d = hypot(now[id]!.tx - before[id]!.tx, now[id]!.ty - before[id]!.ty)
                if d >= 9 { Issue.record("\(m.pose) \(id) moves \(d) units in one frame at \(Double(i) * dt)") }
            }
            before = now
        }
    } }
}

/// A paw on the ground stays where it is in the world, from the first step after standing to the end, across steps.
@Test(arguments: [Species.cat, .dog]) func pawsDoNotSlide(_ s: Species) {
    let gait = s.rig.gait, speed = s == .cat ? 66.0 : 102, paws: [PartID] = [.armNearPaw, .armFarPaw, .footNear, .footFar]
    for (n, look) in bodies(s).enumerated() { for pace in [1.0, 0.45] {
        let rig = look.rig, seconds = [1.0, 1.7, 2.9, 4][n % 4]
        let way = speed * seconds * pace, one = walk(s, way: way, seconds: seconds, tired: pace < 1, pace: rig.pace)
        let two = walk(s, from: one.joints(at: seconds), phase: one.phase(at: seconds), way: way, seconds: seconds, tired: pace < 1, pace: rig.pace)
        var held: [PartID: Double] = [:], lifted = Set<PartID>(), worst = 0.0
        for (k, m) in [one, two].enumerated() {
            let rate = look.shape == BodyShape() ? 120.0 : 60
            for i in 0...Int(seconds * rate) {
                let t = Double(i) / rate, p = m.joints(at: t), at = (Double(k) + t / seconds) * way, tf = rig.transforms(p)
                for (path, id) in zip(RigPose.paws, paws) {
                    // Drawn upright and on the ground: standing.
                    guard p[keyPath: path].y == 0, p[keyPath: path].rot == 0 else { held[id] = nil; lifted.insert(id); continue }
                    let x = tf[id]!.tx + at
                    worst = max(worst, abs(x - (held[id] ?? x)))
                    held[id] = held[id] ?? x
                }
            }
        }
        #expect(worst < 1, "\(name(look)), \(seconds) s at \(pace): slides \(worst) units")
        #expect(lifted.count == 4)
        #expect(gait.duty >= 0.5)       // two paws are always down
    } }
}

// MARK: Layers

@MainActor private func layer(_ s: Species) -> PetLayer {
    let l = PetLayer(); l.show(Samples.standard(s), unit: 0.75, scale: 1); return l
}

@Test @MainActor func restingPosesStopAndNothingRepeats() {
    for s in Species.allCases {
        let l = layer(s)
        for p in PetPose.allCases {
            l.face(right: true); l.play(PetStep(pose: p, from: .zero, to: .zero, apex: 0, duration: 20, facingRight: true))
            for part in l.root.sublayers?.first?.sublayers ?? [] {
                guard let a = part.animation(forKey: "pose") else { continue }
                #expect(a.repeatCount == 0 && a.repeatDuration == 0)
                if Movement.isRest(p) { #expect(a.duration <= Movement.restMotion) }
            }
        }
    }
}

/// A3: out, change of place and pose while invisible, and in again.
@Test @MainActor func fadingHidesTheChangeOfPlace() throws {
    let l = layer(.cat), s = PetStep(pose: .idle, from: .zero, to: CGPoint(x: 300, y: 80), apex: 0, duration: 0.6, facingRight: false, fades: true)
    l.play(.sit, duration: 5)
    l.face(right: false); l.play(s); l.travel(s, origin: .zero)
    let fade = try #require(l.root.animation(forKey: "fade") as? CAKeyframeAnimation), way = try #require(l.root.animation(forKey: "path") as? CAKeyframeAnimation)
    #expect(fade.duration == 0.6 && way.duration == 0.6)
    let zero = zip((fade.values as! [NSNumber]).map(\.doubleValue), fade.keyTimes!.map(\.doubleValue)).filter { $0.0 == 0 }.map(\.1)
    #expect(zero.first! < 0.5 && zero.last! > 0.5)
    #expect(way.calculationMode == .discrete && way.keyTimes == [0, 0.5, 1])
    #expect(l.root.position == s.to)
    // In place there is no way to go, and the animal does not vanish.
    let stay = PetStep(pose: .lie, from: s.to, to: s.to, apex: 0, duration: 4, facingRight: false, fades: true)
    l.play(stay); l.travel(stay, origin: .zero)
    #expect(l.root.animation(forKey: "fade") == nil && l.root.animation(forKey: "path") == nil)
}

@Test @MainActor func theDeadArePaleAndComeBack() {
    let l = layer(.dog)
    l.play(.dead, duration: 5)
    #expect(l.root.sublayers?.first?.opacity == 0.4)
    l.play(.idle, duration: 5)
    #expect(l.root.sublayers?.first?.opacity == 1)
}

// MARK: The rest

/// Every shape stands as high as the size setting says, whatever its legs, and can be clicked where it is.
@Test(arguments: Species.allCases) func measuresFitTheDrawing(_ s: Species) {
    for look in usual(s) + bodies(s) {
        let rig = look.rig, body = PetShape.body(look)
        let box = outline(rig, rig.parts().filter { !PartID.tails.contains($0.id) }, RigPose())
        let height = Double(PetShape.height(s)), top = Double(box.maxY)
        let isUsual = look.fur == .short || (look.shape == BodyShape() && look.fur == .long)
        #expect(top <= height + (isUsual ? 1 : 4), "\(name(look)): \(top)")
        #expect(look.ears == .floppy || top > height - 5, "\(name(look)): \(top)")
        #expect(PetShape.canvas(look).contains(body))
        #expect(abs(body.maxX - box.maxX) < 12 && abs(body.minX - box.minX) < 14 && abs(body.maxY - box.maxY) < 14, "\(name(look)): \(box) \(body)")
    }
    #expect(Samples.all(s).count >= 5 && Samples.all(s).allSatisfy { $0.species == s } && Samples.standard(s).species == s)
    #expect(Samples.kinds(s).map(\.0) == BodyKind.all(s) && Samples.kinds(s).allSatisfy { $0.1.kind == $0.0 })
}

/// While eating, the nose is over the bowl, which stands 40 points (at 72 points of height) from the feet.
@Test(arguments: Species.allCases) func theMuzzleReachesTheBowl(_ s: Species) {
    let away = 40 * PetShape.height(s) / 72
    for look in [Samples.standard(s)] + bodies(s) {
        var bare = look; bare.fur = .short       // the face, not the ruff
        let rig = look.rig, head = bare.rig.parts().first { $0.id == .head }!
        for pose in [PetPose.eat, .drink] {
            let box = Shape.moved(head.path, rig.transforms(s.rig.pose(pose, at: 0.5))[.head]!).boundingBoxOfPath
            #expect(box.maxX > away - 9 && box.maxX < away + 14, "\(name(look)): \(box) \(away)")
            #expect(box.minY > (look.shape == BodyShape() ? 2 : -1) && box.minY < 16, "\(name(look)): \(box)")
        }
    }
}

@Test func bowlsAndIconAreDrawn() throws {
    for t in Treat.allCases {
        let b = try #require(Prop.bowl(t, unit: 0.5, scale: 2))
        #expect(b.size.width == 20 && b.size.height == 12 && ink(b.image).count > 300)
    }
    for px in [16, 128] {
        let icon = try #require(AppIcon.image(pixels: px)), i = ink(icon)
        #expect(icon.width == px && !i.touchesEdge && i.count > px * px / 2)
    }
}

/// Trying colors in the editor must not make a walking animal slide on stiff legs.
@Test(arguments: Species.allCases) @MainActor func aNewLookKeepsMoving(_ s: Species) {
    let l = layer(s)
    func moving() -> Int { l.root.sublayers!.flatMap { $0.sublayers ?? [] }.filter { $0.animation(forKey: "pose") != nil }.count }
    l.play(PetStep(pose: .walk, from: .zero, to: CGPoint(x: 100, y: 0), apex: s == .rabbit ? 14 : 0,
                   duration: s == .rabbit ? 0.5 : 1.6, facingRight: true))
    let before = moving()
    var look = Samples.standard(s); look.colors[.back] = PetColor(0x336699)
    l.show(look, unit: 0.75, scale: 1)
    #expect(before > 0 && moving() == before)
}
