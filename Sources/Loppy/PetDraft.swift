import AppKit
import ImageIO
import PetArt
import PetCore
import PetPhoto
import SwiftUI

/// A look while it is being tuned: what the photos (or a sample) gave, how warm it is, and what the owner picked.
struct LookDraft: Equatable {
    private(set) var base: PetAppearance
    /// -1 cooler ... 1 warmer.
    var warmth = 0.0 { didSet { if warmth != oldValue { exact = [:] } } }
    /// Picked colors, shown exactly as picked until the temperature changes.
    private var exact: [CoatRegion: PetColor] = [:]
    /// Parts that had the body's color when the owner began to change it. They keep matching it.
    private var followers: Set<CoatRegion> = []
    private var lastBody = Date.distantPast
    /// The pattern with its color as the photos or the sample gave it.
    private var givenPattern: CoatPattern, givenColor: PetColor
    private var pickedSecond = false

    init(_ base: PetAppearance) { self.base = base; givenPattern = base.pattern; givenColor = base.patternColor }

    /// The given pattern keeps its own second color, others get one that shows, unless the owner picked one.
    mutating func choose(_ p: CoatPattern) {
        base.pattern = p
        guard !pickedSecond, p != .solid else { return }
        base.patternColor = p == givenPattern ? givenColor : PhotoAnalyzer.secondColor(for: p, on: base[.back])
    }

    mutating func pickSecond(_ c: PetColor) {
        base.patternColor = PhotoAnalyzer.adjusted(c, temperature: -warmth)
        pickedSecond = true
    }

    var look: PetAppearance {
        var l = PhotoAnalyzer.adjusted(base, temperature: warmth)
        for (r, c) in exact { l.colors[r] = c }
        return l
    }

    subscript<V>(_ k: WritableKeyPath<PetAppearance, V>) -> V {
        get { base[keyPath: k] }
        set { base[keyPath: k] = newValue }
    }

    mutating func pick(_ c: PetColor, for region: CoatRegion) {
        if region == .back {
            if Date().timeIntervalSince(lastBody) > 1.5 {
                followers = Set([.belly, .face, .muzzle, .ears, .paws, .tail].filter { base[$0] == base[.back] })
            }
            lastBody = Date()
        }
        for r in region == .back ? followers.union([.back]) : [region] {
            base.colors[r] = PhotoAnalyzer.adjusted(c, temperature: -warmth)
            exact[r] = c
        }
    }

    /// The photos changed: take the new suggestion, but keep what the owner changed by hand. `keepsBody`: the owner
    /// chose a type, so nothing about the body changes, not even what happens to match the old suggestion.
    mutating func rebase(from old: PetAppearance, to new: PetAppearance, keepsBody: Bool = false) {
        var n = new
        for r in CoatRegion.allCases {
            if base[r] != old[r] { n.colors[r] = base[r] } else { exact[r] = nil }
        }
        if base.pattern != old.pattern { n.pattern = base.pattern }
        if pickedSecond { n.patternColor = base.patternColor }
        if keepsBody || base.ears != old.ears { n.ears = base.ears }
        if keepsBody || base.fur != old.fur { n.fur = base.fur }
        if keepsBody || base.build != old.build { n.build = base.build }
        if keepsBody || base.shape.legs != old.shape.legs { n.shape.legs = base.shape.legs }
        if keepsBody || base.shape.muzzle != old.shape.muzzle { n.shape.muzzle = base.shape.muzzle }
        if keepsBody || base.shape.tail != old.shape.tail { n.shape.tail = base.shape.tail }
        n.patternSeed = base.patternSeed; n.outfit = base.outfit
        let own = base.pattern != old.pattern
        givenPattern = new.pattern; givenColor = new.patternColor
        base = n
        if own { choose(n.pattern) }
    }

    /// A ready-made body; the coat stays.
    mutating func take(_ k: BodyKind) { base.take(k) }

    /// Only the colors and the pattern, in place of all present ones.
    func taking(colorsOf s: PetAppearance) -> LookDraft {
        var n = base
        n.colors = s.colors; n.pattern = s.pattern; n.patternColor = s.patternColor
        return LookDraft(n)
    }
}

/// The dropped photos. They live only here, in memory, and are gone when the window closes.
@MainActor @Observable
final class PhotoTray {
    enum State { case reading, ready(PhotoReading), nothing, unreadable }
    enum Source: Sendable { case file(URL), data(Data) }
    struct Photo: Identifiable {
        let id = UUID()
        /// Where it came from. Dropped picture data is let go once it was read.
        var source: Source?
        /// A small copy. The photo itself is read again when it is opened.
        var picture: CGImage?
        var state = State.reading
        /// How many objects stand out, and whether the owner has looked at them.
        var objects = 0
        var isChecked = false
        /// The object the owner chose and the points the owner corrected.
        var box: CGRect?
        var points: [PhotoPoint]?
    }
    static let limit = 5
    nonisolated static let pictureSize = 1000

