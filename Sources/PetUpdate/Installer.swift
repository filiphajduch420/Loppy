import CryptoKit
import Foundation
import Security

/// A new version, checked and ready next to the running app.
public struct StagedUpdate: Sendable {
    public let version: Version
    let app: URL
    /// Holds everything this update has put on the disk.
    let folder: URL
    public func discard() { try? FileManager.default.removeItem(at: folder) }
}

/// Downloads, checks and swaps the app. Nothing from the download is ever run or opened before its signature is checked.
public struct Installer: Sendable {
    /// Why this copy can't be replaced.
    public enum Obstacle: Sendable {
        /// Built from source, not in an app bundle, or a release without a key: no updates at all.
        case notUpdatable
        /// On the disk image, or somewhere macOS put it because it was never moved.
        case temporaryPlace
        case noPermission
    }

    /// Set in Info.plist by `scripts/release.sh`, so a copy built from source never replaces itself.
    public static let releaseMark = "LoppyRelease"
    static let limit = 100_000_000

    let bundle: URL, bundleID: String, current: Version, source: UpdateSource

    public init(bundle: URL, bundleID: String, current: Version, source: UpdateSource) {
        self.bundle = bundle.resolvingSymlinksInPath(); self.bundleID = bundleID; self.current = current; self.source = source
    }

    public var obstacle: Obstacle? {
        guard bundle.pathExtension == "app", !source.publicKey.isEmpty,
              info(bundle)?[Self.releaseMark] as? Bool == true else { return .notUpdatable }
        let readOnly = (try? bundle.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly ?? true
        if readOnly || bundle.path.contains("/AppTranslocation/") { return .temporaryPlace }
        let places = [bundle.deletingLastPathComponent(), bundle, bundle.appending(path: "Contents")]
        return places.allSatisfy { FileManager.default.isWritableFile(atPath: $0.path) } ? nil : .noPermission
    }

    // MARK: Getting it

    @concurrent public func prepare(_ r: Release, progress: (@Sendable (Double) -> Void)? = nil) async throws(UpdateProblem) -> StagedUpdate {
        guard r.version > current else { throw .notGenuine }
        guard r.isComplete else { throw .incomplete }
        let folder = try makeFolder()
        do {
            let image = folder.appending(path: "update.dmg"), signature = folder.appending(path: "update.sig")
            try await source.download(r.signature, to: signature, limit: 1000)
            try await source.download(r.image, to: image, limit: Self.limit, progress: progress)
            try checkSignature(of: image, with: signature)
            let app = try copyApp(from: image, into: folder)
            try? FileManager.default.removeItem(at: image)
            try check(app, is: r.version)
            return StagedUpdate(version: r.version, app: app, folder: folder)
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    /// Readable for this user only, and on the same disk as the app, so that the swap at the end is a mere renaming.
    private func makeFolder() throws(UpdateProblem) -> URL {
        do {
            let f = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: bundle, create: true)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: f.path)
            return f
        } catch { throw .replacing(error.localizedDescription) }
    }

    /// The owner's signature covers every byte of the image.
    private func checkSignature(of image: URL, with signature: URL) throws(UpdateProblem) {
        guard let k = Data(base64Encoded: source.publicKey), let key = try? Curve25519.Signing.PublicKey(rawRepresentation: k),
              let text = try? String(contentsOf: signature, encoding: .utf8),
              let s = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let bytes = try? Data(contentsOf: image, options: .mappedIfSafe), key.isValidSignature(s, for: bytes) else { throw .notGenuine }
    }

    private func copyApp(from image: URL, into folder: URL) throws(UpdateProblem) -> URL {
        let mount = folder.appending(path: "image"), app = folder.appending(path: "Loppy.app")
        do { try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: false) } catch { throw .replacing(error.localizedDescription) }
        // -nobrowse: neither the Finder nor the desktop shows it.
        guard run("/usr/bin/hdiutil", ["attach", image.path, "-readonly", "-nobrowse", "-noautoopen", "-quiet", "-mountpoint", mount.path])
        else { throw .notGenuine }
        defer { if !run("/usr/bin/hdiutil", ["detach", mount.path, "-quiet"]) { _ = run("/usr/bin/hdiutil", ["detach", mount.path, "-force", "-quiet"]) } }
        let source = mount.appending(path: "Loppy.app")
        let v = try? source.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard v?.isDirectory == true, v?.isSymbolicLink != true else { throw .notGenuine }
        do { try FileManager.default.copyItem(at: source, to: app) } catch { throw .replacing(error.localizedDescription) }
        return app
    }

