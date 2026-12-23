import CoreGraphics
import CoreVideo
import Foundation
import PetCore

/// A photo as small sRGB bytes. 640 pixels are plenty for colors and also average out single hairs and sensor noise.
struct Pixels: Sendable {
    let w: Int, h: Int
    let rgba: [UInt8]

    init?(_ image: CGImage, maxWidth: Int = 640, maxHeight: Int = 1024) {
        guard image.width > 0, image.height > 0 else { return nil }
        let k = min(1, Double(maxWidth) / Double(image.width), Double(maxHeight) / Double(image.height))
        let cw = max(1, Int((Double(image.width) * k).rounded())), ch = max(1, Int((Double(image.height) * k).rounded()))
        var buf = [UInt8](repeating: 0, count: cw * ch * 4)
        let ok = buf.withUnsafeMutableBytes { p -> Bool in
            guard let c = CGContext(data: p.baseAddress, width: cw, height: ch, bitsPerComponent: 8, bytesPerRow: cw * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.interpolationQuality = .high
            c.draw(image, in: CGRect(x: 0, y: 0, width: cw, height: ch))
            return true
        }
        guard ok else { return nil }
        w = cw; h = ch; rgba = buf
    }

    /// sRGB bytes to linear light, looked up: a photo has hundreds of thousands of pixels.
    private static let linear: [Double] = (0..<256).map {
        let v = Double($0) / 255
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }

    func lab(_ i: Int) -> OKLab {
        OKLab(linearR: Self.linear[Int(rgba[i * 4])], g: Self.linear[Int(rgba[i * 4 + 1])], b: Self.linear[Int(rgba[i * 4 + 2])])
    }
}

/// A cut-out picture (PNG with transparency) laid on a plain color, and which of its pixels are the subject.
struct CutOut {
    let image: CGImage
    let alpha: Pixels

    /// nil for ordinary photos, also for those that merely have an alpha channel without using it.
    init?(_ source: CGImage) {
        switch source.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return nil
        default: break
        }
        guard let px = Pixels(source) else { return nil }
        let clear = (0..<px.w * px.h).reduce(0) { $0 + (px.rgba[$1 * 4 + 3] < 128 ? 1 : 0) }
        guard clear * 50 > px.w * px.h,
              let c = CGContext(data: nil, width: source.width, height: source.height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        // A muted green: no fur has this color, so the subject stands out whatever its coat.
        c.setFillColor(CGColor(srgbRed: 0.42, green: 0.6, blue: 0.48, alpha: 1))
        let all = CGRect(x: 0, y: 0, width: source.width, height: source.height)
        c.fill(all); c.draw(source, in: all)
        guard let flat = c.makeImage() else { return nil }
        image = flat; alpha = px
    }

    func isSubject(_ i: Int) -> Bool { alpha.rgba[i * 4 + 3] > 240 }
}

enum Mask {
    /// A mask from Vision in the size of the small picture; only pixels that surely belong to the object.
    static func resample(_ b: CVPixelBuffer, w: Int, h: Int) -> [Bool] {
        CVPixelBufferLockBaseAddress(b, .readOnly); defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        let bw = CVPixelBufferGetWidth(b), bh = CVPixelBufferGetHeight(b), row = CVPixelBufferGetBytesPerRow(b)
        guard let base = CVPixelBufferGetBaseAddress(b), CVPixelBufferGetPixelFormatType(b) == kCVPixelFormatType_OneComponent32Float
        else { return [Bool](repeating: false, count: w * h) }
        var out = [Bool](repeating: false, count: w * h)
        for y in 0..<h {
            let line = base.advanced(by: (y * bh / h) * row).assumingMemoryBound(to: Float.self)
            for x in 0..<w { out[y * w + x] = line[x * bw / w] > 0.9 }
        }
        return out
    }

    /// Without its rim, where the background shines through the hairs.
    static func eroded(_ m: [Bool], w: Int, h: Int, by n: Int) -> [Bool] {
        var out = m
        guard w > 0, h > 0 else { return out }
        m.withUnsafeBufferPointer { m in out.withUnsafeMutableBufferPointer { out in
            for y in 0..<h {
                var i = y * w
                let edge = y < n || y >= h - n
                for x in 0..<w {
                    if m[i], edge || x < n || x >= w - n || !m[i - n] || !m[i + n] || !m[i - n * w] || !m[i + n * w] { out[i] = false }
                    i += 1
                }
            }
        } }
        return out
    }

    static func count(_ m: [Bool]) -> Int {
        m.withUnsafeBufferPointer { m in
            var n = 0, i = 0
            while i < m.count { if m[i] { n += 1 }; i += 1 }
            return n
        }
    }

    /// Bounding box in pixels, nil when empty.
    static func box(_ m: [Bool], w: Int, h: Int) -> (x0: Int, y0: Int, x1: Int, y1: Int)? {
        var x0 = w, y0 = h, x1 = -1, y1 = -1
        m.withUnsafeBytes { m in
            guard let base = m.baseAddress else { return }
            for y in 0..<h {
                let row = base + y * w
                guard let first = memchr(row, 1, w) else { continue }       // a Bool is one byte, 0 or 1
                x0 = min(x0, first - UnsafeMutableRawPointer(mutating: row)); y0 = min(y0, y); y1 = y
                var x = w - 1
                while x > x1, row.load(fromByteOffset: x, as: UInt8.self) == 0 { x -= 1 }
                x1 = max(x1, x)
            }
        }
        return x1 < 0 ? nil : (x0, y0, x1, y1)
    }
}
