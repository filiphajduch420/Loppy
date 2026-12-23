import CryptoKit
import Foundation
import Testing
@testable import PetUpdate

/// One after the other: they mount disk images.
@Suite(.serialized) struct InstallerTests {
    let f: Fixture
    init() throws { f = try Fixture() }

    /// Preparing must fail in this way and leave the old app as it was.
    private func refuses(_ problem: UpdateProblem, _ s: UpdateSource? = nil, line: SourceLocation = #_sourceLocation) async throws {
        let r = try await f.release(s), i = f.installer(s)
        await #expect(throws: problem, sourceLocation: line) { try await i.prepare(r) }
        #expect(f.installedVersion == "1.0", sourceLocation: line)
    }

    @Test func fullUpdate() async throws {
        try f.publish()
        let i = f.installer()
        #expect(i.obstacle == nil)
        let u = try await i.prepare(f.release())
        #expect(f.installedVersion == "1.0")
        try await i.install(u)
        #expect(f.installedVersion == "1.1")
        i.undo(u)
        #expect(f.installedVersion == "1.0")
        try await i.install(u)
        u.discard()
        #expect(f.installedVersion == "1.1")
        #expect(!FileManager.default.fileExists(atPath: u.folder.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: f.root.appending(path: "Installed").path) == ["Loppy.app"])
        try f.tool("/usr/bin/codesign", "--verify", "--strict", f.app.path)
    }

    /// Opens the dummy app for real, so only on request: LOPPY_TEST_OPEN=1 swift test --filter opensTheNewCopy
    @Test(.enabled(if: ProcessInfo.processInfo.environment["LOPPY_TEST_OPEN"] != nil)) func opensTheNewCopyAfterTheOldOne() async throws {
        try f.publish()
        let i = f.installer(), u = try await i.prepare(f.release()), old = Process(), note = f.root.appending(path: "Installed/started.txt")
        old.executableURL = URL(fileURLWithPath: "/bin/sleep"); old.arguments = ["2"]
        try old.run()
        try await i.install(u)
        try i.openAfterQuitting(arguments: ["--updated"], environment: ["LOPPY_FOLDER": "/a b"], pid: old.processIdentifier)
        try await Task.sleep(for: .seconds(1))
        #expect(!FileManager.default.fileExists(atPath: note.path))
        for _ in 0..<50 where !FileManager.default.fileExists(atPath: note.path) { try await Task.sleep(for: .milliseconds(200)) }
        #expect(try String(contentsOf: note, encoding: .utf8) == "1.1 --updated /a b")
    }

    @Test func someoneElsesSignature() async throws {
        try f.publish()
        try f.sign(f.releases.appending(path: "Loppy-v1.1.dmg"), with: .init())
        try await refuses(.notGenuine)
    }

    @Test func changedFile() async throws {
        try f.publish()
        let u = f.releases.appending(path: "Loppy-v1.1.dmg")
        var d = try Data(contentsOf: u); d[d.count / 2] ^= 1; try d.write(to: u)
        try await refuses(.notGenuine)
    }

    @Test func downgrade() async throws {
        // Refused before anything is downloaded
        for v in ["0.9", "1.0", "1.0.0"] { try f.feed(v); try await refuses(.notGenuine) }
    }

    @Test func linkInsteadOfApp() async throws {
        try f.publish("1.1") { try FileManager.default.createSymbolicLink(at: $0, withDestinationURL: f.app) }
        try await refuses(.notGenuine)
    }

