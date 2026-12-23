import AppKit
import PetArt
import PetCore

/// The bottom of an imaginary desktop.
extension Showcase {
    static func hero(dark: Bool) -> CGImage? {
        let w: CGFloat = 1400, h: CGFloat = 640
        guard let p = Picture(w, h, dark: dark) else { return nil }
        p.c.addPath(Picture.rounded(CGRect(x: 0, y: 0, width: w, height: h), 28)); p.c.clip()
        wallpaper(p)
        window(p, CGRect(x: 812, y: 322, width: 470, height: 262))

        let dock = dock(p, middle: w / 2, tiles: 7, tile: 76)
        p.pet(kind(.dogLarge), .idle, at: CGPoint(x: 190, y: 8), height: 196)
        p.pet(pepa, .sit, at: CGPoint(x: dock.minX + 118, y: dock.maxY), height: 168)
        p.tag("Pepa", at: CGPoint(x: dock.minX + 126, y: dock.maxY + 152))
        p.pet(kind(.catShortLegged), .sleep, at: CGPoint(x: dock.midX + 12, y: dock.maxY), height: 124)
        p.pet(kind(.catUsual), .petted, 0.5, at: CGPoint(x: dock.maxX - 100, y: dock.maxY), height: 142, right: false)
        p.pet(Samples.dutch, .jump, 0.5, at: CGPoint(x: w - 292, y: 66), height: 124, right: false, shadow: false)
        p.glow(CGPoint(x: w - 290, y: 9), 58, 7, Picture.color(0x000000, dark ? 0.34 : 0.2))
        p.pet(kind(.dogSpitz), .sit, at: CGPoint(x: w - 112, y: 8), height: 158, right: false)
        return p.c.makeImage()
    }

