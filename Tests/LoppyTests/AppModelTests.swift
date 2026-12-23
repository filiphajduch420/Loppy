import AppKit
import PetArt
import PetCore
import Testing
@testable import PetDesktop
@testable import Loppy

@Suite(.serialized) @MainActor struct AppModelTests {
    // MARK: Saving

    /// S3: a crash loses at most five minutes.
    @Test func savesOftenEnough() throws {
        let b = Bench(); b.model.start(); try b.adopt()
        for _ in 0..<90 {
            b.live(minutes: 1)
            let now = try #require(b.model.pet?.life.vitals.food), then = try #require(b.disk?.life.vitals.food)
            let fiveMinutes: Double = 100.0 / (8 * 60) * 5
            #expect(then - now <= fiveMinutes + 0.001)
        }
        #expect(b.pet.life.vitals.food < 82)
    }

    @Test(arguments: [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, Notification.Name("com.apple.screenIsLocked")])
    func savesBeforeSleepAndLock(_ n: Notification.Name) throws {
        let b = Bench(); b.model.start(); try b.adopt()
        b.live(minutes: 1)
        #expect(b.disk?.life.vitals.food == 100)
        (n.rawValue.hasPrefix("com.apple") ? b.distributed : b.workspace).post(name: n, object: nil)
        #expect(b.disk!.life == b.pet.life && b.disk!.life.vitals.food < 100)
    }

    @Test func savesWhenQuitting() throws {
        let b = Bench(); b.model.start(); try b.adopt()
        b.live(minutes: 2)
        b.pet.change { $0.name = "Typed just now" }
        b.model.settle()                                // what applicationWillTerminate calls
        #expect(b.disk?.name == "Typed just now" && b.disk?.life == b.pet.life)
    }

    @Test func triesAgainWhenSavingFails() async throws {
        let b = Bench(); b.model.start(); try b.adopt()
        try b.setWritable(false)
        b.pet.change { $0.name = "New" }
        #expect(await eventually { b.model.saveProblem != nil })
        #expect(b.model.pet?.saved.name == "New" && b.disk?.name == "Bob")
        #expect(b.model.pets.count == 1)
        try b.setWritable(true)
        b.live(minutes: 1)
        #expect(b.model.saveProblem == nil && b.disk?.name == "New")
    }

    // MARK: Files that can't be used

    @Test func keepsABrokenFile() throws {
        let b = Bench()
        try FileManager.default.createDirectory(at: b.store.folder, withIntermediateDirectories: true)
        try Data("not a pet".utf8).write(to: b.store.file)
        b.launch()
        guard case .broken(let kept) = b.model.trouble else { Issue.record("\(String(describing: b.model.trouble))"); return }
        #expect(try Data(contentsOf: kept) == Data("not a pet".utf8))
        #expect(b.model.greets && b.model.canAdopt)
        try b.adopt()
        #expect(b.model.trouble == nil && b.disk(2)?.name == "Bob" && FileManager.default.fileExists(atPath: kept.path))
    }

    @Test(arguments: [true, false]) func leavesNewerAndUnreadableFilesAlone(_ newer: Bool) throws {
        let b = Bench(); try b.adopt()
        let data = newer ? Data(#"{"version": 99, "name": "From the future"}"#.utf8) : try Data(contentsOf: b.store.file)
        try data.write(to: b.store.file)
        if !newer { try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: b.store.file.path) }
        b.launch(); b.model.start()
        #expect(b.model.trouble == (newer ? .newer : .unreadable) && b.model.pets.isEmpty && !b.model.canAdopt && !b.model.greets)
        try b.adopt("Other"); b.model.settle()
        #expect(b.model.pets.isEmpty)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: b.store.file.path)
        #expect(try Data(contentsOf: b.store.file) == data)
    }

    @Test func explainsWhatWentWrong() {
        let m = AppModel(preview: [])
        let all = [m.explain(PetStore.Failure.newer), m.explain(PetStore.Failure.unreadable), m.explain(CocoaError(.fileWriteOutOfSpace))]
        #expect(Set(all).count == 3 && all.allSatisfy { !$0.contains("Failure") })
    }

    // MARK: Another animal

    @Test func livesWithOthers() throws {
        let b = Bench(); b.model.start(); try b.adopt("Old")
        let old = b.pet
        try b.model.adopt(name: "New", look: Samples.standard(.rabbit), height: 100, showsName: true, mode: .immortal)
        let new = b.pet
        #expect(b.model.pets.map(\.saved.name) == ["Old", "New"] && new !== old)
        #expect(b.disk(1)?.name == "Old" && b.disk(2)?.height == 100 && new.controller?.height == 100)
        #expect(old.controller !== new.controller && old.controller?.hidden == false && new.controller?.hidden == false)
        b.model.select(old)
        b.launch(); b.model.start()
        #expect(b.model.pets.map(\.saved.name) == ["Old", "New"] && b.pet.saved.name == "Old")
    }

