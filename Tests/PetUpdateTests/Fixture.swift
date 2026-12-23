import CryptoKit
import Foundation
import Synchronization
@testable import PetUpdate

/// An installed dummy app 1.0 and a folder with a release, all in a scratch folder and with a key made up on the spot.
final class Fixture {
    static let bundleID = "io.github.filiphajduch420.loppy.test"
    let root: URL
    static let key = Curve25519.Signing.PrivateKey()
    var key: Curve25519.Signing.PrivateKey { Self.key }
    var app: URL { root.appending(path: "Installed/Loppy.app") }
    var releases: URL { root.appending(path: "releases") }

    init() throws {
        root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appending(path: "loppy-update-test-\(UUID())", directoryHint: .isDirectory)
        for f in ["Installed", "releases"] { try FileManager.default.createDirectory(at: root.appending(path: f), withIntermediateDirectories: true) }
        try makeApp(at: app, version: "1.0")
    }
    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.appending(path: "Installed").path)
        try? FileManager.default.removeItem(at: root)
    }

    var source: UpdateSource { source(releases.appending(path: "latest.json")) }
    func source(_ feed: URL) -> UpdateSource { .local(feed: feed, publicKey: key.publicKey.rawRepresentation.base64EncodedString())! }
    func installer(_ s: UpdateSource? = nil) -> Installer {
        Installer(bundle: app, bundleID: Self.bundleID, current: Version("1.0")!, source: s ?? source)
    }

    /// A real program: when it is opened, it leaves its version next to itself.
    func makeApp(at url: URL, version: String, id: String = Fixture.bundleID, system: String = "26.0", signed: Bool = true) throws {
        let macOS = url.appending(path: "Contents/MacOS")
        try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": id, "CFBundleShortVersionString": version, "CFBundleExecutable": "Loppy",
                                   "CFBundlePackageType": "APPL", "LSMinimumSystemVersion": system, "LSUIElement": true, Installer.releaseMark: true]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: url.appending(path: "Contents/Info.plist"))
        let c = root.appending(path: "main.c")
        try """
            #include <stdio.h>
            #include <stdlib.h>
            #include <string.h>
            int main(int n, char **a) {
                char p[4096]; snprintf(p, sizeof p, "%s", a[0]);
                char *e = strstr(p, "/Loppy.app/"); if (!e) return 1;
                strcpy(e, "/started.txt");
                FILE *f = fopen(p, "w"); if (!f) return 1;
                fprintf(f, "\(version) %s %s", n > 1 ? a[1] : "", getenv("LOPPY_FOLDER") ? getenv("LOPPY_FOLDER") : "");
                fclose(f); return 0;
            }
            """.write(to: c, atomically: true, encoding: .utf8)
        try tool("/usr/bin/clang", "-o", macOS.appending(path: "Loppy").path, c.path)
        if signed { try tool("/usr/bin/codesign", "--force", "--sign", "-", url.path) }
    }

    /// Packs an app the way scripts/release.sh does and publishes it as `version`.
    func publish(_ version: String, app makes: (URL) throws -> Void) throws {
        let folder = root.appending(path: "packing-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try makes(folder.appending(path: "Loppy.app"))
        let image = releases.appending(path: "Loppy-v\(version).dmg")
        try tool("/usr/bin/hdiutil", "create", "-quiet", "-volname", "Loppy test", "-srcfolder", folder.path, "-ov", "-format", "UDZO", image.path)
        try sign(image, with: key)
        try feed(version)
    }
    /// A proper 1.1. Making an image takes seconds, so the tests share one.
    func publish() throws {
        try Self.proper.withLock { p in
            if p.isEmpty {
                try publish("1.1") { try makeApp(at: $0, version: "1.1") }
                p = try ["", ".sig"].map { try Data(contentsOf: releases.appending(path: "Loppy-v1.1.dmg" + $0)) }
            } else {
                for (d, end) in zip(p, ["", ".sig"]) { try d.write(to: releases.appending(path: "Loppy-v1.1.dmg" + end)) }
                try feed("1.1")
            }
        }
    }
    private static let proper = Mutex<[Data]>([])

    func sign(_ image: URL, with k: Curve25519.Signing.PrivateKey) throws {
        try (k.signature(for: Data(contentsOf: image)).base64EncodedString() + "\n").write(to: URL(fileURLWithPath: image.path + ".sig"), atomically: true, encoding: .utf8)
    }
    func feed(_ version: String) throws {
        try Self.answer(version).write(to: releases.appending(path: "latest.json"))
    }
    static func answer(_ version: String, assets: [String]? = nil) -> Data {
        let names = assets ?? ["Loppy-v\(version).dmg", "Loppy-v\(version).dmg.sig", "Loppy-v\(version).dmg.sha256"]
        let a: [String: Any] = ["tag_name": "v\(version)", "body": "## New\n- **Better** ears", "draft": false, "prerelease": false,
                                "assets": names.map { ["name": $0, "browser_download_url": "https://evil.example/\($0)"] }]
        return try! JSONSerialization.data(withJSONObject: a)
    }

    func release(_ s: UpdateSource? = nil) async throws -> Release {
        guard case .fresh(let d, _) = try await (s ?? source).ask(etag: nil), let r = Release(d, from: s ?? source) else { throw UpdateProblem.answer }
        return r
    }
    var installedVersion: String? {
        NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
    }

    func tool(_ path: String, _ arguments: String...) throws {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: path); p.arguments = arguments; p.standardError = out; p.standardOutput = out
        try p.run()
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        struct Failed: Error { let text: String }
        if p.terminationStatus != 0 { throw Failed(text: path + ": " + text) }
    }
}
