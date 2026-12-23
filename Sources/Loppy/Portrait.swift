import PetArt
import PetCore
import SwiftUI

/// Draws the animal off the main thread, one picture at a time; pictures nobody waits for any more are skipped.
actor Portraits {
    static let shared = Portraits()
    struct Key: Hashable { let look: PetAppearance; let pose: PetPose; let pixels: Int }
    private var cache: [Key: CGImage] = [:]
    private struct Frame: Hashable { let species: Species; let shape: BodyShape; let pose: PetPose; let hat: Outfit.Hat }
    private var frames: [Frame: CGRect] = [:]

    func image(_ k: Key) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        if let i = cache[k] { return i }
        guard let i = draw(k) else { return nil }
        // The large one changes all the time and is on screen anyway.
        guard k.pixels <= 200 else { return i }
        if cache.count >= 60 { cache.removeAll() }
        cache[k] = i
        return i
    }

    private func draw(_ k: Key) -> CGImage? {
        let f = frame(k.look, k.pose), c = PetShape.canvas(k.look), u = Double(k.pixels) / f.height
        guard let img = PetRenderer.image(k.look, pose: k.pose, pixelHeight: Int((c.height * u).rounded())) else { return nil }
        let s = Double(img.height) / c.height
        let whole = CGRect(x: 0, y: 0, width: img.width, height: img.height)
        return img.cropping(to: CGRect(x: (f.minX - c.minX) * s, y: (c.maxY - f.maxY) * s, width: f.width * s, height: f.height * s).intersection(whole))
    }

    /// The canvas has room for jumps. This is the part that the animal fills, in rig units, the same for every ear
    /// style, fur and build, so that the picture keeps its scale while the look is being tuned.
    private func frame(_ look: PetAppearance, _ pose: PetPose) -> CGRect {
        let key = Frame(species: look.species, shape: look.shape, pose: pose, hat: look.outfit.hat)
        if let f = frames[key] { return f }
        var all = CGRect.null
        for ears in EarStyle.allCases { for fur in [FurLength.long, .curly] {
            var l = look; l.ears = ears; l.build = .round; l.fur = fur
            let c = PetShape.canvas(l), k = c.height / 200          // canvases differ between looks
            if let img = PetRenderer.image(l, pose: pose, pixelHeight: 200), let r = Self.filled(img) {
                all = all.union(CGRect(x: c.minX + r.minX * k, y: c.maxY - r.maxY * k, width: r.width * k, height: r.height * k))
            }
        } }
        let f = all.isNull ? PetShape.canvas(look) : all
        frames[key] = f
        return f
    }

    /// The smallest box around everything that is not transparent, in pixels.
    private static func filled(_ img: CGImage) -> CGRect? {
        let w = img.width, h = img.height
        var alpha = [UInt8](repeating: 0, count: w * h)
        let ok = alpha.withUnsafeMutableBytes { p -> Bool in
            guard let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        var x0 = w, x1 = -1, y0 = h, y1 = -1
        for y in 0..<h { for x in 0..<w where ok && alpha[y * w + x] > 8 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
        return x1 < 0 ? nil : CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1).insetBy(dx: -1, dy: -1)
            .intersection(CGRect(x: 0, y: 0, width: w, height: h))
    }
}

/// The animal, `height` points tall.
struct Portrait: View {
    let look: PetAppearance
    var pose = PetPose.idle
    var height: CGFloat
    @State private var image: CGImage?

    var body: some View {
        let key = Portraits.Key(look: look, pose: pose, pixels: Int(height * 2))
        ZStack {
            Color.clear
            if let image { Image(decorative: image, scale: 2).resizable().scaledToFit() }
        }
        .frame(height: height)
        .task(id: key) { if let i = await Portraits.shared.image(key) { image = i } }
        .accessibilityHidden(true)
    }
}

/// The animal on a piece of desktop, as it will look there.
struct PetStage: View {
    let look: PetAppearance
    var height = SavedPet.defaultHeight
    var tag: String?
    var showsDock = false
    @Environment(\.colorScheme) private var scheme

    /// How much of the picture stays empty above hanging ears.
    private var lower: CGFloat {
        var tall = look; tall.ears = .upright
        return max(0, 1 - PetShape.body(look).height / max(1, PetShape.body(tall).height))
    }

    /// Bigger and smaller, but less than on the desktop, so that a small animal can still be seen well.
    private var drawn: CGFloat { (showsDock ? 150 : 230) * (0.62 + 0.38 * (height - 48) / 72) }

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: scheme == .dark ? [Color(red: 0.13, green: 0.17, blue: 0.27), Color(red: 0.25, green: 0.28, blue: 0.38)]
                               : [Color(red: 0.70, green: 0.82, blue: 0.93), Color(red: 0.89, green: 0.93, blue: 0.91)],
                           startPoint: .top, endPoint: .bottom)
            VStack(spacing: 0) {
                if let tag, !tag.isEmpty {
                    Text(tag).font(.system(.callout, design: .rounded, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                        .padding(.horizontal, 10).padding(.vertical, 3).background(.black.opacity(0.55), in: .capsule)
                        .padding(.horizontal, 20).padding(.bottom, 8)
                        .offset(y: drawn * lower)
                }
                Portrait(look: look, height: drawn)
                    .background(alignment: .bottom) {
                        Ellipse().fill(.black.opacity(0.16)).frame(width: drawn * 0.82, height: 14).blur(radius: 5).offset(y: 3)
                    }
                if showsDock { dock } else { Color.clear.frame(height: 26) }
            }
        }
        .clipShape(.rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.08)) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of your pet")
        .accessibilityAddTraits(.isImage)
    }

    private var dock: some View {
        HStack(spacing: 8) {
            ForEach([Color.blue, .green, .orange, .purple, .pink], id: \.self) {
                RoundedRectangle(cornerRadius: 9).fill($0.gradient).frame(width: 36, height: 36)
            }
        }
        .padding(8).background(.white.opacity(scheme == .dark ? 0.22 : 0.5), in: .rect(cornerRadius: 16)).padding(.bottom, 12)
    }
}

/// Tiles of which one is chosen, by mouse, by Tab and the arrow keys, or with VoiceOver.
struct TilePicker<Value: Hashable, Tile: View>: View {
    let label: LocalizedStringKey
    let values: [Value]
    @Binding var selection: Value?
    var minWidth: CGFloat
    var spacing: CGFloat = 8
    @ViewBuilder let tile: (Value) -> Tile
    @FocusState private var focused: Bool

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minWidth), spacing: spacing)], spacing: spacing) {
            ForEach(values, id: \.self) { v in
                let on = selection == v
                Button { selection = v } label: {
                    tile(v)
                        .frame(maxWidth: .infinity)
                        .background(on ? AnyShapeStyle(.tint.opacity(0.12)) : AnyShapeStyle(.quaternary.opacity(0.5)), in: .rect(cornerRadius: 12))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: focused ? 3 : 2)
                        }
                        .contentShape(.rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .focusable(true, interactions: .edit).focusEffectDisabled().focused($focused)
        .onMoveCommand { d in
            guard !values.isEmpty else { return }
            let i = selection.flatMap(values.firstIndex) ?? 0
            selection = values[min(values.count - 1, max(0, i + (d == .left || d == .up ? -1 : 1)))]
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}