    private(set) var photos: [Photo] = []
    /// The photo in the sheet.
    var opened: PhotoEditor?
    /// Something was dropped that is only an address on the web. It is never opened: this app does not use the network.
    private(set) var refusedLink = false
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var worker: Task<Void, Never>?

    var readings: [PhotoReading] { photos.compactMap { if case .ready(let r) = $0.state { r } else { nil } } }
    var isBusy: Bool { photos.contains { if case .reading = $0.state { true } else { false } } }
    var isFull: Bool { photos.count >= Self.limit }
    var hasNothing: Bool { photos.contains { if case .nothing = $0.state { true } else { false } } }
    var hasUnreadable: Bool { photos.contains { if case .unreadable = $0.state { true } else { false } } }

    /// More than one object in a photo nobody has looked at yet.
    var hasChoice: Bool { photos.contains(where: Self.asks) }
    static func asks(_ p: Photo) -> Bool { p.objects > 1 && !p.isChecked }

    /// What to do about the photos, if anything.
    var help: LocalizedStringKey? {
        if refusedLink { return "This is only a link. Save the picture on your Mac first, then add it here." }
        if hasNothing { return "No animal was found in the marked photo. Click it to show where your pet is, or try another one." }
        if hasUnreadable { return "A marked file can't be opened as a photo. Try another one." }
        if hasChoice { return "There is more than one object in the marked photo. Click it to choose your pet." }
        return nil
    }

    func open(_ p: Photo) {
        switch p.state {
        case .ready, .nothing: opened = PhotoEditor(p, in: self)
        case .reading, .unreadable: break
        }
    }

    /// What the photo says after the owner's corrections. Nothing when it was removed meanwhile.
    func correct(_ id: UUID, box: CGRect?, points: [PhotoPoint]?, reading: PhotoReading) {
        guard let i = photos.firstIndex(where: { $0.id == id }) else { return }
        photos[i].box = box; photos[i].points = points; photos[i].state = .ready(reading)
        onChange?()
    }

    func check(_ id: UUID) { if let i = photos.firstIndex(where: { $0.id == id }) { photos[i].isChecked = true } }

    func restore(_ p: Photo) {
        guard let i = photos.firstIndex(where: { $0.id == p.id }) else { return }
        photos[i] = p
        onChange?()
    }

    func add(_ urls: [URL]) { add(urls.map { Source.file($0) }) }

    func add(_ sources: [Source]) {
        let own = sources.filter { if case .file(let u) = $0 { u.isFileURL } else { true } }
        refusedLink = own.count < sources.count
        photos += own.prefix(max(0, Self.limit - photos.count)).map { Photo(source: $0) }
        guard worker == nil else { return }
        worker = Task { await work(); worker = nil }
    }

    func remove(_ p: Photo) {
        photos.removeAll { $0.id == p.id }
        refusedLink = false
        onChange?()
    }

    func clear() { worker?.cancel(); worker = nil; opened = nil; photos = []; refusedLink = false }

    /// One after another: a 12 megapixel photo takes a good part of the memory budget.
    private func work() async {
        while !Task.isCancelled, let p = photos.first(where: { if case .reading = $0.state { true } else { false } }) {
            let source = p.source
            let (small, state, objects) = await Task.detached(priority: .userInitiated) { Self.read(source) }.value
            guard !Task.isCancelled else { return }
            guard let i = photos.firstIndex(where: { $0.id == p.id }) else { continue }     // removed meanwhile
            photos[i].picture = small
            photos[i].state = state
            photos[i].objects = objects
            if case .data = source { photos[i].source = nil }
            onChange?()
        }
    }

    /// Files on this Mac only: ImageIO would fetch a web address by itself.
    nonisolated static func open(_ s: Source) -> CGImage? {
        switch s {
        case .file(let url):
            guard url.isFileURL else { return nil }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return try? PhotoAnalyzer.load(url)
        case .data(let d):
            return CGImageSourceCreateWithData(d as CFData, nil).flatMap {
                CGImageSourceCreateThumbnailAtIndex($0, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: PhotoAnalyzer.maxPixels, kCGImageSourceShouldCacheImmediately: true,
                ] as CFDictionary)
            }
        }
    }

    nonisolated private static func read(_ s: Source?) -> (CGImage?, State, Int) {
        guard let img = s.flatMap(open), let small = small(img) else { return (nil, .unreadable, 0) }
        guard let scan = try? PhotoAnalyzer.scan(img) else { return (small, .nothing, 0) }
        return (small, .ready(scan.reading), scan.candidates.count)
    }

    nonisolated private static func small(_ img: CGImage) -> CGImage? {
        let k = min(1, Double(pictureSize) / Double(max(1, img.width, img.height)))
        let w = max(1, Int(Double(img.width) * k)), h = max(1, Int(Double(img.height) * k))
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return c.makeImage()
    }
}

