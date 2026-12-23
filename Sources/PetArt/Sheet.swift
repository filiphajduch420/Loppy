import CoreGraphics
import PetCore

/// The pictures used to judge the drawing.
public enum PoseSheet {
    public static func portraits(_ looks: [PetAppearance], unit: CGFloat = 3.6) -> CGImage? {
        guard let box = looks.first?.species.rig.canvas else { return nil }
        let w = box.width * 0.86 * unit, h = 118 * unit
        guard let c = PetRenderer.context(Int(w * CGFloat(looks.count)), Int(h)) else { return nil }
        c.setFillColor(PetColor(0xDDE6EE).cg); c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height))
        for (i, l) in looks.enumerated() {
            c.saveGState(); c.translateBy(x: (CGFloat(i) + 0.5) * w - box.midX * unit, y: 10 * unit)
            PetRenderer.draw(l, RigPose(), in: c, unit: unit); c.restoreGState()
        }
        return c.makeImage()
    }

    /// Moments of a hop or jump, resting poses, and the actions.
    public static let columns: [(PetPose, Double)] = [
        (.idle, 0), (.jump, 0.14), (.jump, 0.27), (.jump, 0.5), (.jump, 0.72), (.jump, 0.86),
        (.sit, 0), (.lie, 0), (.sleep, 0), (.petted, 0.5), (.held, 0), (.eat, 0.5), (.weak, 0), (.special, 0.3), (.special, 0.5),
        (.special, 0.75), (.dead, 0),
    ]

    /// Rows are coats, once on a light and once on a dark background. The last columns are a walk (rabbit: creeping).
    public static func render(_ looks: [PetAppearance], unit: CGFloat = 0.9) -> CGImage? {
        guard let species = looks.first?.species else { return nil }
        let rig = species.rig, box = rig.canvas, w = box.width * unit, h = box.height * unit
        let steady = Movement(species, .walk, from: RigPose(), duration: 3, walk: (rig.gait.start, 3))
        let poses = columns.map { ($0.0, rig.pose($0.0, at: $0.1)) } + (0..<6).map { (.walk, steady.joints(at: 1.5 + Double($0) / 6)) }
        let rows = looks.count * 2
        guard let c = PetRenderer.context(Int(w * CGFloat(poses.count)), Int(h * CGFloat(rows))) else { return nil }
        for r in 0..<rows {
            let y = CGFloat(rows - 1 - r) * h
            c.setFillColor(PetColor(r % 2 == 0 ? 0xDDE6EE : 0x1C1E26).cg)
            c.fill(CGRect(x: 0, y: y, width: CGFloat(c.width), height: h))
            for (i, p) in poses.enumerated() {
                c.saveGState()
                c.translateBy(x: CGFloat(i) * w - box.minX * unit, y: y - box.minY * unit)
                PetRenderer.draw(looks[r / 2], p.1, in: c, unit: unit, opacity: p.0 == .dead ? PetRenderer.deadOpacity : 1)
                c.restoreGState()
            }
        }
        return c.makeImage()
    }

    /// Every ready-made body at its suggested size, then every build of the usual ones; on light, then on dark.
    public static func kinds(unit: CGFloat = 2.6) -> CGImage? {
        let kinds = [Species.dog, .cat].map { s in Samples.kinds(s).map { ($0.1, $0.0.traits.height) } }
        let builds = Species.allCases.reversed().flatMap { s in Build.allCases.map { b in
            var l = Samples.standard(s); l.build = b
            return (l, 72.0)
        } }
        // Points of width and height per animal.
        let rows: [(cell: Double, high: Double, looks: [(PetAppearance, Double)])] =
            [(150, 124, Array(kinds[0].prefix(5))), (150, 124, Array(kinds[0].dropFirst(5))), (150, 90, kinds[1])]
            + stride(from: 0, to: builds.count, by: 4).map { (150, 90, Array(builds[$0..<($0 + 4)])) }
        let wide = 750 * unit, high = rows.reduce(0) { $0 + $1.high } * unit
        guard let c = PetRenderer.context(Int(wide), Int(high * 2)) else { return nil }
        for (dark, bottom) in [(false, high), (true, 0)] {
            c.setFillColor(PetColor(dark ? 0x1C1E26 : 0xDDE6EE).cg); c.fill(CGRect(x: 0, y: bottom, width: wide, height: high))
            var top = bottom + high
            for r in rows {
                top -= r.high * unit
                for (i, l) in r.looks.enumerated() {
                    c.saveGState()
                    let u = l.1 / PetShape.height(l.0.species) * unit
                    c.translateBy(x: (Double(i) + 0.5) * wide / Double(r.looks.count) - l.0.rig.body.midX * u + 6 * unit, y: top + 6 * unit)
                    PetRenderer.draw(l.0, RigPose(), in: c, unit: u); c.restoreGState()
                }
            }
        }
        return c.makeImage()
    }
}
