import Accelerate
import Foundation

/// Markings on the body: is it one coat with light and shadow on it, two coats, or stripes?
/// Everything here would rather miss a marking than invent one.
struct CoatMarks: Sendable {
    struct Split: Sendable {
        var light: OKLab, dark: OKLab
        var darkShare: Double
        /// Share of dark fur in the upper and the lower half of the body.
        var darkAbove: Double, darkBelow: Double
        /// The smaller color sits (almost) only in the lower half, like a white chest and legs.
        var lightIsBelow: Bool { darkAbove > 0.9 && darkAbove - darkBelow > 0.15 }
        /// Separate areas of the rarer color. One alone may as well be a bib, a saddle or a cast shadow.
        var areas: Int
        /// Too dark, or of too different a hue, to be the lighter fur in the shade.
        var isCertain = true
        /// Share of the body on the wrong side of the straight line that parts the two colors best. A cast shadow has
        /// such a border, a coat hardly ever.
        var bend = 1.0
        /// Light and shade on one coat stay below 0.12, gray and white on drawn rabbits is above 0.2.
        var isCredible: Bool { isCertain || bend > 0.18 }
        var darkIsBelow: Bool { darkAbove < 0.1 && darkBelow - darkAbove > 0.15 }

        /// Which of the two coats most of these pixels belong to.
        func coat(of fur: [OKLab]) -> OKLab? {
            guard fur.count >= 12 else { return nil }
            // The rim of white fur is neither; nor are skin and eyes.
            let near = 0.3 * light.distance(dark)
            // Dark fur in the shade is still the dark coat; there is no third one below it.
            func isDark(_ p: OKLab) -> Bool {
                let k = min(1, max(p.L, 0) / max(dark.L, 0.01))
                return p.distance(OKLab(L: dark.L * k, a: dark.a * k, b: dark.b * k)) < near
            }
            let d = fur.reduce(0) { $0 + (isDark($1) ? 1 : 0) }, l = fur.reduce(0) { $0 + ($1.distance(light) < near ? 1 : 0) }
            guard d + l >= max(12, fur.count / 4), max(d, l) * 3 > (d + l) * 2 else { return nil }
            return d > l ? dark : light
        }
    }
    struct Stripes: Sendable {
        /// Share of the body covered by stripes, and how much they differ from the fur between them.
        var cover: Double, contrast: Double
        /// Separate, long and narrow dark marks.
        var count: Int
        var light: OKLab, dark: OKLab
    }
    /// Two coats on the body itself.
    var split: Split?
    /// Two coats on the whole animal, head and legs included.
    var whole: Split?
    var stripes: Stripes?

    init() {}

    /// `body` marks the body's pixels, `size` is the square root of the whole animal's area in pixels.
    init(_ px: Pixels, body: [Bool], whole: [Bool]? = nil, size: Double) {
        self.whole = whole.flatMap { Grid(px, body: $0, cell: size / 100)?.split(whole: true) }
        guard let g = Grid(px, body: body, cell: size / 100) else { return }
        stripes = g.stripes()
        split = g.split()
    }

    /// The body in cells of a hundredth of the animal's size, so that every photo is judged at the same scale.
    struct Grid {
        let w: Int, h: Int
        let labs: [OKLab], on: [Bool]
        let count: Int

        init?(_ px: Pixels, body: [Bool], cell: Double) {
            guard let b = Mask.box(body, w: px.w, h: px.h) else { return nil }
            let step = max(1, cell)
            w = max(1, Int(Double(b.x1 - b.x0 + 1) / step)); h = max(1, Int(Double(b.y1 - b.y0 + 1) / step))
            guard w >= 8, h >= 8, w <= 1200, h <= 1200 else { return nil }
            var labs: [OKLab] = [], on: [Bool] = []
            labs.reserveCapacity(w * h); on.reserveCapacity(w * h)
            for y in 0..<h { for x in 0..<w {
                let i = (b.y0 + Int((Double(y) + 0.5) * step)) * px.w + b.x0 + Int((Double(x) + 0.5) * step)
                let inside = i < body.count && body[i]
                on.append(inside); labs.append(inside ? px.lab(i) : OKLab(L: 0, a: 0, b: 0))
            } }
            self.labs = labs; self.on = on
            count = on.reduce(0) { $0 + ($1 ? 1 : 0) }
            guard count > 250 else { return nil }
        }

