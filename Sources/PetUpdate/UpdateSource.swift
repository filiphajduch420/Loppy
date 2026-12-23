import Foundation

/// Where updates come from and whose signature they need. Addresses are put together here from the version number;
/// none is ever taken from the server's answer.
public struct UpdateSource: Sendable {
    /// Ed25519, base64. The private half is in the owner's keychain (`scripts/sign-update.swift`, `scripts/release.sh`).
    /// As long as this is empty, the app neither looks for updates nor installs any.
    static let ownersKey = "UL6ndj507Q84fOcuasLuycT90RJbIMxOGaQ8K6FtGUY="

    public static let web = URL(string: "https://github.com/filiphajduch420/Loppy")!
    public static let github = UpdateSource(feed: URL(string: "https://api.github.com/repos/filiphajduch420/Loppy/releases/latest")!,
                                            publicKey: ownersKey, folder: nil)

    public let feed: URL
    public let publicKey: String
    /// Tests only: the files lie next to the feed.
    private let folder: URL?

    private init(feed: URL, publicKey: String, folder: URL?) { self.feed = feed; self.publicKey = publicKey; self.folder = folder }

    /// For tests, with a key of their own. Only files and this Mac itself.
    public static func local(feed: URL, publicKey: String) -> UpdateSource? {
        guard isThisMac(feed) else { return nil }
        return UpdateSource(feed: feed, publicKey: publicKey, folder: feed.deletingLastPathComponent())
    }

    public static func imageName(_ v: Version) -> String { "Loppy-v\(v).dmg" }
    public static func signatureName(_ v: Version) -> String { imageName(v) + ".sig" }

    func page(_ tag: String) -> URL { Self.web.appending(path: "releases/tag/\(tag)") }
    func file(_ name: String, tag: String) -> URL {
        folder?.appending(path: name) ?? Self.web.appending(path: "releases/download/\(tag)/\(name)")
    }

    /// GitHub hands downloads over to its storage on another host.
    func mayBeSent(to url: URL) -> Bool {
        if folder != nil { return Self.isThisMac(url) }
        guard url.scheme == "https", url.user == nil, url.port == nil || url.port == 443, let h = url.host()?.lowercased() else { return false }
        return h == "github.com" || h == "api.github.com" || h.hasSuffix(".githubusercontent.com")
    }

    private static func isThisMac(_ url: URL) -> Bool { url.isFileURL || (url.scheme == "http" && url.host() == "127.0.0.1") }
}
