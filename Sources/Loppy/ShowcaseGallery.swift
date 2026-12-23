import AppKit
import PetArt
import PetCore

/// Tiles with the animals, their poses and builds.
extension Showcase {
    /// A tile with an animal on a soft floor and one or two lines below it.
    private static func tile(_ p: Picture, _ r: CGRect, _ title: String, _ subtitle: String? = nil, tint: (UInt32, UInt32), draw: (CGPoint) -> Void) {
        let path = Picture.rounded(r, 24)
        p.gradient(path, [p.color(tint.0, tint.1, p.dark ? 0.34 : 0.55), p.color(tint.0, tint.1, p.dark ? 0.16 : 0.24)])
        p.c.addPath(Picture.rounded(r.insetBy(dx: 0.5, dy: 0.5), 23.5)); p.c.setStrokeColor(p.color(0x000000, 0xFFFFFF, p.dark ? 0.1 : 0.05)); p.c.setLineWidth(1); p.c.strokePath()
        let floor = r.minY + (subtitle == nil ? 50 : 70)
        draw(CGPoint(x: r.midX, y: floor))
        p.text(title, at: CGPoint(x: r.midX, y: r.minY + (subtitle == nil ? 19 : 38)), size: 19, weight: .semibold, color: p.color(0x1D1D1F, 0xF5F5F7))
        if let subtitle { p.text(subtitle, at: CGPoint(x: r.midX, y: r.minY + 16), size: 15.5, color: p.color(0x6E6E73, 0xA1A1A6)) }
    }

    private static let sky: (UInt32, UInt32) = (0xBFE0F5, 0x4F7FA8), sand: (UInt32, UInt32) = (0xFFDDAE, 0xA87B4A), leaf: (UInt32, UInt32) = (0xC4E6C3, 0x4F8F68)

    struct Cell { let title: String, subtitle: String, look: PetAppearance, height: CGFloat }
    struct Row { let tint: (UInt32, UInt32); let cells: [Cell] }

    /// Five in a row: rabbits, cats, dogs. Heights are the suggested sizes in points.
    static var gallery: [Row] {
        func kinds(_ list: [(BodyKind, String, String)]) -> [Cell] {
            list.map { Cell(title: $0.1, subtitle: $0.2, look: kind($0.0), height: CGFloat($0.0.traits.height)) }
        }
        func rabbit(_ title: String, _ subtitle: String, _ look: PetAppearance) -> Cell { Cell(title: title, subtitle: subtitle, look: look, height: 76) }
        return [
            Row(tint: sand, cells: [rabbit("Floppy ears", "like a lop", pepa), rabbit("Two-tone", "like a Dutch", Samples.dutch),
                                    rabbit("One color", "like a wild rabbit", Samples.agouti), rabbit("Dark points", "like a Himalayan", Samples.himalayan),
                                    rabbit("Long fur", "like an angora", Samples.angora)]),
            Row(tint: leaf, cells: kinds([(.catUsual, "Usual", "like most cats"), (.catSlender, "Slender", "like a Siamese"), (.catFlatFaced, "Flat-faced", "like a Persian"),
                                          (.catShortLegged, "Short-legged", "like a munchkin")])
                + [Cell(title: "Black and white", subtitle: "like a tuxedo", look: tuxedo, height: 72)]),
            Row(tint: sky, cells: kinds([(.dogMedium, "Medium", "like a beagle"), (.dogSmall, "Small", "like a chihuahua"), (.dogShortLegged, "Short-legged", "like a dachshund"),
                                         (.dogFlatFaced, "Flat-faced", "like a pug"), (.dogSlender, "Slender", "like a greyhound")])),
            Row(tint: sky, cells: kinds([(.dogShepherd, "Shepherd", "like a collie"), (.dogSpitz, "Spitz", "like a husky"), (.dogCurly, "Curly-haired", "like a poodle"),
                                         (.dogLarge, "Large", "like a Saint Bernard")])
                + [Cell(title: "Yours", subtitle: "mixed as you like", look: sheepdog, height: 88)]),
        ]
    }

