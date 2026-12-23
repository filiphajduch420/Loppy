import CoreGraphics
import Foundation

public enum Species: String, Codable, CaseIterable, Sendable { case cat, dog, rabbit }

/// sRGB, components 0...1.
public struct PetColor: Codable, Hashable, Sendable {
    public var r, g, b: Double
    public init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
    public init(_ hex: UInt32) {
        self.init(r: Double(hex >> 16 & 255) / 255, g: Double(hex >> 8 & 255) / 255, b: Double(hex & 255) / 255)
    }
}

/// CodingKeyRepresentable: `colors` is saved as a readable JSON object.
public enum CoatRegion: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
    case back, belly, face, muzzle, ears, innerEars, paws, tail, eyes, nose
}

public enum CoatPattern: String, Codable, CaseIterable, Sendable {
    case solid, bicolor, patches, tabby, points
}

public enum EarStyle: String, Codable, CaseIterable, Sendable { case upright, floppy }
public enum FurLength: String, Codable, CaseIterable, Sendable { case short, long, curly }
public enum Build: String, Codable, CaseIterable, Sendable { case slim, normal, chubby, round }

public struct PetAppearance: Codable, Hashable, Sendable {
    public var species: Species
    public var colors: [CoatRegion: PetColor]
    public var pattern: CoatPattern
    public var patternColor: PetColor
    public var ears: EarStyle
    public var fur: FurLength
    public var build: Build
    public var shape: BodyShape
    /// Fixed seed: patches and stripes look the same after every launch.
    public var patternSeed: UInt64
    public var outfit: Outfit

    public init(species: Species, colors: [CoatRegion: PetColor], pattern: CoatPattern, patternColor: PetColor,
                ears: EarStyle, fur: FurLength, build: Build, shape: BodyShape = BodyShape(), patternSeed: UInt64,
                outfit: Outfit = Outfit()) {
        self.species = species; self.colors = colors; self.pattern = pattern; self.patternColor = patternColor
        self.ears = ears; self.fur = fur; self.build = build; self.shape = shape
        self.patternSeed = patternSeed; self.outfit = outfit
    }

    /// Files of the prototype have no shape, those before 0.2 no outfit.
    public init(from d: any Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init(species: try c.decode(Species.self, forKey: .species), colors: try c.decode([CoatRegion: PetColor].self, forKey: .colors),
                  pattern: try c.decode(CoatPattern.self, forKey: .pattern), patternColor: try c.decode(PetColor.self, forKey: .patternColor),
                  ears: try c.decode(EarStyle.self, forKey: .ears), fur: try c.decode(FurLength.self, forKey: .fur),
                  build: try c.decode(Build.self, forKey: .build), shape: try c.decodeIfPresent(BodyShape.self, forKey: .shape) ?? BodyShape(),
                  patternSeed: try c.decode(UInt64.self, forKey: .patternSeed),
                  outfit: (try? c.decodeIfPresent(Outfit.self, forKey: .outfit)) ?? Outfit())
    }

    public subscript(_ region: CoatRegion) -> PetColor { colors[region] ?? colors[.back] ?? PetColor(0xB08D6A) }
}

public enum PetPose: String, Codable, CaseIterable, Sendable {
    case idle, walk, jump, land, sit, lie, sleep, eat, drink, petted, held, fall, special, weak, dead
    /// `lounge`: its own way to lie about – a rabbit on its side, a cat with its paws tucked in, a dog with its chin on the ground.
    /// `greet`: how it shows that it is glad. `stalk`: about to pounce. `nudge`: pushes a ball, or picks it up.
    case lounge, yawn, stretch, greet, sniff, stalk, nudge
}

/// Global Cocoa coordinates, origin at the bottom left of the main screen.
public struct PetWorld: Equatable, Sendable {
    public var screen: CGRect
    /// nil when hidden, at the side or unknown.
    public var dock: CGRect?
    public init(screen: CGRect, dock: CGRect?) { self.screen = screen; self.dock = dock }
}

/// One planned action. It is handed to Core Animation as a whole.
public struct PetStep: Equatable, Sendable {
    public var pose: PetPose
    public var from: CGPoint
    public var to: CGPoint
    /// Height of the arc above the higher end point; 0 = straight line.
    public var apex: CGFloat
    public var duration: TimeInterval
    public var facingRight: Bool
    /// Reduce Motion: fade out at `from` and in at `to` instead of moving there.
    public var fades: Bool

    public init(pose: PetPose, from: CGPoint, to: CGPoint, apex: CGFloat, duration: TimeInterval, facingRight: Bool,
                fades: Bool = false) {
        self.pose = pose; self.from = from; self.to = to; self.apex = apex
        self.duration = duration; self.facingRight = facingRight; self.fades = fades
    }

    /// A hop pushes off after `takeoff` and touches down at `touchdown` (fractions of the duration).
    public static let takeoff = 0.20, touchdown = 0.80

    /// Where the feet are at `u` (0...1 of the duration).
    public func position(at u: Double) -> CGPoint {
        if fades { return u < 0.5 ? from : to }
        guard from != to || apex > 0 else { return from }
        if u >= 1 { return to }                 // exactly, whatever the rounding below
        guard apex > 0 else {
            let k = pose == .fall ? u * u : u
            return CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k)
        }
        let k = min(1, max(0, (u - Self.takeoff) / (Self.touchdown - Self.takeoff)))
        if k <= 0 { return from }
        if k >= 1 { return to }
        // A ballistic arc through both end points: constant gravity, so rise and fall times differ
        // when the ends are at different heights.
        let top = max(from.y, to.y) + apex
        let up = (top - from.y).squareRoot(), down = (top - to.y).squareRoot()
        let s = k * (up + down) - up
        return CGPoint(x: from.x + (to.x - from.x) * k, y: top - s * s)
    }
}

/// How lively the animal is.
public enum Activity: String, Codable, CaseIterable, Sendable { case calm, normal, playful }
