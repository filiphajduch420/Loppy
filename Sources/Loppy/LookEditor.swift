import AppKit
import PetArt
import PetCore
import SwiftUI
import UniformTypeIdentifiers

/// Fine-tuning of the look: the same form in the Add Pet and Edit Pet windows.
struct LookEditor: View {
    @Binding var look: LookDraft
    /// Sample coats to begin with, when there are no photos.
    var samples: [PetAppearance] = []
    var choose: (PetAppearance) -> Void = { _ in }
    /// What the photos look like, if that is clear.
    var breed: String?
    /// Clothes come first: the rest was tuned when the animal was added.
    var isEditing = false
    var celebrates: Binding<Bool> = .constant(true)
    /// What is celebrated today.
    var feast: Feast?
    var chooseKind: (BodyKind) -> Void = { _ in }
    /// Something about the body was changed by hand.
    var changedBody: () -> Void = {}

    var body: some View {
        Form {
            if !BodyKind.all(look.base.species).isEmpty {
                Section("Type") {
                    TilePicker(label: "Type", values: BodyKind.all(look.base.species),
                               selection: Binding(get: { look.base.kind }, set: { if let k = $0 { chooseKind(k) } }), minWidth: 112) { k in
                        VStack(spacing: 1) {
                            Portrait(look: k.sample, height: 44).padding(.bottom, 2)
                            Text(k.title).font(.callout).lineLimit(1).minimumScaleFactor(0.8)
                            Text(k.example).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .padding(6)
                    }
                    if let breed { Text("Guessed from the photos: \(breed)").font(.callout).foregroundStyle(.secondary) }
                }
            }
            if !samples.isEmpty {
                Section("Start With") {
                    TilePicker(label: "Start With", values: Array(samples.indices), selection: Binding(
                        get: { samples.firstIndex { $0.colors == look.base.colors && $0.pattern == look.base.pattern } }, set: { if let i = $0 { choose(samples[i]) } }), minWidth: 62) { i in
                            Portrait(look: samples[i], height: 46).padding(5).accessibilityHidden(false)
                                .accessibilityElement().accessibilityLabel("Coat \(i + 1)")
                        }
                }
            }
            if isEditing { clothes }
            Section("Coat") {
                TilePicker(label: "Pattern", values: [CoatPattern.solid, .points, .bicolor, .patches, .tabby],
                           selection: Binding(get: { look[\.pattern] }, set: { if let p = $0 { look.choose(p) } }), minWidth: 98) { p in
                    VStack(spacing: 2) {
                        Portrait(look: with(p), height: 50)
                        Text(p.title).font(.callout).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .padding(6)
                }
                Picker("Fur", selection: body(\.fur)) { ForEach(FurLength.allCases, id: \.self) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented)
            }
            Section("Colors") {
                Grid(horizontalSpacing: 22, verticalSpacing: 9) {
                    ForEach(Array(stride(from: 0, to: CoatRegion.allCases.count, by: 2)), id: \.self) { i in
                        GridRow { well(CoatRegion.allCases[i]); well(CoatRegion.allCases[i + 1]) }
                    }
                }
                well("Second Color", Binding(get: { look.look.patternColor.swiftUI },
                                             set: { look.pickSecond(PetColor($0)) }))
                    .disabled(look[\.pattern] == .solid)
                Slider(value: $look.warmth, in: -1...1) { Text("Temperature") }
                    minimumValueLabel: { Text("Cooler").font(.callout).foregroundStyle(.secondary) }
                    maximumValueLabel: { Text("Warmer").font(.callout).foregroundStyle(.secondary) }
            }
            Section("Shape") {
                Picker("Ears", selection: body(\.ears)) { ForEach(EarStyle.allCases, id: \.self) { Text($0.title).tag($0) } }
                if !BodyKind.all(look.base.species).isEmpty {
                    Picker("Legs", selection: body(\.shape.legs)) { ForEach(BodyShape.Legs.allCases, id: \.self) { Text($0.title).tag($0) } }
                    Picker("Muzzle", selection: body(\.shape.muzzle)) { ForEach(BodyShape.Muzzle.allCases, id: \.self) { Text($0.title).tag($0) } }
                    Picker("Tail", selection: body(\.shape.tail)) { ForEach(BodyShape.Tail.allCases, id: \.self) { Text($0.title).tag($0) } }
                }
            }
            .pickerStyle(.segmented)
            if !isEditing { clothes }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .onDisappear { if NSColorPanel.sharedColorPanelExists { NSColorPanel.shared.close() } }
    }

    // MARK: Clothes

    @ViewBuilder private var clothes: some View {
        Section("Accessories") {
            TilePicker(label: "Around the Neck", values: Outfit.Neck.allCases,
                       selection: Binding(get: { look[\.outfit.neck] }, set: { if let n = $0 { look[\.outfit.neck] = n } }), minWidth: 64) { n in
                wearing(n.title) { $0.outfit.hat = .none; $0.outfit.neck = n }
            }
            if look[\.outfit.neck] != .none { colors("Color Around the Neck", \.outfit.neckColor) }
            TilePicker(label: "On the Head", values: Outfit.Hat.allCases,
                       selection: Binding(get: { look[\.outfit.hat] }, set: { if let h = $0 { put(on: h) } }), minWidth: 110) { h in
                wearing(h.title) { $0.outfit.neck = .none; $0.outfit.hat = h; if $0.outfit.hat != look[\.outfit.hat], h == .santa { $0.outfit.hatColor = Outfit.red } }
            }
            if look[\.outfit.hat] != .none { colors("Color on the Head", \.outfit.hatColor) }
            Toggle(isOn: celebrates) {
                Text("Dress up on special days")
                Text(special).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var special: LocalizedStringKey {
        switch feast {
        case .christmas where look[\.outfit.hat] == .none: "It is December, so your pet has a Santa hat on. It takes it off in January."
        case .anniversary: "Your pet moved in on this day, so today it has a party hat on."
        default: "A Santa hat in December, a party hat on the day it moved in."
        }
    }

    /// A Santa hat is red, unless somebody wants it otherwise.
    private func put(on h: Outfit.Hat) {
        if h == .santa, look[\.outfit.hat] != .santa { look[\.outfit.hatColor] = Outfit.red }
        look[\.outfit.hat] = h
    }

    private func wearing(_ title: LocalizedStringKey, _ change: (inout PetAppearance) -> Void) -> some View {
        var l = look.look
        change(&l)
        return VStack(spacing: 2) {
            Portrait(look: l, height: 54)
            Text(title).font(.callout).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(5)
    }

    private func colors(_ title: LocalizedStringKey, _ k: WritableKeyPath<PetAppearance, PetColor>) -> some View {
        HStack(spacing: 8) {
            ForEach(Array(Outfit.colors.enumerated()), id: \.offset) { i, c in
                let on = look[k] == c
                Button { look[k] = c } label: {
                    Circle().fill(c.swiftUI).frame(width: 20, height: 20).padding(3)
                        .overlay { if on { Circle().strokeBorder(.tint, lineWidth: 2) } }
                        .contentShape(.circle)
                }
                .buttonStyle(.plain).accessibilityLabel("Color \(i + 1)").accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer(minLength: 0)
            ColorPicker(title, selection: Binding(get: { look[k].swiftUI }, set: { look[k] = PetColor($0) }), supportsOpacity: false).labelsHidden()
                .help(title)
        }
        .accessibilityElement(children: .contain).accessibilityLabel(title)
    }

    private func body<V>(_ k: WritableKeyPath<PetAppearance, V>) -> Binding<V> {
        Binding(get: { look[k] }, set: { look[k] = $0; changedBody() })
    }

    private func with(_ p: CoatPattern) -> PetAppearance { var d = look; d.choose(p); return d.look }

    private func well(_ r: CoatRegion) -> some View {
        well(r.title, Binding(get: { look.look[r].swiftUI }, set: { look.pick(PetColor($0), for: r) }))
    }

    private func well(_ title: LocalizedStringKey, _ color: Binding<Color>) -> some View {
        HStack {
            Text(title).accessibilityHidden(true)
            Spacer()
            ColorPicker(title, selection: color, supportsOpacity: false).labelsHidden()
        }
    }
}

/// How big and how fat, right under the preview, where both can be seen at once.
struct SizeAndBuild: View {
    let draft: PetDraft

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
            GridRow {
                Text("Size").accessibilityHidden(true)
                Slider(value: Binding(get: { draft.height }, set: { draft.setHeight($0) }), in: SavedPet.heights) { Text("Size") }
                    minimumValueLabel: { Image(systemName: "pawprint.fill").font(.system(size: 9)).foregroundStyle(.secondary) }
                    maximumValueLabel: { Image(systemName: "pawprint.fill").font(.system(size: 16)).foregroundStyle(.secondary) }
                    .labelsHidden()
            }
            GridRow {
                Text("Build").accessibilityHidden(true)
                Picker("Build", selection: Binding(get: { draft.look[\.build] }, set: { draft.look[\.build] = $0; draft.keepBody() })) {
                    ForEach(PetCore.Build.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
            }
        }
    }
}

/// The photos as small pictures, to compare the colors with. More can be dropped here.
struct PhotoStrip: View {
    let tray: PhotoTray
    @State private var choosing = false

    var body: some View {
        VStack(spacing: 8) {
            row
            if let help = tray.help {
                Text(help).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .choosesPhotos(tray, isPresented: $choosing)
    }

    private var row: some View {
        HStack(spacing: 8) {
            ForEach(tray.photos) { PhotoTile(tray: tray, photo: $0, size: 52) }
            if !tray.isFull {
                Button { choosing = true } label: {
                    if tray.photos.isEmpty { Label("Use Photos…", systemImage: "photo.badge.plus") }
                    else { Label("Add Photos…", systemImage: "plus").labelStyle(.iconOnly) }
                }
                .help("Choose photos of your pet")
            }
        }
        .frame(height: 52)
    }
}

struct PhotoTile: View {
    let tray: PhotoTray
    let photo: PhotoTray.Photo
    let size: CGFloat

    var body: some View {
        Button { tray.open(photo) } label: { picture }
            .buttonStyle(.plain).disabled(!canOpen)
            .accessibilityLabel(status)
            .help(tip)
            .overlay(alignment: .topTrailing) {
                Button("Remove Photo", systemImage: "xmark.circle.fill") { tray.remove(photo) }
                    .labelStyle(.iconOnly).buttonStyle(.plain).font(size > 60 ? .title3 : .callout)
                    .symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.55)).padding(size > 60 ? 6 : 3)
                    .help("Remove Photo")
            }
    }

    private var canOpen: Bool {
        switch photo.state { case .ready, .nothing: true; case .reading, .unreadable: false }
    }

    private var tip: LocalizedStringKey {
        if case .ready = photo.state, !PhotoTray.asks(photo) { return "Check what was found" }
        return status
    }

    private var picture: some View {
        ZStack {
            Rectangle().fill(.quaternary)
            if let p = photo.picture {
                Image(decorative: p, scale: 2).resizable().interpolation(.high).scaledToFill().frame(width: size, height: size)
            }
            switch photo.state {
            case .reading: ProgressView().controlSize(.small)
            case .ready:
                if PhotoTray.asks(photo) {
                    Image(systemName: "questionmark").font(.system(size: size > 60 ? 17 : 12, weight: .semibold))
                        .frame(width: size > 60 ? 34 : 22, height: size > 60 ? 34 : 22).background(.regularMaterial, in: .circle)
                }
            case .nothing, .unreadable:
                Image(systemName: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor).font(.system(size: size > 60 ? 22 : 15))
                    .padding(size > 60 ? 8 : 4).background(.regularMaterial, in: .circle)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size > 60 ? 10 : 7))
        .contentShape(.rect)
    }

    private var status: LocalizedStringKey {
        switch photo.state {
        case .reading: "Reading the photo"
        case .ready: PhotoTray.asks(photo) ? "More than one object in this photo" : "Photo of your pet"
        case .nothing: "No animal found in this photo"
        case .unreadable: "This file can't be opened as a photo"
        }
    }
}

/// What was dropped: files, or the picture itself when it comes from a browser or another app.
@MainActor
enum PhotoDrop {
    static func sources(_ items: [NSItemProvider]) async -> [PhotoTray.Source] {
        var out: [PhotoTray.Source] = []
        for i in items { if let s = await source(i) { out.append(s) } }
        return out
    }

    /// A web address comes back as it is; the tray refuses it.
    private static func source(_ i: NSItemProvider) async -> PhotoTray.Source? {
        if i.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier), let u = await url(i), u.isFileURL { return .file(u) }
        if i.hasItemConformingToTypeIdentifier(UTType.image.identifier), let d = await data(i) { return .data(d) }
        return await url(i).map { .file($0) }
    }

    private static func url(_ i: NSItemProvider) async -> URL? {
        guard i.canLoadObject(ofClass: URL.self) else { return nil }
        return await withCheckedContinuation { c in _ = i.loadObject(ofClass: URL.self) { u, _ in c.resume(returning: u) } }
    }

    private static func data(_ i: NSItemProvider) async -> Data? {
        await withCheckedContinuation { c in _ = i.loadDataRepresentation(for: .image) { d, _ in c.resume(returning: d) } }
    }
}

extension View {
    /// Shows the photo that was clicked, large.
    func opensPhotos(of draft: PetDraft) -> some View {
        sheet(item: Binding(get: { draft.photos.opened }, set: { draft.photos.opened = $0 })) { PhotoSheet(editor: $0, draft: draft) }
    }

    /// Drop target and open panel for photos.
    func choosesPhotos(_ tray: PhotoTray, isPresented: Binding<Bool>, isTargeted: @escaping (Bool) -> Void = { _ in }) -> some View {
        contentShape(.rect)
            .onDrop(of: [.fileURL, .image, .url], isTargeted: Binding(get: { false }, set: { isTargeted($0) })) { items in
                Task { tray.add(await PhotoDrop.sources(items)) }
                return true
            }
            .fileImporter(isPresented: isPresented, allowedContentTypes: [.image], allowsMultipleSelection: true) { r in
                if case .success(let urls) = r { tray.add(urls) }
            }
    }
}