    /// Real proportions, squeezed a little so that the small ones stay visible.
    static func portrait(_ p: Picture, _ cell: Cell, at foot: CGPoint) {
        let height = 112 * pow(cell.height / 76, 0.55), b = PetShape.body(cell.look), unit = height / PetShape.height(cell.look.species)
        let tail: CGFloat = cell.look.species == .rabbit ? 0 : 10
        p.pet(cell.look, at: CGPoint(x: foot.x - (b.midX - tail) * unit, y: foot.y), height: height)
    }

    static func animals(dark: Bool) -> CGImage? {
        let rows = gallery
        let w: CGFloat = 264, h: CGFloat = 226, gap: CGFloat = 20
        guard let p = Picture(5 * (w + gap) - gap, 4 * (h + gap) - gap, dark: dark) else { return nil }
        for (j, row) in rows.enumerated() { for (i, cell) in row.cells.enumerated() {
            let r = CGRect(x: CGFloat(i) * (w + gap), y: p.size.height - CGFloat(j + 1) * (h + gap) + gap, width: w, height: h)
            tile(p, r, cell.title, cell.subtitle, tint: row.tint) { portrait(p, cell, at: $0) }
        } }
        return p.c.makeImage()
    }

    /// A rabbit at its bowl, which stands as far from the feet as on the desktop.
    static func meal(_ p: Picture, at foot: CGPoint) {
        let unit: CGFloat = 128 / 96
        p.pet(Samples.dutch, .eat, 0.5, at: foot, height: 128)
        guard let b = Prop.bowl(.food, unit: unit, scale: p.scale) else { return }
        p.c.draw(b.image, in: CGRect(x: foot.x + 40 * 96 / 72 * unit - b.size.width / 2, y: foot.y, width: b.size.width, height: b.size.height))
    }

    static func poses(dark: Bool) -> CGImage? {
        let w: CGFloat = 335, h: CGFloat = 236, gap: CGFloat = 20
        guard let p = Picture(4 * (w + gap) - gap, 2 * (h + gap) - gap, dark: dark) else { return nil }
        func walking(_ look: PetAppearance, _ height: CGFloat) -> CGImage? {
            PetFilm.walk(look, strides: 0.32, pixelHeight: Int(PetShape.canvas(look).height * height / PetShape.height(look.species) * p.scale))
        }
        let cells: [(String, (UInt32, UInt32), (CGPoint) -> Void)] = [
            ("Walks", sky, { let l = kind(.dogShepherd); p.pet(l, walking(l, 132), at: CGPoint(x: $0.x - 4, y: $0.y), height: 132) }),
            ("Hops", sand, {
                p.glow(CGPoint(x: $0.x, y: $0.y + 1), 60, 7, Picture.color(0x000000, dark ? 0.32 : 0.18))
                p.pet(pepa, .jump, 0.5, at: CGPoint(x: $0.x, y: $0.y + 34), height: 132, shadow: false)
            }),
            ("Sits", leaf, { p.pet(kind(.catSlender), .sit, at: CGPoint(x: $0.x, y: $0.y), height: 126) }),
            ("Lies down", sky, { p.pet(kind(.dogSpitz), .lie, at: CGPoint(x: $0.x - 4, y: $0.y), height: 132) }),
            ("Sleeps", leaf, { p.pet(kind(.catShortLegged), .sleep, at: CGPoint(x: $0.x + 24, y: $0.y), height: 116) }),
            ("Eats and drinks", sand, { meal(p, at: CGPoint(x: $0.x - 28, y: $0.y)) }),
            ("Likes being petted", sky, {
                p.pet(Samples.standard(.dog), .petted, 0.5, at: CGPoint(x: $0.x - 4, y: $0.y), height: 134)
            }),
            ("Stretches and plays", leaf, { p.pet(kind(.catUsual), .special, 0.35, at: CGPoint(x: $0.x, y: $0.y), height: 134) }),
        ]
        for (i, cell) in cells.enumerated() {
            let r = CGRect(x: CGFloat(i % 4) * (w + gap), y: i < 4 ? h + gap : 0, width: w, height: h)
            tile(p, r, cell.0, tint: cell.1, draw: cell.2)
        }
        return p.c.makeImage()
    }

    static func dressed(_ look: PetAppearance, _ outfit: Outfit) -> PetAppearance { var l = look; l.outfit = outfit; return l }

