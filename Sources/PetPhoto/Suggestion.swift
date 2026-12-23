import Foundation
import PetCore

extension PhotoAnalyzer {
    /// The weighted mean without outliers: a point placed next to the animal's nose or in deep shadow in one
    /// photo must not tint the result when the other photos agree.
    static func merged(_ list: [(OKLab, Double)]) -> OKLab? {
        guard list.count >= 3 else { return OKLab.mean(list) }
        let s = list.sorted { $0.0.L < $1.0.L }, half = s.reduce(0) { $0 + $1.1 } / 2
        var sum = 0.0, median = s[0].0
        for (c, w) in s { sum += w; if sum >= half { median = c; break } }
        return OKLab.mean(list.filter { $0.0.distance(median) < 0.16 })
    }

    /// Puts the photos together into one appearance. Everything is a first proposal for the editor; when the photos
    /// leave doubt about a marking, the coat stays plain, because the separate colors already carry most of the likeness.
    public static func suggest(_ species: Species, from readings: [PhotoReading]) -> PetAppearance {
        var c: [CoatRegion: OKLab] = [:]
        for region in CoatRegion.allCases {
            c[region] = merged(readings.compactMap { $0.samples[region].map { ($0.color, $0.weight) } })
        }
        var back = c[.back] ?? c[.face] ?? c[.belly] ?? OKLab(PetColor(0xB08D6A))
        // The body comes from the breed when that is clear; ears seen in the photos win over those of the breed.
        let guess = kind(species, from: readings), body = guess.isSure ? guess.kind?.traits : nil
        var marks = marking(species, c, back: back, readings)
        if marks.pattern == .solid, guess.breed == "german_shepherd", let dark = shepherdsEnds(c, back: back) { marks = (.points, dark, nil) }
        if let base = marks.base { back = base }
        var face = c[.face] ?? back
        // On a coat with points an unseen end is as dark as the seen ones.
        let tip = marks.pattern == .points ? marks.color : nil
        // White in front includes the muzzle and the paws.
        let end = marks.pattern == .bicolor ? marks.color : tip
        let ears = c[.ears] ?? tip ?? back, muzzle = c[.muzzle] ?? end ?? face, paws = c[.paws] ?? end ?? back
        if marks.pattern == .points {
            // On such coats the head fades from the body's color into the dark mask around the nose.
            let fade = OKLab.mean([(back, 0.55), (marks.color, 0.45)]) ?? face
            face = OKLab.mean([(fade, 0.5), (face, 0.5)]) ?? face
        }

        // Agouti: the wild coat. Its underside and the tail's are pale, but photos rarely show them.
        let wild = species == .rabbit && marks.pattern == .solid && back.L > 0.4 && back.L < 0.8 && back.chroma > 0.045
        let pale = OKLab.mean([(back, 0.45), (OKLab(PetColor(0xFBF4EA)), 0.55)]) ?? back
        // The underside lies in the animal's own shadow. Fur there is hardly ever darker than on the back.
        var belly = c[.belly] ?? (marks.pattern == .bicolor ? marks.color : wild ? pale : back)
        if belly.L < back.L { belly = OKLab(L: back.L, a: (belly.a + back.a) / 2, b: (belly.b + back.b) / 2) }
        let tail = c[.tail] ?? (wild ? pale : back)

        // The inside of an ear is skin: pink on light animals, muted on dark ones.
        let pink = OKLab(PetColor(0xE0A09C))
        let inner = OKLab.mean([(pink, species == .dog ? 0.4 : 0.6), (ears, species == .dog ? 0.6 : 0.4)]) ?? pink

        return PetAppearance(species: species, colors: [
            .back: back.color, .belly: belly.color, .face: face.color, .muzzle: muzzle.color, .ears: ears.color,
            .innerEars: inner.color, .paws: paws.color, .tail: tail.color,
            .eyes: c[.eyes]?.color ?? eyes(species, marks.pattern),
            .nose: nose(species, muzzle: muzzle, back: back).color,
        ], pattern: marks.pattern, patternColor: (marks.pattern == .solid ? belly : marks.color).color,
           ears: earStyle(species, readings, unseen: body?.ears), fur: body?.fur ?? .short, build: body?.build ?? .normal,
           shape: body?.shape ?? BodyShape(), patternSeed: 7)
    }

    // MARK: Markings