        /// Gaussian blur that ignores everything outside the body. Several layers share the work for the outline.
        func blurred(_ layers: [[Double]], _ sigma: Double) -> [[Double]] {
            // Cells hardly any of the body reaches are divided by infinity and become zero.
            let m = on.map { $0 ? 1.0 : 0 }, b = smooth(m, sigma).map { $0 > 1e-6 ? $0 : .infinity }
            return layers.map { vDSP.divide(smooth(vDSP.multiply($0, m), sigma), b) }
        }
        func blurred(_ v: [Double], _ sigma: Double) -> [Double] { blurred([v], sigma)[0] }

        /// Plain blur; beyond the edge of the grid everything is zero.
        private func smooth(_ v: [Double], _ sigma: Double) -> [Double] {
            let r = Int((sigma * 2.5).rounded(.up)), kernel = (-r...r).map { exp(-Double($0 * $0) / (2 * sigma * sigma)) }
            /// Blurs the lines and swaps rows and columns, so that doing it twice does both directions.
            func pass(_ s: [Double], w: Int, h: Int) -> [Double] {
                var line = [Double](repeating: 0, count: w + 2 * r), out = [Double](repeating: 0, count: w * h)
                s.withUnsafeBufferPointer { s in out.withUnsafeMutableBufferPointer { out in line.withUnsafeMutableBufferPointer { line in
                    for y in 0..<h {
                        memcpy(line.baseAddress! + r, s.baseAddress! + y * w, w * MemoryLayout<Double>.stride)
                        vDSP_convD(line.baseAddress!, 1, kernel, 1, out.baseAddress! + y, h, vDSP_Length(w), vDSP_Length(2 * r + 1))
                    }
                } } }
                return out
            }
            return pass(pass(v, w: w, h: h), w: h, h: w)
        }

