import AppKit
import ImageIO
import PetArt
import PetCore
import UniformTypeIdentifiers

/// Moving pictures: the app's own movements, frame by frame.
extension Showcase {
    /// Steps along the ground, written down as they happen.
    private struct Way {
        var steps: [PetStep] = [], at: CGPoint
        init(_ x: CGFloat, _ y: CGFloat) { at = CGPoint(x: x, y: y) }
        mutating func go(_ pose: PetPose, _ x: CGFloat, _ y: CGFloat? = nil, apex: CGFloat = 0, for duration: Double) {
            let to = CGPoint(x: x, y: y ?? at.y)
            steps.append(PetStep(pose: pose, from: at, to: to, apex: apex, duration: duration, facingRight: true)); at = to
        }
        mutating func stay(_ pose: PetPose, _ duration: Double) { go(pose, at.x, for: duration) }
        mutating func hop(to x: CGFloat, length: CGFloat = 58) {
            let n = max(1, Int(((x - at.x) / length).rounded())), d = (x - at.x) / CGFloat(n)
            for _ in 0..<n { go(.jump, at.x + d, apex: 17, for: 0.5) }
        }
        mutating func walk(to x: CGFloat, speed: Double = 115) { go(.walk, x, for: Double(x - at.x) / speed) }
    }

    /// Pepa hops over the Dock and a sleeping dog, a cat follows, the dog notices nothing. Ends as it began.
    static func film(dark: Bool, to path: String) -> Bool {
        let size = CGSize(width: 900, height: 210), scale: CGFloat = 1.6, seconds = 12.4, rate = 18.0
        guard let set = Picture(size.width, size.height, scale: scale, dark: dark) else { return false }
        // Flat colors: a GIF has 256 of them, and the animals need most.
        set.c.setFillColor(set.color(0xCFE8F3, 0x20234A)); set.c.fill(CGRect(origin: .zero, size: size))
        let hill = CGMutablePath(); hill.move(to: .zero)
        for i in 0...90 { let x = CGFloat(i) / 90; hill.addLine(to: CGPoint(x: x * size.width, y: 74 + 20 * sin(x * 7 + 0.4))) }
        hill.addLine(to: CGPoint(x: size.width, y: 0)); hill.closeSubpath()
        set.fill(hill, set.color(0xA5D3AE, 0x2C305E))
        let low = CGMutablePath(); low.move(to: .zero)
        for i in 0...90 { let x = CGFloat(i) / 90; low.addLine(to: CGPoint(x: x * size.width, y: 38 + 12 * sin(x * 9 + 3))) }
        low.addLine(to: CGPoint(x: size.width, y: 0)); low.closeSubpath()
        set.fill(low, set.color(0x83BF92, 0x1D2045))
        let dock = dock(set, middle: 400, tiles: 6, tile: 46, bottom: 6), top = dock.maxY, floor: CGFloat = 5
        guard let stage = set.c.makeImage() else { return false }

        var rabbit = Way(-60, floor)
        rabbit.hop(to: dock.minX - 40)
        rabbit.stay(.idle, 0.5)
        rabbit.go(.jump, dock.minX + 34, top, apex: 26, for: 0.75)
        rabbit.hop(to: dock.midX + 30)
        rabbit.stay(.sit, 1.6)
        rabbit.go(.special, dock.midX + 66, apex: 34, for: 0.8)
        rabbit.stay(.idle, 0.4)
        rabbit.hop(to: dock.maxX - 26)
        rabbit.go(.jump, 818, floor, apex: 34, for: 1)            // right over the dog
        rabbit.hop(to: size.width + 70)
        var cat = Way(-190, floor)
        cat.stay(.idle, 1.2)
        cat.walk(to: dock.minX - 52)
        cat.go(.jump, dock.minX + 44, top, apex: 24, for: 0.8)
        cat.walk(to: dock.minX + 96)
        cat.stay(.sit, 2.2)
        cat.walk(to: dock.maxX - 30)
        cat.go(.jump, 822, floor, apex: 34, for: 1)
        cat.walk(to: size.width + 80, speed: 130)
        let tabby = kind(.catUsual), dog = kind(.dogLarge)
        let cast = [(look: tabby, height: 74.0, film: PetFilm(tabby, height: 74, steps: cat.steps)), (look: pepa, height: 78.0, film: PetFilm(pepa, height: 78, steps: rabbit.steps))]
        let nap = PetFilm(dog, height: 104, steps: (0..<7).map { _ in PetStep(pose: .sleep, from: CGPoint(x: 706, y: floor), to: CGPoint(x: 706, y: floor), apex: 0, duration: seconds / 6, facingRight: true) })

        let frames = Int(seconds * rate)
        guard cast.allSatisfy({ $0.film.length < seconds }) else { fputs("The film is too short: \(cast.map(\.film.length))\n", stderr); return false }
        guard let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.gif.identifier as CFString, frames, nil) else { return false }
        CGImageDestinationSetProperties(out, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for i in 0..<frames {
            guard let p = Picture(size.width, size.height, scale: scale, dark: dark) else { return false }
            p.c.draw(stage, in: CGRect(origin: .zero, size: size))
            // Begins in the middle, so that the first picture, which stands for the film where nothing may move, shows everybody.
            let t = (Double(i) / rate + 5.9).truncatingRemainder(dividingBy: seconds)
            func play(_ look: PetAppearance, _ height: Double, _ film: PetFilm, _ t: Double) {
                let high = Int(PetShape.canvas(look).height * height / PetShape.height(look.species) * scale)
                if let f = film.frame(at: t, pixelHeight: high) { p.pet(look, f.image, at: f.feet, height: height, right: f.facingRight, shadow: false) }
            }
            play(dog, 104, nap, 2.07 + Double(i) / rate)        // after it has fallen asleep
            for a in cast { play(a.look, a.height, a.film, t) }
            guard let image = p.c.makeImage() else { return false }
            CGImageDestinationAddImage(out, image, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFUnclampedDelayTime: 1 / rate, kCGImagePropertyGIFDelayTime: 1 / rate]] as CFDictionary)
        }
        return CGImageDestinationFinalize(out)
    }

}

