/// Proportions of cats and dogs. Rabbits always use the default.
public struct BodyShape: Codable, Hashable, Sendable {
    public enum Legs: String, Codable, CaseIterable, Sendable { case short, normal, long }
    public enum Muzzle: String, Codable, CaseIterable, Sendable { case flat, normal, long }
    public enum Tail: String, Codable, CaseIterable, Sendable { case normal, curled, short }

    public var legs: Legs, muzzle: Muzzle, tail: Tail
    public init(legs: Legs = .normal, muzzle: Muzzle = .normal, tail: Tail = .normal) {
        self.legs = legs; self.muzzle = muzzle; self.tail = tail
    }
}

/// Ready-made bodies to start from. Not breeds, but every common breed comes close to one of them.
public enum BodyKind: String, Codable, CaseIterable, Sendable {
    case dogMedium, dogSmall, dogShortLegged, dogFlatFaced, dogSlender, dogShepherd, dogSpitz, dogCurly, dogLarge
    case catUsual, catSlender, catFlatFaced, catShortLegged

    public static func all(_ s: Species) -> [BodyKind] {
        switch s {
        case .dog: [.dogMedium, .dogSmall, .dogShortLegged, .dogFlatFaced, .dogSlender, .dogShepherd, .dogSpitz, .dogCurly, .dogLarge]
        case .cat: [.catUsual, .catSlender, .catFlatFaced, .catShortLegged]
        case .rabbit: []
        }
    }

    public struct Traits: Equatable, Sendable {
        public var shape: BodyShape, ears: EarStyle, fur: FurLength, build: Build
        /// Points; a suggestion for the size setting.
        public var height: Double
    }

    public var traits: Traits {
        func t(_ l: BodyShape.Legs, _ m: BodyShape.Muzzle, _ tail: BodyShape.Tail, _ e: EarStyle, _ f: FurLength, _ b: Build, _ h: Double) -> Traits {
            Traits(shape: BodyShape(legs: l, muzzle: m, tail: tail), ears: e, fur: f, build: b, height: h)
        }
        return switch self {
        case .dogMedium: t(.normal, .normal, .normal, .floppy, .short, .normal, 76)            // beagle, spaniel, mongrel
        case .dogSmall: t(.normal, .normal, .normal, .upright, .short, .slim, 56)              // chihuahua, small terriers
        case .dogShortLegged: t(.short, .long, .normal, .floppy, .short, .normal, 60)          // dachshund, basset, corgi
        case .dogFlatFaced: t(.normal, .flat, .curled, .floppy, .short, .chubby, 60)           // pug, bulldog
        case .dogSlender: t(.long, .long, .normal, .floppy, .short, .slim, 96)                 // greyhound, vizsla
        case .dogShepherd: t(.normal, .long, .normal, .upright, .long, .normal, 96)            // German shepherd, collie
        case .dogSpitz: t(.normal, .normal, .curled, .upright, .long, .normal, 84)             // husky, shiba, pomeranian
        case .dogCurly: t(.normal, .normal, .short, .floppy, .curly, .normal, 72)              // poodle, bichon
        case .dogLarge: t(.long, .normal, .normal, .floppy, .short, .chubby, 112)              // mastiff, St. Bernard, retriever
        case .catUsual: t(.normal, .normal, .normal, .upright, .short, .normal, 72)
        case .catSlender: t(.long, .long, .normal, .upright, .short, .slim, 72)                // Siamese
        case .catFlatFaced: t(.normal, .flat, .normal, .upright, .long, .chubby, 68)           // Persian
        case .catShortLegged: t(.short, .normal, .normal, .upright, .short, .normal, 60)       // munchkin
        }
    }
}

extension PetAppearance {
    /// Takes over the body, keeps the coat.
    public mutating func take(_ k: BodyKind) {
        let t = k.traits
        shape = t.shape; ears = t.ears; fur = t.fur; build = t.build
    }

    /// The ready-made body this animal has right now, if any.
    public var kind: BodyKind? {
        BodyKind.all(species).first { let t = $0.traits; return t.shape == shape && t.ears == ears && t.fur == fur && t.build == build }
    }
}
