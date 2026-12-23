import AppKit
import PetArt
import PetCore
import PetPhoto
import Testing
@testable import PetDesktop
@testable import Loppy

/// An app in a folder of its own, with a clock set by hand and an animal without a window: nothing appears on the desktop.
@MainActor
final class Bench {
    let folder = FileManager.default.temporaryDirectory.appending(path: "loppy-tests-\(UUID().uuidString)")
    let workspace = NotificationCenter(), distributed = NotificationCenter()
    private(set) var time = 0.0
    private(set) var clock: ActiveClock!
    private(set) var model: AppModel!

    init() { launch() }
    isolated deinit { try? setWritable(true); try? FileManager.default.removeItem(at: folder) }

    var home: PetHome { PetHome(folder: folder) }
    /// Of the first animal.
    var store: PetStore { home.store(1) }
    /// Read past the store, because loading sets broken files aside.
    var disk: SavedPet? { disk(1) }
    func disk(_ n: Int) -> SavedPet? { (try? Data(contentsOf: home.store(n).file)).flatMap { try? JSONDecoder().decode(SavedPet.self, from: $0) } }
    /// The animal the menu is about.
    var pet: Companion { model.pet! }
    var controller: PetController? { model.pet?.controller }

    /// The app starts (again). What was not saved is lost, as in a crash.
    func launch() {
        clock = ActiveClock(now: { [unowned self] in time }, workspace: workspace, distributed: distributed, isLocked: { false })
        model = AppModel(home: home, clock: clock, workspace: workspace, distributed: distributed) {
            let watcher = DockWatcher()
            watcher.pretend(nil)                        // never the real Dock of the Mac the tests run on
            return PetController(look: $0.appearance, height: $0.height, dock: watcher, mode: .alwaysResting, lookout: Lookout(blind: true),
                                 sight: .none)
        }
        // An ordinary day: no Christmas, no anniversary.
        model.today = Date(timeIntervalSinceReferenceDate: 802_000_000)
    }

    func adopt(_ name: String = "Bob", _ look: PetAppearance = Samples.standard(.cat), mode: LifeMode = .survival) throws {
        try model.adopt(name: name, look: look, showsName: false, mode: mode)
    }

    /// The clock ticks once a minute, as it does in the app.
    func live(minutes: Int) { for _ in 0..<minutes { time += 60; clock.flush() } }

    func setWritable(_ on: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: on ? 0o700 : 0o500], ofItemAtPath: store.folder.path)
    }
}

@MainActor func eventually(_ seconds: Double = 10, _ done: () -> Bool) async -> Bool {
    for _ in 0..<Int(seconds * 50) { if done() { return true }; try? await Task.sleep(for: .milliseconds(20)) }
    return done()
}

extension PetController {
    /// What it wears right now. Private there, and nothing but these tests needs it.
    var shownLook: PetAppearance? { Mirror(reflecting: self).children.first { $0.label == "look" }?.value as? PetAppearance }
}

/// Drawn animals on a plain floor stand in for photos.
enum Pictures {
    static func write(_ looks: [PetAppearance], to folder: URL) throws -> URL {
        let c = try #require(CGContext(data: nil, width: 1600, height: 900, bitsPerComponent: 8, bytesPerRow: 0,
                                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        c.setFillColor(CGColor(red: 0.31, green: 0.48, blue: 0.36, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 1600, height: 900))
        // The first one is larger and nearer to the middle.
        for (i, l) in looks.enumerated() {
            let box = PetShape.canvas(l.species), unit = i == 0 ? 6.0 : 4, x = i == 0 ? 560.0 : 1300, y = i == 0 ? 120.0 : 80
            let a = try #require(PetRenderer.image(l, pixelHeight: Int(box.height * unit)))
            c.draw(a, in: CGRect(x: x + box.minX * unit, y: y + box.minY * unit, width: Double(a.width), height: Double(a.height)))
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let to = folder.appending(path: "photo-\(UUID().uuidString).png")
        try #require(ImageFile.writePNG(try #require(c.makeImage()), to: to.path))
        return to
    }
}
