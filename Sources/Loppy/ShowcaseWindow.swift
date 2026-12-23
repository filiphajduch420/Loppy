import AppKit
import ImageIO

/// Puts a picture made with `--ui` into a window: `Loppy --frame menu.png --to out.png [--title Settings] [--crop 60]`.
/// `--crop` takes away rows of pixels at the top (the tab bar, which AppKit does not draw into pictures completely).
extension Showcase {
    static func frame(_ path: String, to out: String, title: String?, crop: Int, dark: Bool) -> Never {
        let url = URL(fileURLWithPath: path)
        guard url.isFileURL, let source = CGImageSourceCreateWithURL(url as CFURL, nil), let whole = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let content = whole.cropping(to: CGRect(x: 0, y: crop, width: whole.width, height: whole.height - crop)) else { exit(1) }
        let bar: CGFloat = title == nil ? 0 : 38, margin: CGFloat = 34, w = CGFloat(content.width) / 2, h = CGFloat(content.height) / 2 + bar
        guard let p = Picture(w + margin * 2, h + margin * 2, scale: 2, dark: dark) else { exit(1) }
        let r = CGRect(x: margin, y: margin + 6, width: w, height: h), shape = Picture.rounded(r, title == nil ? 14 : 20)
        // The color of the content's own upper corner goes on into the title bar.
        p.fill(shape, p.color(0xFFFFFF, 0x1E1E1E), shadow: (-8, 22, dark ? 0.6 : 0.26))
        p.c.saveGState()
        p.c.addPath(shape); p.c.clip()
        p.c.draw(content, in: CGRect(x: r.minX, y: r.minY, width: w, height: h - bar))
        if let title {
            for (i, c) in [UInt32(0xFF5F57), 0xFEBC2E, 0x28C840].enumerated() {
                p.fill(CGPath(ellipseIn: CGRect(x: r.minX + 16 + CGFloat(i) * 20, y: r.maxY - 25, width: 12, height: 12), transform: nil), Picture.color(c))
            }
            p.text(title, at: CGPoint(x: r.midX, y: r.maxY - 24), size: 13, weight: .semibold, color: p.color(0x1D1D1F, 0xF5F5F7))
        }
        p.c.restoreGState()
        p.c.addPath(shape); p.c.setStrokeColor(p.color(0x000000, 0xFFFFFF, dark ? 0.18 : 0.12)); p.c.setLineWidth(0.5); p.c.strokePath()
        exit(p.c.makeImage().map { ImageFile.writePNG($0, to: out) } == true ? 0 : 1)
    }
}
