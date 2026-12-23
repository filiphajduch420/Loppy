import CoreGraphics
import Darwin
import Foundation
import PetArt
import PetCore
import Testing
import Vision
@testable import PetPhoto

/// The label sets are made up: they follow what Vision does (a breed is never more certain than "dog"), not real photos.
private func dog(_ breeds: [String: Double], dog: Double = 0.9) -> [String: Double] {
    breeds.merging(["animal": dog, "mammal": dog, "canine": dog, "dog": dog]) { a, _ in a }
}
private func kind(_ photos: [String: Double]...) -> KindGuess { PhotoAnalyzer.kind(.dog, labels: photos) }
private let unknown = KindGuess(kind: .dogMedium, height: 76)

@Test(arguments: [
    ("dachshund", BodyKind.dogShortLegged, 60.0), ("chihuahua", .dogSmall, 56), ("pug", .dogFlatFaced, 60), ("greyhound", .dogSlender, 96),
    ("german_shepherd", .dogShepherd, 96), ("husky", .dogSpitz, 84), ("poodle", .dogCurly, 72), ("saint_bernard", .dogLarge, 112),
    ("beagle", .dogMedium, 76), ("pomeranian", .dogSpitz, 52), ("irish_wolfhound", .dogSlender, 112),
])
func aClearBreedGivesItsBody(_ breed: String, _ body: BodyKind, _ height: Double) {
    let k = kind(dog([breed: 0.8, "hound": 0.3]))
    #expect(k.kind == body && k.isSure && k.breed == breed && k.height == height && k.otherSpecies == nil)
    #expect(abs(k.confidence - 0.8) < 1e-9)
}

@Test func labelsForEveryDogDecideNothing() {
    #expect(kind(dog(["hound": 0.9, "terrier": 0.9, "sheepdog": 0.9])) == unknown)
    #expect(kind(dog([:])) == unknown && kind() == unknown && kind([:]) == unknown)
}

@Test func doubtLeavesTheUsualDog() {
    #expect(kind(dog(["pug": 0.2])) == unknown)                                       // too weak
    #expect(kind(dog(["pug": 0.5, "chihuahua": 0.45])) == unknown)                    // too close
    #expect(kind(dog(["husky": 0.7]), dog(["dachshund": 0.7])) == unknown)            // the photos disagree
    #expect(kind(dog(["pug": .nan, "husky": .infinity, "corgi": -4])) == unknown)
}

@Test func breedsAndPhotosSupportEachOther() {
    let short = kind(dog(["corgi": 0.3, "dachshund": 0.25]))                          // either way the legs are short
    #expect(short.kind == .dogShortLegged && short.isSure && short.breed == "corgi")
    // One of three photos shows another breed; one hardly shows a dog at all.
    let most = kind(dog(["poodle": 0.7]), dog(["poodle": 0.6]), dog(["schnauzer": 0.5]), dog(["pug": 0.08], dog: 0.08))
    #expect(most.kind == .dogCurly && most.breed == "poodle")
}

@Test func catsAndRabbitsHaveNoBreeds() {
    #expect(PhotoAnalyzer.kind(.cat, labels: [["cat": 0.9, "adult_cat": 0.9]]) == KindGuess(kind: .catUsual, height: 72))
    #expect(PhotoAnalyzer.kind(.rabbit, labels: [["rabbit": 0.9]]) == KindGuess(kind: nil))
}

@Test func anotherSpeciesIsNoticedOnlyWhenClear() {
    func other(_ s: Species, _ photos: [String: Double]...) -> Species? { PhotoAnalyzer.kind(s, labels: photos).otherSpecies }
    #expect(other(.rabbit, dog(["pug": 0.7])) == .dog && other(.dog, ["cat": 0.8]) == .cat && other(.cat, ["rabbit": 0.8], ["dog": 0.06]) == .rabbit)
    #expect(other(.rabbit, ["rabbit": 0.8, "cat": 0.2]) == nil && other(.rabbit, ["cat": 0.45]) == nil)
    #expect(other(.rabbit, ["rabbit": 0.3, "cat": 0.7]) == nil)
    #expect(other(.rabbit, ["cat": 0.95], ["cat": 0.95], ["cat": 0.95], ["rabbit": 0.5]) == nil)       // one photo does show it
    #expect(other(.cat) == nil && other(.cat, ["furniture": 0.9]) == nil)
}

@Test func aShepherdHasDarkEndsUnlessTheyWereSeenLight() {
    func shepherd(_ colors: [CoatRegion: UInt32], _ breed: String = "german_shepherd") -> PetAppearance {
        var r = PhotoReading()
        r.labels = dog([breed: 0.8])
        for (k, h) in colors { r.samples[k] = .init(color: OKLab(PetColor(h)), weight: 1) }
        return PhotoAnalyzer.suggest(.dog, from: [r])
    }
    let tan = shepherd([.back: 0xC99A62])
    #expect(tan.pattern == .points && OKLab(tan.patternColor).L < 0.4)
    let seen = shepherd([.back: 0xC99A62, .ears: 0x4A3A30])
    #expect(seen.pattern == .points && Drawn.off(seen.patternColor, PetColor(0x4A3A30)) < 0.02)
    #expect(shepherd([.back: 0xC99A62, .ears: 0x3A2E2A, .paws: 0xC99A62]).pattern == .solid)        // tan paws
    #expect(shepherd([.back: 0x25232A]).pattern == .solid && shepherd([.back: 0xF5F1EA]).pattern == .solid)
    #expect(shepherd([.back: 0xC99A62], "collie").pattern == .solid && shepherd([.back: 0xC99A62], "beagle").pattern == .solid)
}