        /// Two different coats: two clusters far apart, hardly anything between them, lying in large areas,
        /// and not explained by the darker one being the same fur in the shade.
        func split(whole: Bool = false) -> Split? {
            // Single hairs and noise are not a second color.
            let soft = blurred([labs.map(\.L), labs.map(\.a), labs.map(\.b)], 0.8), L = soft[0], A = soft[1], B = soft[2]
            let cells = (0..<w * h).filter { on[$0] }
            let c = { (i: Int) in OKLab(L: L[i], a: A[i], b: B[i]) }
            let s = cells.sorted { L[$0] < L[$1] }
            var dark = c(s[s.count / 10]), light = c(s[s.count * 9 / 10])
            for _ in 0..<12 {
                var d = (L: 0.0, a: 0.0, b: 0.0, n: 0.0), g = d
                for i in cells {
                    let (l, a, b) = (L[i], A[i], B[i])
                    let toDark = (l - dark.L) * (l - dark.L) + (a - dark.a) * (a - dark.a) + (b - dark.b) * (b - dark.b)
                    let toLight = (l - light.L) * (l - light.L) + (a - light.a) * (a - light.a) + (b - light.b) * (b - light.b)
                    if toDark < toLight { d.L += l; d.a += a; d.b += b; d.n += 1 } else { g.L += l; g.a += a; g.b += b; g.n += 1 }
                }
                guard d.n > 0, g.n > 0 else { return nil }
                let was = (dark, light)
                dark = OKLab(L: d.L / d.n, a: d.a / d.n, b: d.b / d.n); light = OKLab(L: g.L / g.n, a: g.a / g.n, b: g.b / g.n)
                if was == (dark, light) { break }
            }
            if light.L < dark.L { swap(&light, &dark) }
            let gap = light.distance(dark)
            guard gap > 0.2, light.L > 0.1 else { return nil }
            // Shade multiplies all three light components alike, which scales L, a and b by the same factor. Under an
            // animal that factor goes down to about 0.6, so black on white is always two coats. Gray on white may be
            // either; it is passed on as doubtful and needs the right places on the animal as well.
            let k = dark.L / light.L
            func otherHue(_ light: OKLab, _ dark: OKLab) -> Bool {
                let k = max(dark.L / light.L, 0.2)
                return hypot(dark.a / k - light.a, dark.b / k - light.b) > 0.07 && k < 0.9
            }
            let sure = k < 0.5 || otherHue(light, dark), grayOnWhite = k < 0.66 && light.L > 0.8 && light.chroma < 0.05
            guard sure || (whole && grayOnWhite) else { return nil }

            var isDark = [Double](repeating: 0, count: w * h), between = 0
            for i in cells {
                let p = c(i)
                let t = ((p.L - dark.L) * (light.L - dark.L) + (p.a - dark.a) * (light.a - dark.a) + (p.b - dark.b) * (light.b - dark.b)) / (gap * gap)
                if t < 0.5 { isDark[i] = 1 }
                if t > 0.33, t < 0.67 { between += 1 }
            }
            let share = cells.reduce(0) { $0 + isDark[$1] } / Double(cells.count)
            guard share > 0.1, share < 0.9, Double(between) / Double(cells.count) < 0.16 else { return nil }
            // Large areas: around most cells there is only one of the two colors.
            let near = blurred(isDark, 3)
            let pure = cells.reduce(0) { $0 + (abs(near[$1] - 0.5) > 0.3 ? 1 : 0) }
            guard Double(pure) / Double(cells.count) > 0.6 else { return nil }

            let ys = cells.map { $0 / w }.sorted(), middle = ys[ys.count / 2]
            let up = cells.filter { $0 / w <= middle }, down = cells.filter { $0 / w > middle }
            func part(_ l: [Int]) -> Double { l.isEmpty ? share : l.reduce(0) { $0 + isDark[$1] } / Double(l.count) }
            // The colors themselves without shadows and glints.
            let D = cells.filter { isDark[$0] == 1 }.map { labs[$0] }, G = cells.filter { isDark[$0] == 0 }.map { labs[$0] }
            let l = Sampler.furColor(G, body: true) ?? light, d = Sampler.furColor(D, body: true) ?? dark
            // Even the hard shadow of the sun leaves a tenth of the light, and with it half of the lightness.
            let certain = d.L / max(l.L, 0.01) < 0.4 || otherHue(l, d)
            return Split(light: l, dark: d, darkShare: share,
                         darkAbove: part(up), darkBelow: part(down),
                         areas: Self.areas(on.indices.map { on[$0] && (isDark[$0] == 1) == (share < 0.5) }, w: w, h: h)
                             .filter { $0.count * 50 > cells.count }.count, isCertain: certain, bend: bend(isDark, cells))
        }

        /// Least squares: dark or not from the place alone.
        private func bend(_ isDark: [Double], _ cells: [Int]) -> Double {
            let n = Double(cells.count)
            let mx = cells.reduce(0) { $0 + Double($1 % w) } / n, my = cells.reduce(0) { $0 + Double($1 / w) } / n
            let md = cells.reduce(0) { $0 + isDark[$1] } / n
            var xx = 0.0, xy = 0.0, yy = 0.0, xd = 0.0, yd = 0.0
            for i in cells {
                let x = Double(i % w) - mx, y = Double(i / w) - my, d = isDark[i] - md
                xx += x * x; xy += x * y; yy += y * y; xd += x * d; yd += y * d
            }
            let det = xx * yy - xy * xy
            guard det > 1e-9 else { return 1 }
            let a = (xd * yy - yd * xy) / det, b = (yd * xx - xd * xy) / det
            // The line goes where it leaves as many cells on the dark side as there are dark ones.
            let side = cells.map { (a * Double($0 % w) + b * Double($0 / w), isDark[$0]) }.sorted { $0.0 > $1.0 }
            let dark = Int(md * n)
            return (side.prefix(dark).reduce(0) { $0 + 1 - $1.1 } + side.dropFirst(dark).reduce(0) { $0 + $1.1 }) / n
        }

