import Foundation

/// All animals of one owner. Each has a numbered folder of its own (`pets/1/pet.json` …), so that a file that broke
/// or comes from a newer version never touches the others.
public struct PetHome: Sendable {
    public let folder: URL
    public init(folder: URL) { self.folder = folder }

    private var pets: URL { folder.appending(path: "pets", directoryHint: .isDirectory) }
    public func store(_ number: Int) -> PetStore { PetStore(folder: pets.appending(path: String(number), directoryHint: .isDirectory)) }

    /// In the order in which they came. Also folders without an animal, because a file that was set aside may be there.
    public var numbers: [Int] {
        ((try? FileManager.default.contentsOfDirectory(atPath: pets.path)) ?? []).compactMap(Int.init).filter { $0 > 0 }.sorted()
    }
    /// Never the folder of another animal, not even of one that can't be read.
    public var free: Int { (numbers.last ?? 0) + 1 }

    public func delete(_ number: Int) throws {
        let s = store(number)
        try s.delete()
        // Only when nothing else is in it: something set aside stays.
        rmdir(s.folder.path)
    }
}