    /// The dark ends of a German shepherd have the hue of its coat in the shade, so without a pose the colors alone don't
    /// tell. The breed does – unless the coat is not tan, or an end was seen that is not dark.
    private static func shepherdsEnds(_ c: [CoatRegion: OKLab], back: OKLab) -> OKLab? {
        guard back.L > 0.5, back.L < 0.85, back.chroma > 0.04 else { return nil }
        let seen = [c[.ears], c[.muzzle], c[.paws]].compactMap { $0 }
        guard seen.allSatisfy({ back.L - $0.L > 0.15 }) else { return nil }
        return OKLab.mean(seen.map { ($0, 1) }) ?? OKLab(PetColor(0x3B2F2B))
    }

    private static func marking(_ species: Species, _ c: [CoatRegion: OKLab], back: OKLab, _ readings: [PhotoReading])
        -> (pattern: CoatPattern, color: OKLab, base: OKLab?) {
        // Points: ears, muzzle and paws share one color that is clearly darker than the body. Dogs have dark
        // masks and dark ears without dark paws, so there all three must have been seen.
        let tips = [c[.ears], c[.muzzle], c[.paws]].compactMap { $0 }
        if tips.count >= (species == .dog ? 3 : 2), tips.allSatisfy({ back.L - $0.L > 0.1 }),
           let m = OKLab.mean(tips.map { ($0, 1) }),
           // Paws often stand in the shade, so far darker ends need not match each other that well.
           tips.allSatisfy({ $0.distance(m) < (tips.allSatisfy { back.L - $0.L > 0.2 } ? 0.17 : 0.12) }) {
            return (.points, m, nil)
        }

        // Photos that show enough of the body to say anything about it; at least half of them must agree.
        let bodies = readings.filter { ($0.samples[.back]?.weight ?? 0) > 0.4 && $0.marks != nil }
        func agreed<T>(_ votes: [T]) -> [T]? { votes.isEmpty || votes.count * 2 < bodies.count ? nil : votes }

        // Stripes: mostly cats. Brindle dogs have them too, but so has a wavy coat; striped rabbits do not exist.
        if species != .rabbit, let s = agreed(bodies.compactMap { r in
            r.marks?.stripes.flatMap { stripesCount($0, species, on: back) ? $0 : nil }
        }), let light = merged(s.map { ($0.light, 1) }), let dark = merged(s.map { ($0.dark, 1) }) {
            return (.tabby, dark, light)
        }

        // White chest, muzzle and paws on a darker coat.
        let low = [c[.belly], c[.muzzle], c[.paws]].compactMap { $0 }
        let whole = agreed(bodies.compactMap { r in r.marks?.whole.flatMap { $0.isCredible ? $0 : nil } })
        let coat = (whole ?? agreed(bodies.compactMap { $0.marks?.split })).flatMap { merged($0.map { ($0.dark, 1) }) } ?? back
        let light = low.filter { $0.L - coat.L > 0.18 && $0.L > 0.55 }

        // Patches: two coats on the body itself, not just a pale underside or a shadow below. One large patch is enough
        // when it lies on the back of an animal that is otherwise mostly light.
        let spotted = agreed(bodies.filter { r in
            guard let s = r.marks?.split, !s.darkIsBelow else { return false }
            let saddle = s.isCertain && s.darkAbove > 0.5 && (r.marks?.whole?.darkShare ?? 1) < 0.5 && !r.isHeadOn && light.count >= 2
            return saddle || (s.areas >= 2 && !s.lightIsBelow)
        }.compactMap { $0.marks?.split })

        if let m = OKLab.mean(light.map { ($0, 1) }), light.allSatisfy({ $0.distance(m) < 0.1 }),
           // White legs and dark ears are also found on a white animal with patches; there the back is white, too.
           [c[.ears], spotted == nil ? nil : back].compactMap({ $0 }).allSatisfy({ $0.distance(coat) < $0.distance(m) }) {
            // Tan ends are not a bib: the separate colors show them where they are. Many brown rabbits have a pale belly
            // and muzzle; only the Dutch one is white in front, paws included or at least not seen to be dark.
            let white = species == .rabbit ? m.chroma < 0.04 && m.L > 0.8 && (light.count == 3 || (light.count == 2 && c[.paws] == nil && whole != nil))
                : light.count >= 2 && m.chroma < 0.06 && m.L > 0.7
            // The whole white area gives a better white than its ends, which are often in the shade.
            let all = whole.flatMap { merged($0.map { ($0.light, 1) }) }.flatMap { $0.distance(m) < 0.12 ? $0 : nil }
            if white { return (.bicolor, all ?? m, coat) }
            if light.count >= 2, whole != nil { return (.solid, back, coat) }
        }

        if let s = spotted, let light = merged(s.map { ($0.light, 1) }), let dark = merged(s.map { ($0.dark, 1) }) {
            let mostlyDark = s.reduce(0) { $0 + $1.darkShare } / Double(s.count) > 0.6
            return mostlyDark ? (.patches, light, dark) : (.patches, dark, light)
        }
        return (.solid, back, nil)
    }

