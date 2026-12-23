import CoreGraphics
import PetCore

/// Example coats of every species.
public enum Samples {
    /// Regions that are not given take the color of the back.
    public static func coat(_ species: Species, back: UInt32, belly: UInt32? = nil, face: UInt32? = nil, muzzle: UInt32? = nil,
                            ears: UInt32? = nil, paws: UInt32? = nil, tail: UInt32? = nil, inner: UInt32 = 0xF0B4AE, eyes: UInt32 = 0x6B3F22,
                            nose: UInt32 = 0xE08E8E, pattern: CoatPattern = .solid, second: UInt32 = 0xFFFFFF, earStyle: EarStyle = .upright,
                            fur: FurLength = .short, build: Build = .normal, shape: BodyShape = BodyShape(), seed: UInt64 = 7) -> PetAppearance {
        let b = PetColor(back)
        func or(_ h: UInt32?, _ d: PetColor) -> PetColor { h.map { PetColor($0) } ?? d }
        return PetAppearance(species: species, colors: [
            .back: b, .belly: or(belly, b), .face: or(face, b), .muzzle: or(muzzle, b), .ears: or(ears, b),
            .innerEars: PetColor(inner), .paws: or(paws, b), .tail: or(tail, b), .eyes: PetColor(eyes), .nose: PetColor(nose),
        ], pattern: pattern, patternColor: PetColor(second), ears: earStyle, fur: fur, build: build, shape: shape, patternSeed: seed)
    }

    public static func rabbit(back: UInt32, belly: UInt32? = nil, face: UInt32? = nil, muzzle: UInt32? = nil, ears: UInt32? = nil,
                              paws: UInt32? = nil, tail: UInt32? = nil, inner: UInt32 = 0xF0B4AE, eyes: UInt32 = 0x6B3F22,
                              nose: UInt32 = 0xE08E8E, pattern: CoatPattern = .solid, second: UInt32 = 0xFFFFFF,
                              earStyle: EarStyle = .upright, seed: UInt64 = 7) -> PetAppearance {
        coat(.rabbit, back: back, belly: belly, face: face, muzzle: muzzle, ears: ears, paws: paws, tail: tail, inner: inner, eyes: eyes,
             nose: nose, pattern: pattern, second: second, earStyle: earStyle, seed: seed)
    }

    // Rabbits.
    public static let agouti = rabbit(back: 0xA67C52, belly: 0xF3E7D6, face: 0xAD845A, muzzle: 0xE9D7C0, ears: 0x96704A,
                                      paws: 0xD9BE9C, tail: 0xF7EFE4)
    public static let white = rabbit(back: 0xF7F4F0, muzzle: 0xFFFFFF, eyes: 0xB8434E, nose: 0xF0A0A4)
    public static let black = rabbit(back: 0x25232A, inner: 0x6A4C50, eyes: 0x5A3A24, nose: 0x4A3A3E)
    public static let dutch = rabbit(back: 0x6F737D, muzzle: 0xFFFFFF, paws: 0xFBFAF8, pattern: .bicolor, second: 0xFBFAF8)
    public static let lop = rabbit(back: 0xFAF6F0, ears: 0xC98A4B, pattern: .patches, second: 0xC98A4B, earStyle: .floppy)
    public static let tabby = rabbit(back: 0xB9A48C, belly: 0xEFE6DA, muzzle: 0xE8DCCB, pattern: .tabby, second: 0x5E4C3C)
    public static let himalayan = rabbit(back: 0xF6F1EA, eyes: 0xB8434E, nose: 0x5A4540, pattern: .points, second: 0x4B3A35)
    public static let angora = coat(.rabbit, back: 0xD9CDBF, belly: 0xF4EEE6, muzzle: 0xF1E9DF, ears: 0xB7A591, tail: 0xF4EEE6, fur: .long)

    // Cats.
    static let mackerel = coat(.cat, back: 0xB39A7E, belly: 0xEFE5D8, face: 0xB8A085, muzzle: 0xF3EBE0, ears: 0xA58C70, paws: 0xE2D4C2,
                               eyes: 0x8FBF4D, nose: 0xD98A80, pattern: .tabby, second: 0x4E3D30)
    static let ginger = coat(.cat, back: 0xE39A4E, belly: 0xFBEBD6, muzzle: 0xFDF3E6, paws: 0xFBEBD6, eyes: 0xD9A53A, nose: 0xE79084,
                             pattern: .tabby, second: 0xB9622A)
    static let tuxedo = coat(.cat, back: 0x26242B, inner: 0x7A565A, eyes: 0xC7C443, nose: 0xE79A98, pattern: .bicolor, second: 0xFBFAF8)
    static let whiteCat = coat(.cat, back: 0xF8F5F1, muzzle: 0xFFFFFF, eyes: 0x5BA7DB, nose: 0xF0A0A4, fur: .long)
    static let blackCat = coat(.cat, back: 0x232127, inner: 0x5E464B, eyes: 0xE0B83A, nose: 0x3A3034)
    static let siamese = coat(.cat, back: 0xEFE3D2, inner: 0x8A6A62, eyes: 0x4F9BE0, nose: 0x4A3833, pattern: .points, second: 0x5A443A, build: .slim)
    static let calico = coat(.cat, back: 0xFBF7F1, ears: 0xD98842, eyes: 0x9DB64A, pattern: .patches, second: 0xD98842)
    static let british = coat(.cat, back: 0x8A93A1, belly: 0x9CA5B2, inner: 0xC79FA0, eyes: 0xE39A34, nose: 0x6D7482, earStyle: .floppy, build: .chubby)

