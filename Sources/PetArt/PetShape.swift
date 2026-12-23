import CoreGraphics
import PetCore

/// Measures of each species in rig units (feet at the origin). Everything outside PetArt goes through these.
public enum PetShape {
    /// Room for every pose of the species' usual body.
    public static func canvas(_ s: Species) -> CGRect { s.rig.canvas }
    /// Room for every pose of this very animal; its pictures are this large. A dachshund needs far more than a beagle.
    public static func canvas(_ look: PetAppearance) -> CGRect {
        var c = look.shape == BodyShape() && look.build != .round && look.fur != .curly ? look.species.rig.canvas : look.species.rig.wideCanvas
        if look.outfit.hat != .none { c.size.height += 14 }
        return c
    }
    /// The standing animal with upright ears. Every shape is drawn this high, so the size setting means the same for all.
    public static func height(_ s: Species) -> CGFloat { s.rig.height }
    /// What can be clicked while the animal rests.
    public static func body(_ look: PetAppearance) -> CGRect { look.rig.body }
}
