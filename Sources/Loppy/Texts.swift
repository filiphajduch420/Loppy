import PetArt
import PetCore
import PetPhoto
import SwiftUI

// What the types of PetCore are called in the windows.

extension Species {
    var title: LocalizedStringKey {
        switch self { case .cat: "Cat"; case .dog: "Dog"; case .rabbit: "Rabbit" }
    }
}

extension Species {
    var looksLike: LocalizedStringKey {
        switch self { case .cat: "This looks more like a cat."; case .dog: "This looks more like a dog."; case .rabbit: "This looks more like a rabbit." }
    }
    var switchTo: LocalizedStringKey {
        switch self { case .cat: "Change to Cat"; case .dog: "Change to Dog"; case .rabbit: "Change to Rabbit" }
    }
}

/// The breeds of `PhotoAnalyzer.breeds` in words.
enum Breed {
    static func name(_ label: String) -> String? {
        switch label {
        case "basset": String(localized: "basset")
        case "corgi": String(localized: "corgi")
        case "dachshund": String(localized: "dachshund")
        case "basenji": String(localized: "basenji")
        case "chihuahua": String(localized: "chihuahua")
        case "jack_russell_terrier": String(localized: "Jack Russell terrier")
        case "bulldog": String(localized: "bulldog")
        case "pug": String(localized: "pug")
        case "dalmatian": String(localized: "Dalmatian")
        case "doberman": String(localized: "Doberman")
        case "greyhound": String(localized: "greyhound")
        case "irish_wolfhound": String(localized: "Irish wolfhound")
        case "vizsla": String(localized: "vizsla")
        case "weimaraner": String(localized: "Weimaraner")
        case "australian_shepherd": String(localized: "Australian shepherd")
        case "collie": String(localized: "collie")
        case "german_shepherd": String(localized: "German shepherd")
        case "husky": String(localized: "husky")
        case "malamute": String(localized: "malamute")
        case "pomeranian": String(localized: "Pomeranian")
        case "bichon": String(localized: "bichon")
        case "poodle": String(localized: "poodle")
        case "mastiff": String(localized: "mastiff")
        case "newfoundland": String(localized: "Newfoundland")
        case "retriever": String(localized: "retriever")
        case "rottweiler": String(localized: "Rottweiler")
        case "saint_bernard": String(localized: "Saint Bernard")
        case "beagle": String(localized: "beagle")
        case "schnauzer": String(localized: "schnauzer")
        case "setter": String(localized: "setter")
        case "spaniel": String(localized: "spaniel")
        default: nil
        }
    }
}

extension CoatPattern {
    var title: LocalizedStringKey {
        switch self {
        case .solid: "Solid"
        case .points: "Dark Points"
        case .bicolor: "Two-Tone"
        case .patches: "Patches"
        case .tabby: "Stripes"
        }
    }
}

extension CoatRegion {
    var title: LocalizedStringKey {
        switch self {
        case .back: "Body"
        case .belly: "Belly"
        case .face: "Head"
        case .muzzle: "Muzzle"
        case .ears: "Ears"
        case .innerEars: "Inner Ears"
        case .paws: "Paws"
        case .tail: "Tail"
        case .eyes: "Eyes"
        case .nose: "Nose"
        }
    }
}

extension PhotoPoint.Part {
    var title: LocalizedStringKey {
        switch self {
        case .eye: "Eye"
        case .nose: "Nose"
        case .earBase: "Base of the Ear"
        case .earTip: "Tip of the Ear"
        case .back: "Body"
        case .belly: "Belly"
        case .paw: "Paw"
        case .tail: "Tail"
        }
    }
}