    /// A ball or a treat on the ground, `ahead` points in front of the feet; before the animal, so that its paws cover it.
    static func prop(_ p: Picture, _ picture: (image: CGImage, size: CGSize)?, at foot: CGPoint, ahead: CGFloat) {
        guard let b = picture else { return }
        p.glow(CGPoint(x: foot.x + ahead, y: foot.y + 1), b.size.width * 0.5, 4, Picture.color(0x000000, p.dark ? 0.4 : 0.24))
        p.c.draw(b.image, in: CGRect(x: foot.x + ahead - b.size.width / 2, y: foot.y, width: b.size.width, height: b.size.height))
    }

    /// What there is to do together, in tiles of the README and on the website: the name, the tint, the drawing on a given floor.
    static var together: [(name: String, title: String, tint: (UInt32, UInt32), draw: (Picture, CGPoint) -> Void)] {
        func ball(_ p: Picture) -> (image: CGImage, size: CGSize)? { Prop.ball(unit: 1.3, scale: p.scale) }
        return [
            ("ball", "Plays ball", sky, { p, f in
                prop(p, ball(p), at: f, ahead: 104)
                p.pet(dressed(kind(.dogMedium), Outfit(neck: .collar)), .special, 0.35, at: CGPoint(x: f.x - 26, y: f.y), height: 132)
            }),
            ("hunt", "Hunts the ball", leaf, { p, f in
                prop(p, ball(p), at: f, ahead: 112)
                p.pet(kind(.catUsual), .stalk, 0.5, at: CGPoint(x: f.x - 18, y: f.y), height: 128)
            }),
            ("treat", "Gets a treat", sand, { p, f in
                p.pet(pepa, .sit, at: CGPoint(x: f.x - 34, y: f.y), height: 128)
                prop(p, Prop.snack(.rabbit, unit: 1.5, scale: p.scale), at: f, ahead: 62)
            }),
            ("meet", "Makes friends", sky, { p, f in
                p.pet(kind(.dogFlatFaced), .sniff, 0.5, at: CGPoint(x: f.x - 62, y: f.y), height: 108)
                p.pet(Samples.dutch, .sniff, 0.5, at: CGPoint(x: f.x + 72, y: f.y), height: 96, right: false)
            }),
            ("santa", "Santa hat in December", leaf, { p, f in p.pet(dressed(tuxedo, Outfit(hat: .santa)), .sit, at: f, height: 122) }),
            ("scarf", "Scarf and beanie", sky, { p, f in
                p.pet(dressed(kind(.dogSpitz), Outfit(neck: .scarf, hat: .beanie)), at: CGPoint(x: f.x - 6, y: f.y), height: 122)
            }),
            ("party", "Party hat", sand, { p, f in p.pet(dressed(pepa, Outfit(hat: .party, hatColor: Outfit.blue)), at: CGPoint(x: f.x - 4, y: f.y), height: 122) }),
            ("flop", "Flops down", leaf, { p, f in p.pet(Samples.agouti, .lounge, at: f, height: 128) }),
        ]
    }

    static func play(dark: Bool) -> CGImage? {
        let w: CGFloat = 335, h: CGFloat = 236, gap: CGFloat = 20
        guard let p = Picture(4 * (w + gap) - gap, 2 * (h + gap) - gap, dark: dark) else { return nil }
        for (i, cell) in together.enumerated() {
            tile(p, CGRect(x: CGFloat(i % 4) * (w + gap), y: i < 4 ? h + gap : 0, width: w, height: h), cell.title, tint: cell.tint) { cell.draw(p, $0) }
        }
        return p.c.makeImage()
    }

    static func builds(dark: Bool) -> CGImage? {
        let w: CGFloat = 335, h: CGFloat = 206, gap: CGFloat = 20
        guard let p = Picture(4 * (w + gap) - gap, h, dark: dark) else { return nil }
        for (i, b) in Build.allCases.enumerated() {
            var look = kind(.catUsual); look.build = b
            tile(p, CGRect(x: CGFloat(i) * (w + gap), y: 0, width: w, height: h), ["Slim", "Medium", "Chubby", "Round"][i], tint: leaf) { p.pet(look, at: CGPoint(x: $0.x + 6, y: $0.y), height: 122) }
        }
        return p.c.makeImage()
    }
}
