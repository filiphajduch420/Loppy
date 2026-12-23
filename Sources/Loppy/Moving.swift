import AppKit
import PetArt
import PetCore
import UniformTypeIdentifiers

/// An animal as a picture, or as a file that takes it to another Mac.
enum PetFile {
    static let ending = "loppy"
    /// Declared in Info.plist; the plain ending when the app does not run from its bundle.
    static let type = UTType("io.github.filiphajduch420.loppy.pet") ?? UTType(filenameExtension: ending) ?? .json
    /// A real one has about 2 KB.
    static let limit = 200_000

    enum Problem: Error { case notAPet, newer }

    /// What is in the file: everything about the animal, no photos.
    static func data(_ p: SavedPet) throws -> Data {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try e.encode(p)
    }

    /// The file may come from anywhere, so nothing in it is taken for granted.
    static func read(_ url: URL) throws -> SavedPet {
        guard url.isFileURL else { throw Problem.notAPet }
        let size = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard size.isRegularFile == true, (size.fileSize ?? .max) <= limit else { throw Problem.notAPet }
        return try read(try Data(contentsOf: url))
    }

    static func read(_ d: Data) throws -> SavedPet {
        struct Header: Decodable { var version: Int }
        guard d.count <= limit, let h = try? JSONDecoder().decode(Header.self, from: d) else { throw Problem.notAPet }
        guard h.version <= SavedPet.currentVersion else { throw Problem.newer }
        guard var p = try? JSONDecoder().decode(SavedPet.self, from: d) else { throw Problem.notAPet }
        p.name = String(p.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !p.name.isEmpty else { throw Problem.notAPet }
        if let s = p.since, s > .now { p.since = nil }
        return p
    }

    /// A name for the file; a slash or a colon would mean a folder.
    static func title(_ p: SavedPet) -> String {
        let t = p.name.components(separatedBy: CharacterSet(charactersIn: "/:\\").union(.controlCharacters)).joined(separator: "-")
        return t.hasPrefix(".") ? "_" + t : t
    }

    // MARK: The windows

    /// nil when all went well or the user changed their mind.
    @MainActor static func savePicture(_ pet: Companion) async -> String? {
        guard let to = await ask(title(pet.saved), .png) else { return nil }
        guard let i = await Portraits.shared.image(.init(look: pet.look, pose: .sit, pixels: 1024)), ImageFile.writePNG(i, to: to.path) else {
            return String(localized: "The picture couldn't be saved.")
        }
        return nil
    }

    @MainActor static func export(_ pet: Companion) async -> String? {
        guard let to = await ask(title(pet.saved), type) else { return nil }
        do { try data(pet.saved).write(to: to, options: .atomic); return nil } catch { return error.localizedDescription }
    }

    @MainActor private static func ask(_ name: String, _ type: UTType) async -> URL? {
        let p = NSSavePanel()
        p.allowedContentTypes = [type]; p.nameFieldStringValue = name; p.canCreateDirectories = true
        NSApp.activate()
        return await p.begin() == .OK ? p.url : nil
    }

    /// Lets the user pick a file and brings the animal in.
    @MainActor static func bringIn(_ model: AppModel) async -> String? {
        let p = NSOpenPanel()
        p.allowedContentTypes = [type]; p.allowsMultipleSelection = false
        NSApp.activate()
        guard await p.begin() == .OK, let url = p.url else { return nil }
        return bringIn(url, model)
    }

    @MainActor static func bringIn(_ url: URL, _ model: AppModel) -> String? {
        do { return try model.welcome(read(url)) ? nil : String(localized: "There is no room for another pet. Up to \(AppModel.limit) can live here at once.") }
        catch Problem.newer { return String(localized: "This pet comes from a newer version of \(AppInfo.name). Install the latest version and try again.") }
        catch Problem.notAPet { return String(localized: "This file has no pet in it.") }
        catch { return error.localizedDescription }
    }
}
