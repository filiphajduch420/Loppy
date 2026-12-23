import AppKit

/// The little label with the animal's name, readable on any wallpaper.
@MainActor
enum NameTag {
    static let maxLength = 24

    static func make(_ name: String) -> (image: CGImage, size: CGSize)? {
        var text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.count > maxLength { text = text.prefix(maxLength - 1) + "…" }
        let base = NSFont.systemFont(ofSize: 11, weight: .semibold)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 11) } ?? base
        let s = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white])
        let t = s.size(), size = CGSize(width: ceil(t.width) + 14, height: ceil(t.height) + 4)
        guard let c = CGContext(data: nil, width: Int(size.width * 2), height: Int(size.height * 2), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.scaleBy(x: 2, y: 2)
        let r = CGRect(origin: .zero, size: size)
        c.addPath(CGPath(roundedRect: r, cornerWidth: size.height / 2, cornerHeight: size.height / 2, transform: nil))
        c.setFillColor(CGColor(gray: 0.08, alpha: 0.58)); c.fillPath()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        s.draw(at: CGPoint(x: 7, y: 2))
        NSGraphicsContext.restoreGraphicsState()
        return c.makeImage().map { ($0, size) }
    }
}