    /// Nearly everywhere on the visible body. Hair, whiskers and the rims of dark ears leave long marks as well, on up to
    /// 60 % of a close-up.
    static func stripesCount(_ s: CoatMarks.Stripes, _ species: Species, on back: OKLab) -> Bool {
        // Orange cats are never without stripes, only faint ones; the gene that hides them does not work on red fur.
        let orange = species == .cat && back.chroma > 0.09 && back.L > 0.5
        if orange { return s.cover > 0.2 && s.count >= 4 && s.contrast > 0.02 }
        return s.cover > 0.7 && s.count >= 4 && s.contrast > (species == .cat ? 0.028 : 0.045) && s.light.L - s.dark.L > 0.06 && s.light.L > 0.35
    }

    // MARK: Details that photos seldom show

    private static func eyes(_ species: Species, _ pattern: CoatPattern) -> PetColor {
        switch species {
        case .cat: pattern == .points ? PetColor(0x5E93C9) : PetColor(0xB5A23C)    // color-point cats always have blue eyes
        case .dog, .rabbit: PetColor(0x5A3A24)
        }
    }

    private static func nose(_ species: Species, muzzle: OKLab, back: OKLab) -> OKLab {
        if species == .dog {
            // Black, except on chocolate dogs.
            let liver = back.L > 0.28 && back.L < 0.48 && back.chroma > 0.04 && back.a > 0
            return OKLab(PetColor(liver ? 0x6A4437 : 0x2B2628))
        }
        return muzzle.L > 0.62 ? OKLab(PetColor(0xE08E8E)) : OKLab(L: max(0.16, muzzle.L * 0.62), a: muzzle.a + 0.012, b: muzzle.b + 0.004)
    }

    private static func earStyle(_ species: Species, _ readings: [PhotoReading], unseen: EarStyle?) -> EarStyle {
        let votes = readings.compactMap(\.ears), floppy = votes.filter { $0 == .floppy }.count
        switch species {
        case .rabbit: return floppy * 2 > votes.count ? .floppy : .upright
        // Folded ears are rare on cats, a cat seen from above is not.
        case .cat: return floppy >= 2 && floppy == votes.count ? .floppy : .upright
        case .dog: return votes.isEmpty ? unseen ?? .floppy : floppy * 2 > votes.count ? .floppy : .upright
        }
    }

    /// A second color that shows on this coat, for a pattern the photos did not give: white for a two-tone coat,
    /// otherwise a darker shade of the coat, or a lighter one when it is nearly black.
    public static func secondColor(for pattern: CoatPattern, on back: PetColor) -> PetColor {
        var o = OKLab(back)
        if pattern == .bicolor, o.L < 0.8 { return PetColor(0xF4F0EA) }
        o.L += o.L > 0.42 ? -0.24 : 0.2
        return o.color
    }

    // MARK: White balance

    /// The coat as if photographed in warmer (up to 1) or cooler (down to -1) light. Always start from the original
    /// appearance: very light colors run into the limit of the screen, so two shifts do not add up.
    public static func adjusted(_ look: PetAppearance, temperature: Double) -> PetAppearance {
        guard temperature != 0, temperature.isFinite else { return look }
        func shift(_ c: PetColor) -> PetColor { adjusted(c, temperature: temperature) }
        var out = look
        for (r, c) in look.colors where r != .eyes { out.colors[r] = shift(c) }
        out.patternColor = shift(look.patternColor)
        return out
    }

    /// One color of the coat. The opposite temperature takes it back, except for colors at the limit of the screen.
    public static func adjusted(_ c: PetColor, temperature: Double) -> PetColor {
        guard temperature != 0, temperature.isFinite else { return c }
        let t = min(1, max(-1, temperature))
        // Light tints bright fur more than dark fur. The eyes are not fur and keep their color.
        var o = OKLab(c)
        o.a += 0.012 * t * o.L; o.b += 0.055 * t * o.L
        return o.color
    }
}
