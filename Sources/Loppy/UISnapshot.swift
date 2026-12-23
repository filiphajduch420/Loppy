import AppKit
import PetArt
import PetCore
import PetUpdate
import SwiftUI

/// Debug: `Loppy --ui out.png [--screen menu]` draws every window, tab and step, light and dark, into
/// out-<screen>-light.png and so on, without showing anything. For the other language run it from the app bundle with
/// `-AppleLanguages '(cs)'`. System materials (glass, blur) come out as plain areas; layout and texts are right.
@MainActor
enum UISnapshot {
    private static func pet(_ look: PetAppearance, _ name: String, _ life: Life = Life(), showsName: Bool = false) -> SavedPet {
        SavedPet(name: name, appearance: look, showsName: showsName, life: life, celebrates: false)      // the same pictures all year
    }

    private static func screens(photos: [URL]) -> [(String, AnyView)] {
        let rabbit = pet(Samples.lop, "Bobík"), long = pet(Samples.dutch, "Maxmilián Ušatý z Podhradí", showsName: true)
        func survival(_ f: Double, _ w: Double, _ h: Double, dead: Bool = false) -> SavedPet {
            pet(Samples.agouti, "Bobík", Life(mode: .survival, vitals: Vitals(food: f, water: w, health: h, isDead: dead)))
        }
        func menu(_ p: SavedPet?, _ t: AppModel.Trouble? = nil, over: Bool = false, hidden: Bool = false, paused: Bool = false) -> AnyView {
            AnyView(MenuView(model: AppModel(preview: p.map { [$0] } ?? [], trouble: t, hidden: hidden, paused: paused), startingOver: over))
        }
        /// A whole household, one of them hungry.
        let all = [pet(Samples.lop, "Pepa", showsName: true), pet(Samples.standard(.cat), "Micka", Life(mode: .survival, vitals: Vitals(food: 74, water: 58, health: 100))),
                   pet(Samples.standard(.dog), "Rex", Life(mode: .survival, vitals: Vitals(food: 8, water: 41, health: 90)))]
        func several(_ n: Int, _ view: (AppModel) -> some View) -> AnyView {
            let m = AppModel(preview: (0..<n).map { all[$0 % 3] })
            m.select(m.pets[1])
            return AnyView(view(m))
        }
        func add(_ s: AddPetView.Step, _ urls: [URL] = [], look: PetAppearance = Samples.standard(.rabbit), mode: LifeMode = .immortal, trouble: AppModel.Trouble? = nil) -> AnyView {
            let d = PetDraft(look, celebrates: false)
            d.name = s == .name ? "Bobík" : ""; d.showsName = true; d.mode = mode
            d.photos.add(urls)
            return AnyView(AddPetView(model: AppModel(preview: [], trouble: trouble), draft: d, step: s))
        }
        func settings(_ t: SettingsView.Tab, _ p: SavedPet?) -> AnyView { AnyView(SettingsView(model: AppModel(preview: p.map { [$0] } ?? []), tab: t)) }
        func edit(_ urls: [URL]) -> AnyView {
            let d = PetDraft(long.appearance, height: 72, isEditing: true)
            d.photos.add(urls)
            return AnyView(EditPetView(model: AppModel(preview: [long]), draft: d))
        }
        // The sheet needs a photo that was already read.
        func sheet(_ i: Int) -> AnyView {
            let d = PetDraft(Samples.standard(.rabbit), celebrates: false)
            d.photos.add([photos[i]])
            return AnyView(SheetPicture(draft: d))
        }
        func form(_ samples: [PetAppearance]) -> AnyView {
            AnyView(LookEditor(look: .constant(LookDraft(samples.first ?? Samples.dutch)), samples: samples).frame(width: 446, height: 1950))
        }
        return [
            ("menu-empty", menu(nil)), ("menu-immortal", menu(long)), ("menu-survival", menu(survival(82, 64, 100))),
            ("menu-low", menu(survival(12, 0, 21))), ("menu-dead", menu(survival(0, 0, 0, dead: true))),
            ("menu-over", menu(survival(0, 0, 0, dead: true), over: true)), ("menu-newer", menu(nil, .newer)),
            ("menu-unreadable", menu(nil, .unreadable)), ("menu-paused", menu(survival(82, 64, 100), paused: true)),
            ("menu-away", menu(long, hidden: true, paused: true)),
            ("menu-several", several(3) { MenuView(model: $0) }), ("menu-crowd", several(6) { MenuView(model: $0) }),
            ("settings-several", several(3) { SettingsView(model: $0, tab: .pet) }), ("settings-several-behavior", several(6) { SettingsView(model: $0, tab: .behavior) }),
            ("add-1-species", add(.species)),
            ("add-1-broken", add(.species, trouble: .broken(URL(fileURLWithPath: "/tmp/pet 2026-12-23.json.broken")))),
            ("add-2-photos", add(.photos)), ("add-2-photos-in", add(.photos, photos)), ("add-2-photos-other-in", add(.photos, [photos[0]], look: Samples.standard(.cat))),
            ("add-3-look-in", add(.look, Array(photos.prefix(2)))),
            ("add-3-look-help-in", add(.look, [photos[2]])), ("add-3-look-dog", add(.look, look: Samples.standard(.dog))),
            ("photo-found-in", sheet(0)), ("photo-several-in", sheet(3)), ("photo-none-in", sheet(2)),
            ("add-4-name", add(.name)), ("add-4-survival", add(.name, mode: .survival)), ("add-5-dock", add(.dock)),
            ("add-newer", add(.species, trouble: .newer)), ("add-unreadable", add(.species, trouble: .unreadable)),
            ("look-form", form([])), ("look-form-samples", form(Samples.all(.dog))),
            ("edit", edit([])), ("edit-photos-in", edit(photos)),
            ("settings-pet", settings(.pet, rabbit)), ("settings-behavior", settings(.behavior, rabbit)),
            ("settings-survival", settings(.behavior, survival(80, 80, 100))),
            ("settings-general", settings(.general, rabbit)), ("settings-about", settings(.about, rabbit)), ("settings-empty", settings(.pet, nil)),
            ("legal", AnyView(LegalView())),
        ] + updates(rabbit) + [
            ("bar", AnyView(HStack(spacing: 14) {
                Image(nsImage: BarIcon.image(filled: false, warns: false)); Image(nsImage: BarIcon.image(filled: true, warns: false))
                Image(nsImage: BarIcon.image(filled: true, warns: true)); Image(nsImage: BarIcon.image(filled: false, warns: true))
            }.padding(8))),
        ]
    }

