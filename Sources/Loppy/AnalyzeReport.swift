import CoreGraphics
import Foundation
import PetArt
import PetCore
import PetPhoto

/// Debug: the photos with the points that were found, next to the animal made from them.
enum AnalyzeReport {
    static func run(_ paths: [String], species: Species, out: String) -> Bool {
        let H = 640.0
        var photos: [(CGImage, PhotoScan?)] = [], readings: [PhotoReading] = []
        for p in paths {
            let t = Date()
            guard let img = try? PhotoAnalyzer.load(URL(fileURLWithPath: p)) else { print("unreadable photo"); continue }
            let scan = (try? PhotoAnalyzer.scan(img)) ?? (try? PhotoAnalyzer.scanWithoutMask(img)), r = scan?.reading
            photos.append((img, scan))
            if let r { readings.append(r) }
            print(String(format: "photo %d: %.2f s, coverage %.0f %%, joints %d, ears %@", photos.count, -t.timeIntervalSinceNow,
                         (r?.coverage ?? 0) * 100, r?.joints.count ?? 0, r?.ears?.rawValue ?? "?"))
            print("   objects \(scan?.candidates.count ?? 0), \(scan?.hasMask == false ? "no mask, " : "")points \(scan?.pointsAreGuessed == true ? "guessed" : "from the pose"), \(r?.evidence ?? "")")
            let top = (r?.labels ?? [:]).sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(5)
            print("   labels: \(top.isEmpty ? "none" : top.map { String(format: "%@ %.2f", $0.key, $0.value) }.joined(separator: ", "))")
            if let scan {           // how long a corrected point takes
                let t = Date()
                _ = scan.reading(with: scan.points.map { PhotoPoint($0.part, at: $0.position.map { CGPoint(x: $0.x + 0.01, y: $0.y) }) })
                print(String(format: "   corrected in %.3f s", -t.timeIntervalSinceNow))
            }
            for (k, s) in (r?.samples ?? [:]).sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
                print("   \(k.rawValue): \(hex(s.color.color)) weight \(String(format: "%.2f", s.weight))")
            }
        }
        guard !readings.isEmpty else { print("no animal found"); return false }
        let look = PhotoAnalyzer.suggest(species, from: readings)
        let k = PhotoAnalyzer.kind(species, from: readings)
        print("kind \(k.kind?.rawValue ?? "none"), \(k.isSure ? String(format: "sure %.2f, looks like %@", k.confidence, k.breed ?? "?") : "the usual one"), suggested height \(k.height.map { String(format: "%.0f", $0) } ?? "none")\(k.otherSpecies.map { ", but the photos show a \($0.rawValue)" } ?? "")")
        print("pattern \(look.pattern.rawValue) \(hex(look.patternColor)), ears \(look.ears.rawValue)")
        for r in CoatRegion.allCases { print("   \(r.rawValue): \(hex(look[r]))") }

        let widths = photos.map { H * Double($0.0.width) / Double($0.0.height) }
        let total = widths.reduce(0, +) + H * 1.1
        guard let c = CGContext(data: nil, width: Int(total), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return false }
        var x = 0.0
        for (i, (img, r)) in photos.enumerated() {
            c.draw(img, in: CGRect(x: x, y: 0, width: widths[i], height: H))
            for (n, p) in r?.reading.joints ?? [:] {
                let q = CGRect(x: x + p.x * widths[i] - 3, y: H - p.y * H - 3, width: 6, height: 6)
                c.setFillColor(n.contains("ear") ? CGColor(red: 1, green: 0.8, blue: 0, alpha: 1) : n.contains("paw")
                               ? CGColor(red: 0, green: 1, blue: 0.4, alpha: 1) : CGColor(red: 1, green: 0.2, blue: 0.5, alpha: 1))
                c.fillEllipse(in: q)
            }
            // White rings: what the user would drag. Boxes: the objects to choose from, the chosen one thicker.
            c.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); c.setLineWidth(1.5)
            for p in (r?.points ?? []).compactMap(\.position) {
                c.strokeEllipse(in: CGRect(x: x + p.x * widths[i] - 7, y: H - p.y * H - 7, width: 14, height: 14))
            }
            c.setStrokeColor(CGColor(red: 0.2, green: 0.7, blue: 1, alpha: 1))
            for o in r?.candidates ?? [] {
                c.setLineWidth(o.id == r?.chosen ? 3 : 1)
                c.stroke(CGRect(x: x + o.box.minX * widths[i], y: H - o.box.maxY * H, width: o.box.width * widths[i], height: o.box.height * H))
            }
            x += widths[i]
        }
        c.setFillColor(CGColor(red: 0.87, green: 0.9, blue: 0.93, alpha: 1)); c.fill(CGRect(x: x, y: 0, width: H * 1.1, height: H))
        if let img = PetRenderer.image(look, pixelHeight: 760) {
            c.draw(img, in: CGRect(x: x - 20, y: -10, width: Double(img.width), height: 760))
        }
        guard let img = c.makeImage() else { return false }
        return ImageFile.writePNG(img, to: out)
    }

    static func hex(_ c: PetColor) -> String {
        String(format: "#%02X%02X%02X", Int((c.r * 255).rounded()), Int((c.g * 255).rounded()), Int((c.b * 255).rounded()))
    }
}
