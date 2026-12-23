import Foundation
import PetCore

/// A perceptual color space: equal distances look about equally different.
public struct OKLab: Equatable, Sendable {
    public var L, a, b: Double
    public init(L: Double, a: Double, b: Double) { self.L = L; self.a = a; self.b = b }

    public init(_ c: PetColor) {
        func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        self.init(linearR: lin(c.r), g: lin(c.g), b: lin(c.b))
    }

    /// From linear light.
    init(linearR r: Double, g: Double, b: Double) {
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        self.init(L: 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                  a: 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                  b: 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    public var color: PetColor {
        func gam(_ v: Double) -> Double {
            let x = min(1, max(0, v))
            return x <= 0.0031308 ? x * 12.92 : 1.055 * pow(x, 1 / 2.4) - 0.055
        }
        let l = pow(L + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(L - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(L - 0.0894841775 * a - 1.2914855480 * b, 3)
        return PetColor(r: gam(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
                        g: gam(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
                        b: gam(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))
    }

    public func distance(_ o: OKLab) -> Double {
        let x = L - o.L, y = a - o.a, z = b - o.b
        return (x * x + y * y + z * z).squareRoot()
    }

    var chroma: Double { (a * a + b * b).squareRoot() }

    static func mean(_ list: [(OKLab, Double)]) -> OKLab? {
        let w = list.reduce(0) { $0 + $1.1 }
        guard w > 0 else { return nil }
        return OKLab(L: list.reduce(0) { $0 + $1.0.L * $1.1 } / w, a: list.reduce(0) { $0 + $1.0.a * $1.1 } / w,
                     b: list.reduce(0) { $0 + $1.0.b * $1.1 } / w)
    }
}