extension BodyKind {
    var title: LocalizedStringKey {
        switch self {
        case .dogMedium: "Medium"
        case .dogSmall: "Small"
        case .dogShortLegged, .catShortLegged: "Short-Legged"
        case .dogFlatFaced, .catFlatFaced: "Flat-Faced"
        case .dogSlender, .catSlender: "Slender"
        case .dogShepherd: "Shepherd"
        case .dogSpitz: "Spitz"
        case .dogCurly: "Curly-Haired"
        case .dogLarge: "Large"
        case .catUsual: "Usual"
        }
    }
    var example: LocalizedStringKey {
        switch self {
        case .dogMedium: "like a beagle"
        case .dogSmall: "like a chihuahua"
        case .dogShortLegged: "like a dachshund"
        case .dogFlatFaced: "like a pug"
        case .dogSlender: "like a greyhound"
        case .dogShepherd: "like a collie"
        case .dogSpitz: "like a husky"
        case .dogCurly: "like a poodle"
        case .dogLarge: "like a Saint Bernard"
        case .catUsual: "like most cats"
        case .catSlender: "like a Siamese"
        case .catFlatFaced: "like a Persian"
        case .catShortLegged: "like a munchkin"
        }
    }
    /// How the type looks in its tile.
    var sample: PetAppearance { Self.samples[self] ?? Samples.standard(.dog) }
    private static let samples = Dictionary(uniqueKeysWithValues: Species.allCases.flatMap(Samples.kinds))
}

extension BodyShape.Legs {
    var title: LocalizedStringKey { switch self { case .short: "Short Legs"; case .normal: "Medium"; case .long: "Long Legs" } }
}
extension BodyShape.Muzzle {
    var title: LocalizedStringKey { switch self { case .flat: "Flat"; case .normal: "Medium"; case .long: "Long Muzzle" } }
}
extension BodyShape.Tail {
    var title: LocalizedStringKey { switch self { case .normal: "Long Tail"; case .curled: "Curled"; case .short: "Short Tail" } }
}

extension EarStyle {
    var title: LocalizedStringKey { self == .upright ? "Upright" : "Floppy" }
}
extension FurLength {
    var title: LocalizedStringKey {
        switch self { case .short: "Short"; case .long: "Long"; case .curly: "Curly" }
    }
}
extension Build {
    var title: LocalizedStringKey {
        switch self { case .slim: "Slim"; case .normal: "Medium"; case .chubby: "Chubby"; case .round: "Very Chubby" }
    }
}
extension Activity {
    var title: LocalizedStringKey {
        switch self { case .calm: "Calm"; case .normal: "Normal"; case .playful: "Playful" }
    }
}

extension Outfit.Neck {
    var title: LocalizedStringKey {
        switch self { case .none: "Nothing"; case .collar: "Collar"; case .scarf: "Scarf"; case .bandana: "Bandana"; case .bowTie: "Bow Tie" }
    }
}

extension Outfit.Hat {
    var title: LocalizedStringKey {
        switch self {
        case .none: "Nothing"; case .santa: "Santa Hat"; case .beanie: "Winter Hat"; case .party: "Party Hat"; case .bow: "Bow"; case .flower: "Flower"
        }
    }
}

extension LifeMode {
    var title: LocalizedStringKey { self == .immortal ? "Immortal" : "Survival" }
    var explanation: LocalizedStringKey {
        self == .immortal ? "Your pet simply lives on your desktop. Feeding is just for fun."
            : "Your pet needs food and water. Without them it gets weak and can die."
    }
}

/// How the animal is doing, in words.
enum Mood {
    case dead, ill, hungryAndThirsty, hungry, thirsty, paused, hidden, well

    @MainActor init(_ p: Companion, in m: AppModel) {
        let a = p.alerts
        self = p.isDead ? .dead : a.contains(.ill) ? .ill : a.isSuperset(of: [.hungry, .thirsty]) ? .hungryAndThirsty
            : a.contains(.hungry) ? .hungry : a.contains(.thirsty) ? .thirsty : m.paused ? .paused : m.hidden ? .hidden : .well
    }

    var text: String {
        switch self {
        case .dead: String(localized: "Is no longer with us")
        case .ill: String(localized: "Isn't feeling well")
        case .hungryAndThirsty: String(localized: "Is hungry and thirsty")
        case .hungry: String(localized: "Is hungry")
        case .thirsty: String(localized: "Is thirsty")
        case .paused: String(localized: "Is taking a nap")
        case .hidden: String(localized: "Is hiding")
        case .well: String(localized: "Is doing well")
        }
    }
}

extension PetColor {
    var swiftUI: Color { Color(.sRGB, red: r, green: g, blue: b) }
    init(_ c: Color) {
        let n = NSColor(c).usingColorSpace(.sRGB) ?? .gray
        self.init(r: n.redComponent, g: n.greenComponent, b: n.blueComponent)
    }
}