/// Everything entered in the Add Pet window. Going back and forth between the steps changes none of it.
/// The Edit Pet window uses it for the look and the photos only.
@MainActor @Observable
final class PetDraft {
    var species: Species { didSet { if species != oldValue { startOver() } } }
    var look: LookDraft
    private(set) var height: Double
    /// The owner moved the slider, so another type does not change the size any more.
    @ObservationIgnored private var ownsHeight = false
    /// The owner chose a type, so a guess from the photos comes too late.
    @ObservationIgnored private var ownsType = false
    /// The owner changed something about the body, so another starting coat must not undo it.
    @ObservationIgnored private var ownsBody = false
    var name = ""
    var showsName = false
    var mode = LifeMode.immortal
    var celebrates = true
    /// When the animal that is being edited moved in.
    @ObservationIgnored private var since: Date?
    let photos = PhotoTray()
    /// An animal that already has its look: photos are only for comparison until `usePhotos()`.
    let isEditing: Bool
    /// What the look started from: a sample, or in Edit the animal itself.
    @ObservationIgnored private var sample: PetAppearance
    @ObservationIgnored private var suggested: PetAppearance
    @ObservationIgnored private var usesPhotos = false

    /// `height` of the animal that is being edited.
    init(_ look: PetAppearance, height: Double? = nil, celebrates: Bool = true, since: Date? = nil, isEditing: Bool = false) {
        self.isEditing = isEditing
        let usual = look.kind?.traits.height ?? SavedPet.defaultHeight
        self.height = height ?? usual
        ownsHeight = height != nil && height != usual && height != SavedPet.defaultHeight
        self.celebrates = celebrates; self.since = since
        sample = look
        species = look.species
        self.look = LookDraft(look)
        suggested = look
        photos.onChange = { [weak self] in self?.suggest() }
    }
    convenience init() { self.init(Samples.standard(.cat)) }

    /// On the desktop today.
    var shown: PetAppearance { asSaved.look(on: .now) }
    var feast: Feast? { asSaved.feast(on: .now) }
    private var asSaved: SavedPet { SavedPet(name: "", appearance: look.look, since: since, celebrates: celebrates) }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Another species: its own suggestion, nothing carried over.
    private func startOver() {
        sample = Samples.standard(species)
        suggested = suggestion(keeping: sample) ?? sample
        suggested.outfit = look.base.outfit
        look = LookDraft(suggested)
        ownsBody = false; ownsType = false
        fitHeight()
    }

    // MARK: The body

    func setHeight(_ h: Double) { height = h; ownsHeight = true }
    /// The size was changed somewhere else (in Settings) meanwhile.
    func follow(height h: Double) { if h != height { setHeight(h) } }

    func choose(_ k: BodyKind) {
        look.take(k)
        ownsBody = true; ownsType = true
        if !ownsHeight { height = k.traits.height }
    }

    /// The size that goes with what the photos show, or with the usual body.
    private func fitHeight() {
        guard !ownsHeight, !ownsType, !isEditing else { return }
        height = guess?.height ?? sample.kind?.traits.height ?? SavedPet.defaultHeight
    }

    /// Call when anything about the body was changed by hand.
    func keepBody() { ownsBody = true }

    // MARK: The photos

    private var guess: KindGuess? { photos.readings.isEmpty ? nil : PhotoAnalyzer.kind(species, from: photos.readings) }

    /// The photos show another species than the chosen one.
    var otherSpecies: Species? { isEditing ? nil : guess?.otherSpecies }
    /// The breed the photos look like, when that is clear.
    var breed: String? { guess?.breed.flatMap(Breed.name) }

    /// What the photos give. The body only when the breed is clear, and never the shape of the patches.
    private func suggestion(keeping old: PetAppearance) -> PetAppearance? {
        let r = photos.readings
        guard !r.isEmpty else { return nil }
        var s = PhotoAnalyzer.suggest(species, from: r)
        if guess?.isSure != true { s.fur = old.fur; s.build = old.build; s.shape = old.shape }
        s.patternSeed = old.patternSeed; s.outfit = old.outfit
        return s
    }

    /// The animal the photos make, also before `usePhotos()`.
    var fromPhotos: PetAppearance {
        guard isEditing, let s = suggestion(keeping: look.base) else { return look.look }
        return look.taking(colorsOf: s).look
    }

    /// Only when the owner asks for it.
    func usePhotos() {
        guard let s = suggestion(keeping: look.base) else { return }
        if !usesPhotos { sample = look.look; usesPhotos = true }
        look = look.taking(colorsOf: s)
        suggested = look.base
    }

    /// The photos changed. Without any of them left the look goes back to where it started, except for what was changed by hand.
    private func suggest() {
        if let new = suggestion(keeping: sample) {
            guard !isEditing else { return }
            look.rebase(from: suggested, to: new, keepsBody: ownsType)
            suggested = new
            fitHeight()
        } else if !photos.isBusy, !isEditing || usesPhotos {
            look.rebase(from: suggested, to: sample, keepsBody: ownsType)
            suggested = sample; usesPhotos = false
            fitHeight()
        }
    }

    /// A sample coat instead of photos.
    func start(with s: PetAppearance) {
        var s = s
        s.outfit = look.base.outfit
        if ownsBody { let b = look.base; s.shape = b.shape; s.ears = b.ears; s.fur = b.fur; s.build = b.build }
        sample = s; suggested = s; look = LookDraft(s)
    }
}