    /// It must be this app in exactly the announced version, whole, and able to run on this Mac.
    func check(_ app: URL, is version: Version) throws(UpdateProblem) {
        guard version > current, let i = info(app), i["CFBundleIdentifier"] as? String == bundleID,
              (i["CFBundleShortVersionString"] as? String).flatMap(Version.init) == version, isIntact(app) else { throw .notGenuine }
        if let needed = i["LSMinimumSystemVersion"] as? String, let n = Version(needed) {
            let s = ProcessInfo.processInfo.operatingSystemVersion
            if let mine = Version("\(s.majorVersion).\(s.minorVersion).\(s.patchVersion)"), mine < n { throw .needsSystem(needed) }
        }
        #if arch(arm64)
        let mine = NSBundleExecutableArchitectureARM64
        #else
        let mine = NSBundleExecutableArchitectureX86_64
        #endif
        guard Bundle(url: app)?.executableArchitectures?.contains(NSNumber(value: mine)) == true else { throw .otherMac }
    }

    /// The code signature. The app is signed ad hoc, so this proves that nothing is broken, not who made it.
    private func isIntact(_ app: URL) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return false }
        return SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode), nil) == errSecSuccess
    }

    /// Read from the disk each time; Bundle would remember the old one.
    private func info(_ app: URL) -> [String: Any]? {
        guard let d = try? Data(contentsOf: app.appending(path: "Contents/Info.plist")) else { return nil }
        return try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any]
    }

    // MARK: Putting it in place

    /// Afterwards the old app lies in the update's folder. Doing the same again brings it back.
    @concurrent public func install(_ u: StagedUpdate) async throws(UpdateProblem) {
        // It may have waited for hours.
        try check(u.app, is: u.version)
        try swap(u)
    }

    public func undo(_ u: StagedUpdate) { try? swap(u) }

    private func swap(_ u: StagedUpdate) throws(UpdateProblem) {
        // Both change places in one step: there is no moment without an app.
        if renamex_np(u.app.path, bundle.path, UInt32(RENAME_SWAP)) == 0 { return }
        guard errno == ENOTSUP else { throw .replacing(String(cString: strerror(errno))) }
        // Disks that can't do that: two steps, and the first is taken back when the second fails.
        let fm = FileManager.default, aside = u.folder.appending(path: "old.app")
        do {
            try fm.moveItem(at: bundle, to: aside)
            do { try fm.moveItem(at: u.app, to: bundle) } catch { try fm.moveItem(at: aside, to: bundle); throw error }
            try fm.moveItem(at: aside, to: u.app)
        } catch { throw .replacing(error.localizedDescription) }
    }

    /// Opens the app in the background once this process is gone, and not before: only one copy may use the animal.
    public func openAfterQuitting(arguments: [String], environment: [String: String] = [:], pid: Int32 = getpid()) throws(UpdateProblem) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        // A minute at most. Right after quitting macOS sometimes still believes in the old copy, hence the second try.
        p.arguments = ["-c", """
            pid=$1; shift; i=0
            while kill -0 "$pid" 2>/dev/null; do i=$((i+1)); [ $i -gt 300 ] && exit 1; sleep 0.2; done
            /usr/bin/open -g "$@" || { sleep 2; /usr/bin/open -g "$@"; }
            """, "loppy-update", String(pid)] + environment.flatMap { ["--env", "\($0)=\($1)"] } + [bundle.path, "--args"] + arguments
        p.standardInput = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { throw .replacing(error.localizedDescription) }
    }

    private func run(_ tool: String, _ arguments: [String]) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool); p.arguments = arguments
        p.standardInput = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return false }
        p.waitUntilExit()
        return p.terminationStatus == 0
    }
}