        /// Repeated lighter and darker bands of a tabby's width that run in a common direction.
        func stripes() -> Stripes? {
            let L = labs.map(\.L)
            let fine = blurred(L, 1.1), coarse = blurred(L, 5)
            // The rim is left out: the blur sees only one side there.
            let depth = smooth(on.map { $0 ? 1 : 0 }, 3), full = smooth([Double](repeating: 1, count: w * h), 3)
            let inner = (0..<w * h).filter { on[$0] && depth[$0] > 0.93 * full[$0] }
            guard inner.count > 250 else { return nil }
            var band = [Double](repeating: 0, count: w * h)
            for i in 0..<w * h where on[i] { band[i] = fine[i] - coarse[i] }
            let contrast = (inner.reduce(0) { $0 + band[$1] * band[$1] } / Double(inner.count)).squareRoot()
            var xx = [Double](repeating: 0, count: w * h), yy = xx, xy = xx
            for y in 1..<h - 1 { for x in 1..<w - 1 {
                let i = y * w + x
                guard on[i], on[i - 1], on[i + 1], on[i - w], on[i + w] else { continue }
                let gx = band[i + 1] - band[i - 1], gy = band[i + w] - band[i - w]
                xx[i] = gx * gx; yy[i] = gy * gy; xy[i] = gx * gy
            } }
            let wide = blurred([xx, yy, xy, vDSP.multiply(band, band)], 5), X = wide[0], Y = wide[1], Z = wide[2], energy = wide[3]
            // Judged place by place: the edge of a white bib is one strong line, stripes are everywhere.
            let striped = inner.filter { i in
                let e = X[i] + Y[i]
                return energy[i].squareRoot() > 0.03 && e > 1e-9 && hypot(X[i] - Y[i], 2 * Z[i]) / e > 0.55
            }
            let dark = inner.filter { band[$0] < -contrast * 0.6 }.map { labs[$0] }
            let light = inner.filter { band[$0] > contrast * 0.2 }.map { labs[$0] }
            guard let d = Sampler.furColor(dark), let l = Sampler.furColor(light) else { return nil }
            return Stripes(cover: Double(striped.count) / Double(inner.count), contrast: contrast,
                           count: longMarks(band.map { $0 < -contrast * 0.5 }), light: l, dark: d)
        }

        /// Connected areas of a mask, as lists of cells.
        static func areas(_ on: [Bool], w: Int, h: Int) -> [[Int]] {
            var seen = on.map { !$0 }, out: [[Int]] = []
            for start in seen.indices where !seen[start] {
                var stack = [start], area: [Int] = []
                seen[start] = true
                while let i = stack.popLast() {      // every cell enters once
                    area.append(i)
                    let x = i % w, y = i / w
                    if x > 0, !seen[i - 1] { seen[i - 1] = true; stack.append(i - 1) }
                    if x < w - 1, !seen[i + 1] { seen[i + 1] = true; stack.append(i + 1) }
                    if y > 0, !seen[i - w] { seen[i - w] = true; stack.append(i - w) }
                    if y < h - 1, !seen[i + w] { seen[i + w] = true; stack.append(i + w) }
                }
                out.append(area)
            }
            return out
        }

        /// Areas at least twice as long as wide and no wider than a stripe.
        private func longMarks(_ on: [Bool]) -> Int {
            var n = 0
            for area in Self.areas(on, w: w, h: h) {
                guard area.count >= 15 else { continue }
                let k = Double(area.count), mx = area.reduce(0) { $0 + Double($1 % w) } / k, my = area.reduce(0) { $0 + Double($1 / w) } / k
                var xx = 0.0, yy = 0.0, xy = 0.0
                for i in area { let dx = Double(i % w) - mx, dy = Double(i / w) - my; xx += dx * dx / k; yy += dy * dy / k; xy += dx * dy / k }
                let m = (xx + yy) / 2, d = hypot((xx - yy) / 2, xy)
                // A bar of length l has a variance of l²/12 along it. Stripes bend, so the width comes from the area.
                let long = (12 * (m + d)).squareRoot(), wide = k / max(1, long)
                if long > 2 * wide, wide < 9 { n += 1 }
            }
            return n
        }
    }
}
