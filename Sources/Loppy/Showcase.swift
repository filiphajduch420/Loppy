import AppKit
import PetArt
import PetCore

/// The pictures of the README and the website: `Loppy --showcase <folder> [--only hero]`. Everything is drawn here by the app's own
/// renderer, nothing is recorded from a screen. `scripts/showcase.sh` makes them all.
@MainActor
enum Showcase {
    /// GitHub shows the pictures about 850 points wide; `--scale 2` makes larger ones.
    static var scale: CGFloat = 1.3

    static func run(_ folder: String, only: String?) -> Never {
        DebugMemoryGuard.start()
        func wanted(_ name: String) -> Bool { only.map { name.hasPrefix($0) } ?? true }
        var ok = true
        func save(_ name: String, _ image: () -> CGImage?) {
            guard wanted(name) else { return }
            ok = image().map { ImageFile.writePNG($0, to: "\(folder)/\(name).png") } == true && ok
        }
        for dark in [false, true] {
            let end = dark ? "dark" : "light"
            save("hero-\(end)") { hero(dark: dark) }
            save("animals-\(end)") { animals(dark: dark) }
            save("poses-\(end)") { poses(dark: dark) }
            save("builds-\(end)") { builds(dark: dark) }
            save("play-\(end)") { play(dark: dark) }
            if wanted("walk-\(end)") { ok = film(dark: dark, to: "\(folder)/walk-\(end).gif") && ok }
        }
        save("icon") { AppIcon.image(pixels: 512) }
        if only == "web" { ok = web(folder) && ok }
        exit(ok ? 0 : 1)
    }

    // MARK: The cast

    /// The lop-eared rabbit of the icon.
    static let pepa = Samples.coat(.rabbit, back: 0xCFCDCE, belly: 0xFFF6E8, face: 0x99867C, muzzle: 0xE6DCD3, ears: 0x7A675E, paws: 0x8E7B71,
                                   tail: 0xE6E4E5, eyes: 0x8A4F2A, nose: 0xE98B8F, earStyle: .floppy)
    static func kind(_ k: BodyKind) -> PetAppearance { Samples.kinds(k.rawValue.hasPrefix("dog") ? .dog : .cat).first { $0.0 == k }!.1 }
    static let tuxedo = Samples.coat(.cat, back: 0x26242B, inner: 0x7A565A, eyes: 0xC7C443, nose: 0xE79A98, pattern: .bicolor, second: 0xFBFAF8)
    static let sheepdog = Samples.coat(.dog, back: 0x2C2A30, inner: 0x8A6468, nose: 0x1C181B, pattern: .bicolor, second: 0xFBFAF8, earStyle: .floppy, fur: .long)
}

/// A canvas in points with the origin at the bottom left.
@MainActor
struct Picture {
    let c: CGContext, size: CGSize, scale: CGFloat, dark: Bool

    init?(_ w: CGFloat, _ h: CGFloat, scale: CGFloat = Showcase.scale, dark: Bool) {
        guard let c = CGContext(data: nil, width: Int(w * scale), height: Int(h * scale), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.scaleBy(x: scale, y: scale); c.interpolationQuality = .high
        self.c = c; size = CGSize(width: w, height: h); self.scale = scale; self.dark = dark
    }

    static func color(_ hex: UInt32, _ alpha: Double = 1) -> CGColor {
        CGColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: alpha)
    }
    func color(_ light: UInt32, _ dark: UInt32, _ alpha: Double = 1) -> CGColor { Self.color(self.dark ? dark : light, alpha) }

    static func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath {
        CGPath(roundedRect: r, cornerWidth: min(radius, r.width / 2, r.height / 2), cornerHeight: min(radius, r.width / 2, r.height / 2), transform: nil)
    }

    func fill(_ p: CGPath, _ color: CGColor, shadow: (y: CGFloat, blur: CGFloat, alpha: Double)? = nil) {
        c.saveGState()
        if let s = shadow { c.setShadow(offset: CGSize(width: 0, height: s.y * scale), blur: s.blur * scale, color: Self.color(0x000000, s.alpha)) }
        c.addPath(p); c.setFillColor(color); c.fillPath()
        c.restoreGState()
    }

    /// From top to bottom.
    func gradient(_ p: CGPath, _ colors: [CGColor], from: CGFloat? = nil, to: CGFloat? = nil) {
        guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil) else { return }
        let b = p.boundingBoxOfPath
        c.saveGState(); c.addPath(p); c.clip()
        c.drawLinearGradient(g, start: CGPoint(x: 0, y: from ?? b.maxY), end: CGPoint(x: 0, y: to ?? b.minY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }

    func glow(_ at: CGPoint, _ rx: CGFloat, _ ry: CGFloat, _ color: CGColor) {
        guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color, color.copy(alpha: 0)!] as CFArray, locations: nil) else { return }
        c.saveGState(); c.translateBy(x: at.x, y: at.y); c.scaleBy(x: rx, y: ry)
        c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
        c.restoreGState()
    }

    // MARK: Animals

    /// A pose with the feet at `at`; `height` is the size setting in points.
    func pet(_ look: PetAppearance, _ pose: PetPose = .idle, _ u: Double = 0, at: CGPoint, height: CGFloat, right: Bool = true, shadow: Bool = true) {
        let box = PetShape.canvas(look), unit = height / PetShape.height(look.species)
        pet(look, PetRenderer.image(look, pose: pose, at: u, pixelHeight: Int(box.height * unit * scale)), at: at, height: height, right: right, shadow: shadow)
    }

    func pet(_ look: PetAppearance, _ image: CGImage?, at: CGPoint, height: CGFloat, right: Bool = true, shadow: Bool = true) {
        guard let image else { return }
        let box = PetShape.canvas(look), unit = height / PetShape.height(look.species), b = PetShape.body(look)
        if shadow { glow(CGPoint(x: at.x + (right ? 1 : -1) * (b.midX - b.width * 0.1) * unit, y: at.y + 1), b.width * unit * 0.56, 7, Self.color(0x000000, dark ? 0.42 : 0.26)) }
        c.saveGState()
        c.translateBy(x: at.x, y: at.y); c.scaleBy(x: right ? 1 : -1, y: 1)
        c.draw(image, in: CGRect(x: box.minX * unit, y: box.minY * unit, width: box.width * unit, height: box.height * unit))
        c.restoreGState()
    }

    // MARK: Text

    enum Side { case left, center, right }
    @discardableResult
    func text(_ s: String, at p: CGPoint, size: CGFloat, weight: NSFont.Weight = .regular, color: CGColor, side: Side = .center, rounded: Bool = false) -> CGFloat {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        let font = rounded ? base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base : base
        let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor(cgColor: color) ?? .black])
        let w = a.size().width, line = CTLineCreateWithAttributedString(a)
        c.textPosition = CGPoint(x: p.x - (side == .center ? w / 2 : side == .right ? w : 0), y: p.y)
        CTLineDraw(line, c)
        return w
    }

    /// Like the name above an animal on the desktop.
    func tag(_ s: String, at p: CGPoint) {
        let size: CGFloat = 17, w = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold)]).size().width + 22
        fill(Self.rounded(CGRect(x: p.x - w / 2, y: p.y, width: w, height: 28), 14), Self.color(0x141414, 0.58))
        text(s, at: CGPoint(x: p.x, y: p.y + 8), size: size, weight: .semibold, color: Self.color(0xFFFFFF), rounded: true)
    }
}