    /// Rolling hills in the morning or at night.
    static func wallpaper(_ p: Picture) {
        let w = p.size.width, h = p.size.height, all = CGPath(rect: CGRect(x: 0, y: 0, width: w, height: h), transform: nil)
        p.gradient(all, p.dark ? [0x131A3A, 0x2B2C5E, 0x5B4478].map { Picture.color($0) } : [0x86C3F0, 0xCBE5F3, 0xFFE6C9].map { Picture.color($0) }, to: h * 0.3)
        let sun = CGPoint(x: w * 0.33, y: h * 0.7)
        p.glow(sun, h * 0.62, h * 0.62, p.dark ? Picture.color(0xB9A6E8, 0.42) : Picture.color(0xFFF4DC, 0.9))
        p.fill(CGPath(ellipseIn: CGRect(x: sun.x - h * 0.05, y: sun.y - h * 0.05, width: h * 0.1, height: h * 0.1), transform: nil), p.dark ? Picture.color(0xF3EEFF) : Picture.color(0xFFFBEB))
        if p.dark {     // stars, always the same
            var seed: UInt64 = 42
            func next() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(seed >> 33 % 10000) / 10000 }
            for _ in 0..<70 {
                let r = 0.5 + next() * 1.0
                p.fill(CGPath(ellipseIn: CGRect(x: next() * w, y: h * (0.52 + next() * 0.48), width: r * 2, height: r * 2), transform: nil), Picture.color(0xFFFFFF, 0.25 + 0.5 * next()))
            }
        }
        // Far to near: where the crest runs, how high its waves are, its colors by day and by night.
        let hills: [(y: CGFloat, wave: CGFloat, length: CGFloat, shift: CGFloat, light: (UInt32, UInt32), dark: (UInt32, UInt32))] = [
            (0.50, 0.050, 0.90, 0.10, (0xA9D3CC, 0x8FC3B4), (0x3F3A6C, 0x34315F)),
            (0.39, 0.060, 0.70, 0.55, (0x8CC79F, 0x6FB489), (0x2F2F5A, 0x26284F)),
            (0.27, 0.050, 0.82, 0.95, (0x74B97F, 0x57A06C), (0x232648, 0x1B1F3E)),
            (0.14, 0.035, 0.60, 0.30, (0x5CA66B, 0x418C5A), (0x1A1D3A, 0x12152C)),
        ]
        for hill in hills {
            let path = CGMutablePath()
            path.move(to: .zero)
            for i in 0...80 {
                let x = CGFloat(i) / 80, a = (x / hill.length + hill.shift) * 2 * .pi
                path.addLine(to: CGPoint(x: x * w, y: h * (hill.y + hill.wave * (sin(a) + 0.35 * sin(a * 2.3 + 1)))))
            }
            path.addLine(to: CGPoint(x: w, y: 0)); path.closeSubpath()
            let c = p.dark ? hill.dark : hill.light
            p.gradient(path, [Picture.color(c.0), Picture.color(c.1)], from: h * (hill.y + hill.wave), to: max(0, h * (hill.y - 0.25)))
        }
    }

    /// A pane of glass with plain tiles. Returns it; animals stand on its upper edge.
    @discardableResult
    static func dock(_ p: Picture, middle: CGFloat, tiles: Int, tile: CGFloat = 80, bottom: CGFloat = 12) -> CGRect {
        let gap = tile * 0.16, pad = tile * 0.17
        let r = CGRect(x: middle - (CGFloat(tiles) * (tile + gap) - gap) / 2 - pad, y: bottom, width: CGFloat(tiles) * (tile + gap) - gap + pad * 2, height: tile + pad * 2)
        let glass = Picture.rounded(r, tile * 0.36)
        // The shadow of the glass, not under it.
        p.c.saveGState()
        p.c.addRect(CGRect(origin: .zero, size: p.size)); p.c.addPath(glass); p.c.clip(using: .evenOdd)
        p.fill(glass, Picture.color(0x000000), shadow: (-4, 16, p.dark ? 0.5 : 0.24))
        p.c.restoreGState()
        p.gradient(glass, p.dark ? [Picture.color(0xFFFFFF, 0.2), Picture.color(0xFFFFFF, 0.1)] : [Picture.color(0xFFFFFF, 0.62), Picture.color(0xFFFFFF, 0.42)])
        p.c.addPath(Picture.rounded(r.insetBy(dx: 0.75, dy: 0.75), tile * 0.355)); p.c.setStrokeColor(Picture.color(0xFFFFFF, p.dark ? 0.28 : 0.8)); p.c.setLineWidth(1.5); p.c.strokePath()
        let colors: [(UInt32, UInt32)] = [(0xFFD27A, 0xF59A4B), (0x8FD3F4, 0x4A9FE0), (0xB6E3A1, 0x5DB36F), (0xF7A9B0, 0xE46A7C), (0xC9B6F2, 0x8D74D8), (0xF4F4F6, 0xCFD3DB), (0x9BE0D6, 0x3FAFA6), (0xFFC6A3, 0xEE8256)]
        for i in 0..<tiles {
            let t = CGRect(x: r.minX + pad + CGFloat(i) * (tile + gap), y: r.minY + pad, width: tile, height: tile), path = Picture.rounded(t, tile * 0.26), c = colors[i % colors.count]
            p.fill(path, Picture.color(c.1), shadow: (-2, 5, 0.22))
            p.gradient(path, [Picture.color(c.0), Picture.color(c.1)])
            p.c.addPath(Picture.rounded(t.insetBy(dx: 0.6, dy: 0.6), tile * 0.255)); p.c.setStrokeColor(Picture.color(0xFFFFFF, 0.4)); p.c.setLineWidth(1.2); p.c.strokePath()
            sign(p, i % 7, in: t)
            if p.dark { p.fill(path, Picture.color(0x0A0C20, 0.2)) }
        }
        return r
    }

    /// Simple shapes instead of anybody's icons.
    private static func sign(_ p: Picture, _ i: Int, in t: CGRect) {
        let k = t.width / 80, white = Picture.color(i == 5 ? 0x9AA2B1 : 0xFFFFFF, 0.92)
        func at(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: t.midX + x * k, y: t.midY + y * k, width: w * k, height: h * k) }
        func bar(_ r: CGRect) { p.fill(Picture.rounded(r, 40), white) }
        switch i {
        case 0: p.fill(CGPath(ellipseIn: at(-17, -17, 34, 34), transform: nil), white)
        case 1: for (j, w) in [36.0, 36, 22].enumerated() { bar(at(-18, 9 - CGFloat(j) * 13, w, 7)) }
        case 2: for x in [-18.0, 3] { for y in [-18.0, 3] { p.fill(Picture.rounded(at(x, y, 15, 15), 4.5 * k), white) } }
        case 3: for (j, h) in [16.0, 32, 24].enumerated() { bar(at(-17 + CGFloat(j) * 13, -16, 8, h)) }
        case 4:
            p.c.addPath(CGPath(ellipseIn: at(-15, -15, 30, 30), transform: nil)); p.c.setStrokeColor(white); p.c.setLineWidth(8 * k); p.c.strokePath()
        case 5: p.fill(Picture.rounded(at(-18, -13, 36, 26), 7 * k), white)
        default:
            let tri = CGMutablePath(); tri.move(to: at(-10, 16, 0, 0).origin); tri.addLine(to: at(18, 0, 0, 0).origin); tri.addLine(to: at(-10, -16, 0, 0).origin); tri.closeSubpath()
            p.c.addPath(tri); p.c.setFillColor(white); p.c.setStrokeColor(white); p.c.setLineWidth(6 * k); p.c.setLineJoin(.round); p.c.drawPath(using: .fillStroke)
        }
    }

    /// An empty window; the animals live behind such windows.
    private static func window(_ p: Picture, _ r: CGRect) {
        let path = Picture.rounded(r, 22)
        p.fill(path, p.color(0xFFFFFF, 0x24252E, 0.94), shadow: (-14, 40, p.dark ? 0.55 : 0.24))
        p.c.addPath(path); p.c.setStrokeColor(p.color(0xFFFFFF, 0xFFFFFF, p.dark ? 0.14 : 0.9)); p.c.setLineWidth(1); p.c.strokePath()
        for i in 0..<3 { p.fill(CGPath(ellipseIn: CGRect(x: r.minX + 20 + CGFloat(i) * 20, y: r.maxY - 32, width: 12, height: 12), transform: nil), p.color(0xC9CDD4, 0x55576A)) }
        let line = p.color(0x1E2A3A, 0xFFFFFF, 0.09), left = r.minX + 24, right = r.minX + 158, top = r.maxY - 70
        for i in 0..<4 {
            p.fill(Picture.rounded(CGRect(x: left, y: top - CGFloat(i) * 40, width: [92, 70, 84, 58][i], height: 13), 7), line)
            p.fill(Picture.rounded(CGRect(x: right, y: top - CGFloat(i) * 40, width: [190, 276, 244, 132][i], height: 13), 7), line)
        }
        p.fill(CGPath(rect: CGRect(x: r.minX + 134, y: r.minY, width: 1, height: r.height), transform: nil), line)
    }
}