/// Pieces for the website, twice as large as they are shown there; `web.json` says where the feet are.
extension Showcase {
    private struct Cast: Encodable { let width, height, feetX, feetY, unit, stride: Double }

    static func web(_ folder: String) -> Bool {
        let high = 260
        var ok = true
        func save(_ name: String, _ p: Picture?) { ok = p?.c.makeImage().map { ImageFile.writePNG($0, to: "\(folder)/web-\(name).png") } == true && ok }
        func strip(_ name: String, _ frames: [CGImage?]) {
            let f = frames.compactMap { $0 }
            guard let first = f.first, f.count == frames.count, let p = Picture(CGFloat(first.width * f.count), CGFloat(first.height), scale: 1, dark: false) else { ok = false; return }
            for (i, image) in f.enumerated() { p.c.draw(image, in: CGRect(x: i * first.width, y: 0, width: first.width, height: first.height)) }
            save(name, p)
        }
        // Animals that walk about: a walk of two strides (rabbits hop everywhere), a jump, and one picture of every other pose.
        var facts: [String: Cast] = [:]
        for (name, look) in [("pepa", pepa), ("cat", kind(.catUsual)), ("dog", kind(.dogMedium)), ("husky", kind(.dogSpitz))] {
            if look.species != .rabbit { strip("\(name)-walk", (0..<24).map { PetFilm.walk(look, strides: Double($0) / 12, pixelHeight: high) }) }
            strip("\(name)-jump", (0..<16).map { PetRenderer.image(look, pose: .jump, at: Double($0) / 15, pixelHeight: high) })
            strip("\(name)-rest", [.idle, .sit, .lie, .sleep, .petted].map { PetRenderer.image(look, pose: $0, at: $0 == .petted ? 0.5 : 0, pixelHeight: high) })
            let box = PetShape.canvas(look), k = Double(high) / box.height
            facts[name] = Cast(width: Double(Int(box.width * k)), height: Double(high), feetX: -box.minX * k, feetY: -box.minY * k, unit: k, stride: PetFilm.stride(look) * k)
        }
        let json = JSONEncoder(); json.outputFormatting = [.prettyPrinted, .sortedKeys]
        ok = (try? json.encode(facts).write(to: URL(fileURLWithPath: "\(folder)/web.json"))) != nil && ok

        for (j, row) in gallery.enumerated() { for (i, cell) in row.cells.enumerated() {
            let p = Picture(250, 158, scale: 2, dark: false)
            if let p { portrait(p, cell, at: CGPoint(x: 125, y: 12)) }
            save("kind-\(j + 1)-\(i + 1)", p)
        } }
        for b in Build.allCases {
            var look = kind(.catUsual); look.build = b
            let p = Picture(250, 158, scale: 2, dark: false)
            p?.pet(look, at: CGPoint(x: 131, y: 12), height: 112)
            save("build-\(b.rawValue)", p)
        }
        // What you can do with it.
        let size = (w: CGFloat(340), h: CGFloat(200)), foot = CGPoint(x: 166, y: 14)
        let scenes: [(String, (Picture) -> Void)] = [
            ("petted", { $0.pet(Samples.standard(.dog), .petted, 0.5, at: foot, height: 148) }),
            ("held", { $0.pet(pepa, .held, at: CGPoint(x: foot.x + 6, y: 40), height: 148, shadow: false) }),
            ("meal", { meal($0, at: CGPoint(x: foot.x - 24, y: foot.y)) }),
            ("called", { $0.pet(kind(.dogSpitz), PetFilm.walk(kind(.dogSpitz), strides: 0.32, pixelHeight: Int(PetShape.canvas(kind(.dogSpitz)).height * 148 / PetShape.height(.dog) * 2)), at: foot, height: 148) }),
        ]
        for t in together { let p = Picture(size.w, size.h, scale: 2, dark: false); if let p { t.draw(p, foot) }; save("do-\(t.name)", p) }
        for (name, draw) in scenes { let p = Picture(size.w, size.h, scale: 2, dark: false); if let p { draw(p) }; save("do-\(name)", p) }
        return ok
    }
}