    @Test func eachHasItsOwnLife() throws {
        let b = Bench(); b.model.start()
        try b.adopt("Hungry"); try b.adopt("Fed"); try b.adopt("Immortal", mode: .immortal)
        let p = b.model.pets
        while p[0].alerts.isEmpty { b.live(minutes: 30); b.model.serve(.food, to: p[1]); b.model.serve(.water, to: p[1]) }
        #expect(p[1].alerts.isEmpty && p[2].life.vitals.food == 100 && b.model.needsCare)
        for _ in 0..<60 where !p[0].isDead { b.live(minutes: 30); b.model.serve(.food, to: p[1]); b.model.serve(.water, to: p[1]) }
        #expect(p[0].isDead && p[0].controller?.isDead == true && !p[1].isDead && p[1].controller?.isDead == false)
        #expect(b.disk(1)?.life.isDead == true && b.disk(2)?.life.isDead == false)
        b.model.revive(p[0])
        #expect(!p[0].isDead)
    }

    @Test func deletesOnlyOne() async throws {
        let b = Bench(); b.model.start(); try b.adopt("A"); try b.adopt("B"); try b.adopt("C")
        let gone = b.model.pets[1]
        weak var figure = gone.controller
        gone.change { $0.name = "Not saved yet" }
        try b.model.delete(gone)
        #expect(b.model.pets.map(\.saved.name) == ["A", "C"] && b.disk(2) == nil && figure?.hidden != false)
        try await Task.sleep(for: .milliseconds(600))
        b.model.settle(); b.live(minutes: 10)
        #expect(b.disk(2) == nil && b.home.numbers == [1, 3])
        #expect(await eventually(2) { figure == nil })                 // its windows and timers went with it
        try b.adopt("D")
        #expect(b.disk(4)?.name == "D")
        for p in b.model.pets { try b.model.delete(p) }
        #expect(b.model.pet == nil && b.model.canAdopt && b.home.numbers.isEmpty)
    }

