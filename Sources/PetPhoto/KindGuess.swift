import Foundation
import PetCore

/// Which ready-made body the photos call for. Only a proposal, the owner knows better.
public struct KindGuess: Equatable, Sendable {
    /// The usual body of the species when the photos do not say clearly; nil for rabbits, which have only one.
    public var kind: BodyKind?
    /// False when `kind` is just the usual body.
    public var isSure = false
    /// How much the photos speak for `kind`, 0 to 1; 0 when it is just the usual body.
    public var confidence = 0.0
    /// "Looks like a dachshund": one of `PhotoAnalyzer.breeds`, only when `isSure`.
    public var breed: String?
    /// Points; a suggestion for the size setting. nil when `kind` is.
    public var height: Double?
    /// Set when the photos clearly show another species than the chosen one, so that the interface can ask.
    public var otherSpecies: Species?
}

extension PhotoAnalyzer {
    /// The labels of Vision that tell bodies apart. Left out on purpose: dog, canine, hound, terrier and sheepdog, which
    /// are given to dogs of any shape. There are no breeds of cats or rabbits among its labels.
    private static let kinds: [String: BodyKind] = [
        "basset": .dogShortLegged, "corgi": .dogShortLegged, "dachshund": .dogShortLegged,
        "basenji": .dogSmall, "chihuahua": .dogSmall, "jack_russell_terrier": .dogSmall,
        "bulldog": .dogFlatFaced, "pug": .dogFlatFaced,
        "dalmatian": .dogSlender, "doberman": .dogSlender, "greyhound": .dogSlender, "irish_wolfhound": .dogSlender,
        "vizsla": .dogSlender, "weimaraner": .dogSlender,
        "australian_shepherd": .dogShepherd, "collie": .dogShepherd, "german_shepherd": .dogShepherd,
        "husky": .dogSpitz, "malamute": .dogSpitz, "pomeranian": .dogSpitz,
        "bichon": .dogCurly, "poodle": .dogCurly,
        "mastiff": .dogLarge, "newfoundland": .dogLarge, "retriever": .dogLarge, "rottweiler": .dogLarge, "saint_bernard": .dogLarge,
        "beagle": .dogMedium, "schnauzer": .dogMedium, "setter": .dogMedium, "spaniel": .dogMedium,
    ]
    /// Every value `KindGuess.breed` can have, for translations.
    public static let breeds = kinds.keys.sorted()

    /// Breeds far from the usual height of their kind.
    private static let heights: [String: Double] = ["pomeranian": 52, "irish_wolfhound": 112]

    /// Puts the labels of all photos together. Without clear evidence it stays with the usual body of the species.
    public static func kind(_ species: Species, from readings: [PhotoReading]) -> KindGuess {
        kind(species, labels: readings.map(\.labels))
    }

    static func kind(_ species: Species, labels photos: [[String: Double]]) -> KindGuess {
        var out = KindGuess(kind: BodyKind.all(species).first)
        out.height = out.kind?.traits.height
        out.otherSpecies = other(than: species, photos)
        guard species == .dog else { return out }

        // A photo that hardly shows a dog says little about which one it is.
        let seen = photos.map { labels in (labels: labels, weight: share(.dog, labels)) }, total = seen.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return out }
        var breeds: [String: Double] = [:], kinds: [BodyKind: Double] = [:]
        for (breed, kind) in self.kinds {
            let c = seen.reduce(0) { $0 + $1.weight * valid($1.labels[breed]) } / total
            breeds[breed] = c; kinds[kind, default: 0] += c
        }
        // Several breeds of one kind support each other: corgi or dachshund, the legs are short.
        let best = kinds.sorted { ($0.value, $1.key.rawValue) > ($1.value, $0.key.rawValue) }
        guard best[0].value >= 0.35, best[0].value >= best[1].value * 2 else { return out }
        out.kind = best[0].key; out.isSure = true; out.confidence = min(1, best[0].value)
        out.breed = breeds.filter { self.kinds[$0.key] == out.kind }.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
        out.height = out.breed.flatMap { heights[$0] } ?? out.kind?.traits.height
        return out
    }

    /// Another species has to be clear in the photos together, and none of them may show the chosen one.
    private static func other(than chosen: Species, _ photos: [[String: Double]]) -> Species? {
        // As above, a photo where none of the three is recognised has no say.
        let weights = photos.map { p in Species.allCases.map { share($0, p) }.max() ?? 0 }, total = weights.reduce(0, +)
        guard total > 0 else { return nil }
        func mean(_ s: Species) -> Double { zip(photos, weights).reduce(0) { $0 + $1.1 * share(s, $1.0) } / total }
        guard let best = Species.allCases.filter({ $0 != chosen }).max(by: { mean($0) < mean($1) }),
              mean(best) >= 0.6, mean(best) >= mean(chosen) * 3,
              !photos.contains(where: { share(chosen, $0) >= 0.3 && share(chosen, $0) > share(best, $0) }) else { return nil }
        return best
    }

    private static func share(_ s: Species, _ labels: [String: Double]) -> Double {
        let names: [String] = switch s {
        case .cat: ["cat", "adult_cat", "kitten"]
        case .dog: ["dog"] + breeds
        case .rabbit: ["rabbit"]
        }
        return names.map { valid(labels[$0]) }.max() ?? 0
    }

    private static func valid(_ c: Double?) -> Double { c.map { $0.isFinite ? min(1, max(0, $0)) : 0 } ?? 0 }
}