    // Dogs.
    static let mongrel = coat(.dog, back: 0xC08A54, belly: 0xF2E2CB, face: 0xC6925C, muzzle: 0xF4E8D6, ears: 0x9A6638, paws: 0xEFDDC4, tail: 0xC9975F,
                              nose: 0x2B2226, earStyle: .floppy)
    static let blackTan = coat(.dog, back: 0x2A272C, belly: 0xB9783F, muzzle: 0xC48449, paws: 0xC48449, inner: 0x7A565A, nose: 0x141114)
    static let whiteDog = coat(.dog, back: 0xF8F5F0, belly: 0xFFFFFF, muzzle: 0xFFFFFF, nose: 0x2B2226, fur: .long)
    static let blackDog = coat(.dog, back: 0x232127, inner: 0x5E464B, eyes: 0x7A4A26, nose: 0x131114, earStyle: .floppy)
    static let collie = coat(.dog, back: 0x2C2A30, inner: 0x8A6468, nose: 0x1C181B, pattern: .bicolor, second: 0xFBFAF8, fur: .long)
    static let terrier = coat(.dog, back: 0xFBF8F3, ears: 0x8E5A33, nose: 0x2B2226, pattern: .patches, second: 0x8E5A33, earStyle: .floppy, build: .slim)
    static let brindle = coat(.dog, back: 0xA9793F, belly: 0xD6B48A, muzzle: 0x4A372B, ears: 0x7A5630, nose: 0x1F191B, pattern: .tabby, second: 0x3F2C20,
                              build: .chubby)
    static let shepherd = coat(.dog, back: 0xC99A62, belly: 0xE6CCA4, ears: 0x3A2E2A, inner: 0x9C7468, nose: 0x1C181B, pattern: .points, second: 0x3B2F2B)

    /// One typical coat for every ready-made body.
    public static func kinds(_ s: Species) -> [(BodyKind, PetAppearance)] {
        BodyKind.all(s).map { k in
            var look = typical(k)
            look.take(k)
            return (k, look)
        }
    }

    private static func typical(_ k: BodyKind) -> PetAppearance {
        switch k {
        case .dogMedium: coat(.dog, back: 0xFBF8F3, ears: 0x9A5F33, nose: 0x2B2226, pattern: .patches, second: 0x9A5F33, seed: 3)
        case .dogSmall: coat(.dog, back: 0xD9AC74, belly: 0xF7EBD8, muzzle: 0xF3E4CD, ears: 0xC4935A, paws: 0xF3E4CD, eyes: 0x4A2C1A, nose: 0x2B2226)
        case .dogShortLegged: blackTan
        case .dogFlatFaced: coat(.dog, back: 0xDDBE94, belly: 0xE9D3B2, muzzle: 0x40342F, ears: 0x3E322E, inner: 0x9C7468, eyes: 0x4A2C1A, nose: 0x1C181B)
        case .dogSlender: coat(.dog, back: 0x9AA0AA, belly: 0xC9CDD4, muzzle: 0xB4B9C2, ears: 0x868C97, nose: 0x34343C)
        case .dogShepherd: shepherd
        case .dogSpitz: coat(.dog, back: 0x7C828E, belly: 0xFBFAF8, face: 0x858B97, muzzle: 0xFFFFFF, ears: 0x6A707C, paws: 0xFBFAF8, tail: 0x8D939E,
                             eyes: 0x5BA7DB, nose: 0x2B2226, pattern: .bicolor, second: 0xFBFAF8)
        case .dogCurly: coat(.dog, back: 0xF6EDE0, belly: 0xFBF6EE, ears: 0xE9D9C3, nose: 0x2B2226)
        case .dogLarge: coat(.dog, back: 0xC98F4E, belly: 0xEBD0A8, muzzle: 0xE9CFA9, ears: 0xA86F36, paws: 0xE6C899, nose: 0x2B2226)
        case .catUsual: mackerel
        case .catSlender: siamese
        case .catFlatFaced: coat(.cat, back: 0xF0D9BC, belly: 0xFCF3E6, face: 0xF2DDC2, muzzle: 0xFDF6EC, ears: 0xE2BE95, tail: 0xEBCDA8, eyes: 0xD98A2E, nose: 0xE08E84)
        case .catShortLegged: ginger
        }
    }

    /// A nice default for people without a photo.
    public static func standard(_ s: Species) -> PetAppearance {
        switch s { case .rabbit: agouti; case .cat: mackerel; case .dog: mongrel }
    }

    public static func all(_ s: Species) -> [PetAppearance] {
        switch s {
        case .rabbit: [agouti, white, black, dutch, lop, tabby, himalayan, angora]
        case .cat: [mackerel, ginger, tuxedo, whiteCat, blackCat, siamese, calico, british]
        case .dog: [mongrel, blackTan, whiteDog, blackDog, collie, terrier, brindle, shepherd]
        }
    }
}