    /// What is looked at once the app is out of a properly signed image.
    @Test func otherAppsAndVersions() throws {
        let i = f.installer(), v = Version("1.1")!
        func problem(_ makes: (URL) throws -> Void) throws -> UpdateProblem? {
            let app = f.root.appending(path: "\(UUID())/Loppy.app")
            try makes(app)
            do throws(UpdateProblem) { try i.check(app, is: v); return nil } catch { return error }
        }
        #expect(try problem { try f.makeApp(at: $0, version: "1.1") } == nil)
        #expect(try problem { try f.makeApp(at: $0, version: "1.1", id: "io.github.filiphajduch420.isnow") } == .notGenuine)
        // A genuine old app offered under a new number
        #expect(try problem { try f.makeApp(at: $0, version: "0.9") } == .notGenuine)
        #expect(try problem { try f.makeApp(at: $0, version: "1.1"); try f.tool("/usr/bin/codesign", "--remove-signature", $0.path) } == .notGenuine)
        #expect(try problem {
            try f.makeApp(at: $0, version: "1.1")
            let h = try FileHandle(forWritingTo: $0.appending(path: "Contents/MacOS/Loppy"))
            try h.seekToEnd(); try h.write(contentsOf: Data([1, 2, 3])); try h.close()
        } == .notGenuine)
        #expect(try problem { try f.makeApp(at: $0, version: "1.1", system: "99.0") } == .needsSystem("99.0"))
    }

    @Test func changedWhileWaiting() async throws {
        try f.publish()
        let i = f.installer(), u = try await i.prepare(f.release())
        try Data("x".utf8).write(to: u.app.appending(path: "Contents/Info.plist"))
        await #expect(throws: UpdateProblem.notGenuine) { try await i.install(u) }
        #expect(f.installedVersion == "1.0")
        u.discard()
        await #expect(throws: UpdateProblem.notGenuine) { try await i.install(u) }
        #expect(f.installedVersion == "1.0")
    }

    @Test func placesThatCannotBeWritten() async throws {
        try f.publish()
        let i = f.installer(), u = try await i.prepare(f.release()), folder = f.root.appending(path: "Installed").path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        #expect(i.obstacle == .noPermission)
        await #expect(throws: UpdateProblem.replacing("Permission denied")) { try await i.install(u) }
        #expect(f.installedVersion == "1.0")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder)
        u.discard()
    }

    @Test func copiesThatDoNotUpdate() throws {
        func obstacle(_ app: URL, _ s: UpdateSource) -> Installer.Obstacle? {
            Installer(bundle: app, bundleID: Fixture.bundleID, current: Version("1.0")!, source: s).obstacle
        }
        #expect(obstacle(f.app, .local(feed: f.source.feed, publicKey: "")!) == .notUpdatable)
        #expect(obstacle(f.app.appending(path: "Contents/MacOS/Loppy"), f.source) == .notUpdatable)
        let built = f.root.appending(path: "Built/Loppy.app")
        try f.makeApp(at: built, version: "1.0")
        let info = built.appending(path: "Contents/Info.plist"), d = try #require(NSMutableDictionary(contentsOf: info))
        d.removeObject(forKey: Installer.releaseMark); try d.write(to: info)
        #expect(obstacle(built, f.source) == .notUpdatable)
        let moved = f.root.appending(path: "AppTranslocation/x/Loppy.app")
        try f.makeApp(at: moved, version: "1.0")
        #expect(obstacle(moved, f.source) == .temporaryPlace)
    }

    // MARK: Over the network

    private func serve(_ change: @escaping @Sendable (String, inout Server.Reply) -> Void = { _, _ in }) async throws -> Server {
        let folder = f.releases
        return try await Server { path, _ in
            var r = (try? Data(contentsOf: folder.appending(path: path))).map { Server.Reply(200, $0) } ?? Server.Reply(404)
            change(path, &r)
            return r
        }
    }

    @Test func overHTTP() async throws {
        try f.publish()
        let s = try await serve(), source = f.source(s.feed), seen = Seen()
        let u = try await f.installer(source).prepare(f.release(source)) { seen.add($0) }
        #expect(u.version == Version("1.1"))
        #expect(seen.last == 1)
        u.discard()
    }

    @Test func interruptedDownload() async throws {
        try f.publish()
        let s = try await serve { p, r in if p.hasSuffix(".dmg") { r.body = r.body.prefix(r.body.count / 2) } }, source = f.source(s.feed)
        let r = try await f.release(source)
        do { _ = try await f.installer(source).prepare(r); Issue.record("installed half a file") }
        catch { guard case .network = error else { Issue.record("\(error)"); return } }
        #expect(f.installedVersion == "1.0")
    }

    @Test func tooLarge() async throws {
        try f.publish()
        for announced in [true, false] {
            let s = try await serve { p, r in
                guard p.hasSuffix(".sig") else { return }
                r.body = Data(count: 5_000_000); r.length = announced ? r.body.count : nil
            }
            try await refuses(.notGenuine, f.source(s.feed))
        }
    }

    @Test func sentElsewhere() async throws {
        try f.publish()
        for (to, problem) in [("https://evil.example/x", UpdateProblem.answer), ("http://localhost:1/x", .answer)] {
            let s = try await serve { p, r in if p.hasSuffix(".dmg") { r = .init(302, headers: ["Location": to]) } }
            try await refuses(problem, f.source(s.feed))
        }
    }

    @Test func missingFiles() async throws {
        try f.publish()
        let s = try await serve { p, r in if p.hasSuffix(".sig") { r = .init(404) } }
        try await refuses(.incomplete, f.source(s.feed))
        try Fixture.answer("1.1", assets: ["Loppy-v1.1.dmg"]).write(to: f.releases.appending(path: "latest.json"))
        try await refuses(.incomplete)
    }

    @Test func theFeed() async throws {
        let s = try await Server { p, request in
            #expect(!request.contains("CFNetwork") && !request.contains("Darwin") && !request.lowercased().contains("cookie"))
            #expect(request.contains("User-Agent: Loppy\r\n") && request.contains("Accept-Language: en\r\n"))
            if request.contains("If-None-Match: \"a\"") { return .init(304) }
            return .init(200, Fixture.answer("1.1"), headers: ["ETag": "\"a\""])
        }
        guard case .fresh(_, let etag) = try await f.source(s.feed).ask(etag: nil) else { Issue.record("no answer"); return }
        #expect(etag == "\"a\"")
        guard case .notModified = try await f.source(s.feed).ask(etag: etag) else { Issue.record("asked in vain"); return }
        // A private repository
        let none = try await Server { _, _ in .init(404, Data(#"{"message": "Not Found"}"#.utf8)) }
        guard case .nothing = try await f.source(none.feed).ask(etag: nil) else { Issue.record("not quiet"); return }
        let busy = try await Server { _, _ in .init(403) }
        await #expect(throws: UpdateProblem.server(403)) { try await f.source(busy.feed).ask(etag: nil) }
    }
}

private final class Seen: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0.0
    func add(_ v: Double) { lock.withLock { value = v } }
    var last: Double { lock.withLock { value } }
}
