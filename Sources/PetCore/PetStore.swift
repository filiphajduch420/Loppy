import Foundation

/// Everything that is saved about the animal.
public struct SavedPet: Codable, Equatable, Sendable {
    public static let currentVersion = 2
    public static let heights = 48.0...120.0, defaultHeight = 72.0

    public var version = SavedPet.currentVersion
    public var name: String
    public var appearance: PetAppearance
    public var height: Double
    public var showsName: Bool
    public var activity: Activity
    public var life: Life
    /// The day it moved in; nil in files before 0.2 until the store has found out.
    public var since: Date?
    /// Dresses up for Christmas and on the day it moved in.
    public var celebrates: Bool

    public init(name: String, appearance: PetAppearance, height: Double = SavedPet.defaultHeight, showsName: Bool = false,
                activity: Activity = .normal, life: Life = Life(), since: Date? = nil, celebrates: Bool = true) {
        self.name = name; self.appearance = appearance; self.height = height; self.showsName = showsName
        self.activity = activity; self.life = life; self.since = since; self.celebrates = celebrates
    }

    /// Files from the prototype (version 1) have no size, name tag, activity or life. The version stays 2 as long as
    /// an older app can read the file and only misses something.
    public init(from d: any Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        appearance = try c.decode(PetAppearance.self, forKey: .appearance)
        let h = try c.decodeIfPresent(Double.self, forKey: .height) ?? Self.defaultHeight
        height = min(Self.heights.upperBound, max(Self.heights.lowerBound, h))
        showsName = try c.decodeIfPresent(Bool.self, forKey: .showsName) ?? false
        activity = try c.decodeIfPresent(Activity.self, forKey: .activity) ?? .normal
        life = try c.decodeIfPresent(Life.self, forKey: .life) ?? Life()
        since = try? c.decodeIfPresent(Date.self, forKey: .since)
        celebrates = try c.decodeIfPresent(Bool.self, forKey: .celebrates) ?? true
    }
}

/// Reads and writes `pet.json` in a folder.
public struct PetStore: Sendable {
    public enum Loaded: Equatable, Sendable {
        case none
        case pet(SavedPet)
        /// The file could not be read and was set aside under this name; never deleted.
        case broken(URL)
        /// Written by a newer version of the app: left alone, must not be overwritten.
        case newer
        /// It exists but cannot be read now (permissions, a disk error): left alone, must not be overwritten.
        case unreadable
    }

    public let folder: URL
    public var file: URL { folder.appending(path: "pet.json") }
    public init(folder: URL) { self.folder = folder }

    public func load() -> Loaded {
        guard FileManager.default.fileExists(atPath: file.path) else { return .none }
        guard let d = try? Data(contentsOf: file) else { return .unreadable }
        if Self.isNewer(d) { return .newer }
        if var p = try? JSONDecoder().decode(SavedPet.self, from: d) {
            if p.since == nil { p.since = movedIn }
            return .pet(p)
        }
        return .broken(setAside())
    }

    /// Throws rather than overwrite a file this version does not understand or cannot see into.
    public func save(_ p: SavedPet) throws {
        try checkOverwriting()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        var p = p; p.version = SavedPet.currentVersion
        try e.encode(p).write(to: file, options: .atomic)
    }

    /// Like `save`, leaves a file of a newer version and an unreadable one alone.
    public func delete() throws {
        try checkOverwriting()
        if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }

    /// Its folder was made when it came. (The file is another one after every change.)
    private var movedIn: Date? { (try? FileManager.default.attributesOfItem(atPath: folder.path))?[.creationDate] as? Date }

    public enum Failure: Error { case newer, unreadable }

    private func checkOverwriting() throws {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        guard let d = try? Data(contentsOf: file) else { throw Failure.unreadable }
        if Self.isNewer(d) { throw Failure.newer }
    }

    /// Reads only the version: the rest of a newer file may look quite different.
    private static func isNewer(_ d: Data) -> Bool {
        struct Header: Decodable { var version: Int }
        guard let h = try? JSONDecoder().decode(Header.self, from: d) else { return false }
        return h.version > SavedPet.currentVersion
    }

    /// pet.json.broken, then pet.json.broken-2, -3 …: an earlier broken file is kept too.
    private func setAside() -> URL {
        var to = folder.appending(path: "pet.json.broken"), n = 1
        while FileManager.default.fileExists(atPath: to.path) { n += 1; to = folder.appending(path: "pet.json.broken-\(n)") }
        // Only a folder nobody can write to makes this fail, and then nothing can overwrite the file either.
        do { try FileManager.default.moveItem(at: file, to: to); return to } catch { return file }
    }
}