    @Test func thereIsALimit() throws {
        let b = Bench(); b.model.start()
        for i in 0..<AppModel.limit { #expect(b.model.canAdd); try b.adopt("\(i)") }
        #expect(!b.model.canAdd)
        try b.adopt("One too many")
        #expect(b.model.pets.count == AppModel.limit)
    }

    /// One bad file does not take the others away, and nothing is ever written over it.
    @Test func aBadFileStaysAlone() throws {
        let b = Bench(); try b.adopt("A"); try b.adopt("B")
        let future = Data(#"{"version": 99}"#.utf8)
        try future.write(to: b.home.store(2).file)
        b.launch(); b.model.start()
        #expect(b.model.trouble == .newer && b.model.pets.map(\.saved.name) == ["A"] && b.model.canAdd)
        try b.adopt("C")
        #expect(b.disk(3)?.name == "C")
        #expect(try Data(contentsOf: b.home.store(2).file) == future)
    }

    /// Two do not start in the same place, and called together they do not end in the same place.
    @Test func comeInApart() throws {
        let b = Bench(); b.model.start()
        for i in 0..<AppModel.limit { try b.adopt("\(i)") }
        let x = b.model.pets.map { $0.controller!.brain.position.x }.sorted()
        #expect(zip(x, x.dropFirst()).allSatisfy { $1 - $0 > 50 })
    }

    /// The Edit window of an animal that was deleted meanwhile.
    @Test func ignoresChangesOfADeletedAnimal() async throws {
        let b = Bench(); b.model.start(); try b.adopt("Old"); try b.adopt("New", Samples.standard(.rabbit))
        let old = b.model.pets[0]
        old.tryOut(Samples.standard(.dog), height: 120)
        try b.model.delete(old)
        old.setLook(Samples.standard(.cat), height: 50); old.tryOut(Samples.standard(.cat))
        try await Task.sleep(for: .milliseconds(600))
        b.model.settle()
        #expect(b.disk(1) == nil && b.disk(2)?.name == "New" && b.disk(2)?.appearance.species == .rabbit)
    }

    /// Size and name come from Settings while a look is tried in Edit.
    @Test func otherChangesKeepTheTrial() async throws {
        let b = Bench(); b.model.start(); try b.adopt()
        let tried = Samples.all(.cat)[1]
        b.pet.tryOut(tried, height: 90)
        #expect(await eventually { b.controller?.height == 90 && b.controller?.shownLook == tried })
        b.pet.change { $0.name = "Other"; $0.showsName = true }
        #expect(b.controller?.shownLook == tried && b.controller?.height == 90)
        b.pet.setHeight(60)
        #expect(b.controller?.shownLook == tried && b.controller?.height == 60)
        b.pet.tryOut(nil)
        #expect(await eventually { b.controller?.shownLook == b.pet.saved.appearance })
        #expect(b.controller?.height == 60)
    }

    // MARK: Life

    @Test func pauseStopsTime() throws {
        let b = Bench(); b.model.start(); try b.adopt()
        b.live(minutes: 30)
        b.model.setPaused(true)
        let then = b.pet.life
        b.live(minutes: 600)
        #expect(b.pet.life == then && b.controller?.paused == true)
        b.model.setPaused(false); b.live(minutes: 1)
        #expect(b.pet.life != then && b.controller?.paused == false)
    }

    @Test func weakensDiesAndComesBack() throws {
        let b = Bench(); b.model.start(); try b.adopt()
        var weak = false
        for _ in 0..<60 where !b.pet.isDead {
            b.live(minutes: 30)
            #expect(b.controller?.isWeak == b.pet.life.isWeak && b.controller?.isDead == b.pet.isDead)
            weak = weak || b.controller!.isWeak
        }
        #expect(weak && b.pet.isDead && b.disk?.life.isDead == true)
        b.model.serve(.food, to: b.pet)
        #expect(b.pet.isDead)
        b.model.revive(b.pet)
        #expect(!b.pet.isDead && b.controller?.isDead == false && b.disk?.life.isDead == false)
    }

    // MARK: Starting again

    @Test func remembersPauseHideAndPlace() throws {
        let b = Bench(); b.model.start(); try b.adopt()
        #expect(!b.model.staysInFront)
        b.model.setPaused(true); b.model.setHidden(true); b.model.setStaysInFront(true)
        #expect(b.controller?.staysInFront == true)
        b.launch(); b.model.start()
        #expect(b.model.paused && b.model.hidden && b.model.staysInFront && b.controller?.hidden == true && b.controller?.paused == true)
        #expect(b.controller?.staysInFront == true)
        let then = b.pet.life
        b.live(minutes: 60); #expect(b.pet.life == then)
        b.model.call(b.model.pets)
        #expect(!b.model.paused && !b.model.hidden)
        b.launch(); b.model.start()
        #expect(!b.model.paused && !b.model.hidden && b.controller?.hidden == false)
        b.model.setPaused(true)
        try b.adopt("New")
        b.launch(); #expect(!b.model.paused && b.model.staysInFront)
    }

    /// Files written before a setting existed.
    @Test func missingSettingsAreOff() throws {
        let b = Bench(); try b.adopt()
        try Data(#"{"paused": true}"#.utf8).write(to: b.folder.appending(path: AppModel.stateFile))
        b.launch()
        #expect(b.model.paused && !b.model.hidden && !b.model.staysInFront)
    }

    @Test func greetsOnlyOnce() throws {
        let b = Bench()
        #expect(b.model.greets); b.model.start()
        b.launch(); #expect(!b.model.greets)
        try b.adopt(); b.launch(); #expect(!b.model.greets)
    }

    @Test func relaunchesOnce() throws {
        let b = Bench(); b.model.start(); try b.adopt()
        var opened: [@MainActor (Bool) -> Void] = []
        b.model.openCopy = { opened.append($0) }
        b.pet.change { $0.name = "Saved first" }
        b.model.relaunch(); b.model.relaunch()
        #expect(opened.count == 1 && b.disk?.name == "Saved first")
        // The file belongs to the new copy now.
        try b.store.save(SavedPet(name: "From the new copy", appearance: Samples.standard(.dog)))
        b.model.serve(.food, to: b.pet); b.pet.setHeight(100); b.model.settle(); try b.model.delete(b.pet)
        #expect(b.disk?.name == "From the new copy")
        opened[0](false)                                // it could not be started
        #expect(!b.model.isRelaunching && b.controller?.hidden == false)
        FolderLock.current?.release(); FolderLock.current = nil
    }

    @Test func languageFollowsTheFirstOne() {
        #expect(AppLanguage.needsEnglish(chosen: false, system: ["de-DE", "cs-CZ"]))
        #expect(AppLanguage.needsEnglish(chosen: false, system: ["sk", "cs"]))
        #expect(!AppLanguage.needsEnglish(chosen: false, system: ["cs-CZ", "en-US"]))
        #expect(!AppLanguage.needsEnglish(chosen: true, system: ["de-DE", "cs-CZ"]))
        #expect(!AppLanguage.needsEnglish(chosen: false, system: []))
    }
}

@MainActor struct FolderLockTests {
    @Test func oneCopyPerFolder() throws {
        let a = FileManager.default.temporaryDirectory.appending(path: "loppy-lock-\(UUID().uuidString)"), other = a.appending(path: "other")
        defer { try? FileManager.default.removeItem(at: a) }
        guard case .taken(let first) = FolderLock.take(a) else { Issue.record("not taken"); return }
        guard case .busy = FolderLock.take(a, patience: 0.2) else { Issue.record("taken twice"); return }
        guard case .taken = FolderLock.take(other) else { Issue.record("another folder is another lock"); return }
        // The relaunched copy waits for the old one.
        first.release()
        let old = open(a.appending(path: "lock").path, O_RDWR)
        #expect(flock(old, LOCK_EX | LOCK_NB) == 0)
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { close(old) }
        guard case .taken = FolderLock.take(a, patience: 2) else { Issue.record("not free again"); return }
    }

    @Test func withoutAFolderThereIsNothingToProtect() {
        guard case .impossible = FolderLock.take(URL(fileURLWithPath: "/dev/null/nowhere")) else { Issue.record("expected no lock"); return }
    }
}