    /// Every state of the updates.
    private static func updates(_ pet: SavedPet) -> [(String, AnyView)] {
        let new = Release(version: Version("0.2.0")!, notes: """
            ### New
            - Dogs come in **twelve** shapes, from a dachshund to a great dane
            - Cats can be as chubby as they are at home
            ### Fixed
            - The pet no longer slips off the Dock when an icon is added while it is asleep right at the edge
            """)
        func menu(_ u: Updater) -> AnyView { AnyView(MenuView(model: AppModel(preview: [pet]), updater: u)) }
        func window(_ u: Updater) -> AnyView { AnyView(UpdateView(updater: u, model: AppModel(preview: [pet]))) }
        func about(_ u: Updater) -> AnyView { AnyView(SettingsView(model: AppModel(preview: [pet]), updater: u, tab: .about)) }
        return [
            ("update-menu", menu(Updater(latest: new, installs: false))), ("update-menu-news", menu(Updater(news: new))),
            ("update-menu-access", menu(Updater(news: new, hadAccess: true))),
            ("update-window", window(Updater(latest: new, installs: false))), ("update-window-loading", window(Updater(latest: new, work: .downloading(0.4)))),
            ("update-window-bad", window(Updater(latest: new, work: .failed(.notGenuine)))),
            ("update-window-place", window(Updater(obstacle: .noPermission, latest: new))),
            ("update-window-news", window(Updater(news: new))), ("update-window-access", window(Updater(news: new, hadAccess: true))),
            ("update-about", about(Updater())), ("update-about-ready", about(Updater(latest: new, work: .ready))),
            ("update-about-place", about(Updater(obstacle: .temporaryPlace, latest: new))),
            ("update-about-problem", about(Updater(problem: .server(403)))),
        ]
    }

    static func run(out: String, only: String?) -> Never {
        DebugMemoryGuard.start()
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let base = out.hasSuffix(".png") ? String(out.dropLast(4)) : out
        Task { @MainActor in
            let photos = samplePhotos(base)
            var ok = true
            for scheme in [NSAppearance.Name.aqua, .darkAqua] {
                app.appearance = NSAppearance(named: scheme)
                for (name, view) in screens(photos: photos) where only.map({ name.hasPrefix($0) }) ?? true {
                    ok = await shoot(view, to: "\(base)-\(name)-\(scheme == .aqua ? "light" : "dark").png") && ok
                }
            }
            photos.forEach { try? FileManager.default.removeItem(at: $0) }
            exit(ok ? 0 : 1)
        }
        app.run()
        exit(0)
    }

    private static func shoot(_ view: AnyView, to path: String) async -> Bool {
        let host = NSHostingView(rootView: AnyView(view.environment(\.controlActiveState, .key)))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        let w = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.contentView = host
        try? await Task.sleep(for: .milliseconds(path.contains("-in-") || path.contains("several") || path.contains("crowd") || path.contains("look-") || path.contains("edit") ? 2500 : 450))
        host.setFrameSize(host.fittingSize)
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return false }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let img = rep.cgImage, let c = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        // The window's own background is not part of the view.
        w.effectiveAppearance.performAsCurrentDrawingAppearance { c.setFillColor(NSColor.windowBackgroundColor.cgColor) }
        let r = CGRect(x: 0, y: 0, width: img.width, height: img.height)
        c.fill(r); c.draw(img, in: r)
        w.close()
        return c.makeImage().map { ImageFile.writePNG($0, to: path) } ?? false
    }

    private struct SheetPicture: View {
        let draft: PetDraft
        var body: some View {
            Group { if let e = draft.photos.opened { PhotoSheet(editor: e, draft: draft) } else { Color.clear.frame(width: 760, height: 540) } }
                .task {
                    while draft.photos.isBusy, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
                    if let p = draft.photos.photos.first { draft.photos.open(p) }
                }
        }
    }

    /// Drawn animals stand in for photos: two alike, one picture without any animal, one with two of them.
    private static func samplePhotos(_ base: String) -> [URL] {
        [[Samples.dutch], [Samples.dutch], [], [Samples.dutch, Samples.agouti]].enumerated().compactMap { i, looks in
            guard let c = CGContext(data: nil, width: 700, height: 700, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
            c.setFillColor(CGColor(red: 0.45 + 0.1 * Double(i), green: 0.62, blue: 0.42, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 700, height: 700))
            for (n, look) in looks.enumerated() {
                guard let a = PetRenderer.image(look, pixelHeight: 640) else { continue }
                let k = looks.count == 1 ? 1 : 0.5
                c.draw(a, in: CGRect(x: 30 + 330 * Double(n), y: 30, width: Double(a.width) * k, height: 640 * k))
            }
            let path = "\(base)-photo\(i).png"
            return c.makeImage().map { ImageFile.writePNG($0, to: path) } == true ? URL(fileURLWithPath: path) : nil
        }
    }
}