@Test func theBreedShapesTheAnimalAndSeenEarsWin() {
    var r = PhotoReading()
    r.labels = dog(["german_shepherd": 0.8])
    let shepherd = PhotoAnalyzer.suggest(.dog, from: [r]), t = BodyKind.dogShepherd.traits
    #expect(shepherd.shape == t.shape && shepherd.ears == .upright && shepherd.fur == t.fur && shepherd.build == t.build)
    #expect(shepherd.kind == .dogShepherd)
    r.ears = .floppy
    #expect(PhotoAnalyzer.suggest(.dog, from: [r]).ears == .floppy && PhotoAnalyzer.suggest(.dog, from: [r]).shape == t.shape)
    // Unclear, or not a dog at all: the usual body, as before.
    r.ears = nil; r.labels = dog(["german_shepherd": 0.2])
    #expect(PhotoAnalyzer.suggest(.dog, from: [r]).kind == .dogMedium)
    r.labels = dog(["german_shepherd": 0.8])
    #expect(PhotoAnalyzer.suggest(.cat, from: [r]).kind == .catUsual && PhotoAnalyzer.suggest(.rabbit, from: [r]).shape == BodyShape())
}

@Test func everyObjectKeepsItsLabels() throws {
    let img = try Drawn.photo(Samples.white), px = try #require(Pixels(img))
    let left = (0..<px.w * px.h).map { $0 % px.w < px.w / 2 }, right = left.map { !$0 }
    var asked: [CGRect] = []
    let scan = PhotoScan(photo: img, px: px, masks: [left, right], poses: []) { asked = $0; return [["pug": 0.9], ["husky": 0.9]] }
    #expect(asked == scan.candidates.map(\.box) && asked.count == 2)
    #expect(scan.reading.labels == ["pug": 0.9] && scan.choosing(1).reading.labels == ["husky": 0.9])
    #expect(scan.reading(with: [PhotoPoint(.back, at: CGPoint(x: 0.3, y: 0.5))]).labels == ["pug": 0.9])
    let whole = PhotoScan(photo: img, px: px, masks: [], poses: []) { asked = $0; return [["cat": 0.9]] }
    #expect(asked == [CGRect(x: 0, y: 0, width: 1, height: 1)] && whole.reading.labels == ["cat": 0.9])
}

@Test func visionKnowsAllBreeds() throws {
    let known = Set(try VNClassifyImageRequest().supportedIdentifiers())
    #expect(PhotoAnalyzer.breeds.filter { !known.contains($0) }.isEmpty && known.isSuperset(of: ["dog", "cat", "adult_cat", "kitten", "rabbit"]))
}

// MARK: Never waiting forever

@Test func aStuckJobIsGivenUp() {
    let d = Deadline(), stuck = DispatchSemaphore(value: 0)
    #expect(d.run(within: 20) { 1 } == 1)
    #expect(d.run(within: 0.05) { stuck.wait(); return 2 } == nil)
    #expect(d.run(within: 20) { 3 } == nil)              // the stuck one is still there: no second one next to it
    stuck.signal()
    var again: Int?
    for _ in 0..<500 where again == nil { again = d.run(within: 20) { 4 }; if again == nil { usleep(10_000) } }
    #expect(again == 4)
}

/// More photos at once than there are threads, which is what Vision's classifier does not survive on its own.
@Test(.timeLimit(.minutes(1))) func manyPhotosAtOnceDoNotHang() async throws {
    let img = try Drawn.photo(Samples.white)
    let done = await withTaskGroup(of: Bool.self) { g in
        for _ in 0..<ProcessInfo.processInfo.activeProcessorCount * 2 {
            g.addTask { (try? PhotoAnalyzer.scan(img, patience: 0.3))?.reading.samples[.back] != nil }
        }
        return await g.reduce(0) { $0 + ($1 ? 1 : 0) }
    }
    #expect(done == ProcessInfo.processInfo.activeProcessorCount * 2)
}

// MARK: Files only

/// ImageIO would fetch a web address. A listener on this Mac tells whether anybody called.
@Test func webAddressesAreNeverOpened() throws {
    let s = socket(AF_INET, SOCK_STREAM, 0)
    defer { close(s) }
    var a = sockaddr_in(), length = socklen_t(MemoryLayout<sockaddr_in>.size)
    a.sin_family = sa_family_t(AF_INET); a.sin_addr.s_addr = inet_addr("127.0.0.1")
    let isListening = withUnsafeMutablePointer(to: &a) { p in
        p.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, length) == 0 && listen(s, 4) == 0 && getsockname(s, $0, &length) == 0 }
    }
    try #require(isListening && fcntl(s, F_SETFL, O_NONBLOCK) == 0)
    let port = UInt16(bigEndian: a.sin_port)
    for scheme in ["http", "https", "ftp"] {
        let url = try #require(URL(string: "\(scheme)://127.0.0.1:\(port)/a.jpg"))
        // Whoever calls waits for an answer that never comes, hence the deadline.
        #expect(Deadline().run(within: 5) { (try? PhotoAnalyzer.load(url)) == nil } == true)
    }
    #expect(accept(s, nil, nil) == -1 && errno == EWOULDBLOCK)
}
