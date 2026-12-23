import Foundation

/// Dotted numbers: 1.10 is newer than 1.9, and 1.2 is the same as 1.2.0.
public struct Version: Comparable, Sendable, CustomStringConvertible {
    public let description: String
    private let parts: [Int]

    public init?(_ s: String) {
        let p = s.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(p.count), p.allSatisfy({ (1...6).contains($0.count) && $0.allSatisfy { ("0"..."9").contains($0) } }) else { return nil }
        description = s
        var n = p.compactMap { Int($0) }
        while n.count > 1, n.last == 0 { n.removeLast() }
        parts = n
    }
    public static func == (a: Version, b: Version) -> Bool { a.parts == b.parts }
    public static func < (a: Version, b: Version) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
}

/// A published version, read from the answer of GitHub (or of the test feed).
public struct Release: Equatable, Sendable {
    public let version: Version
    public let notes: String
    public let page: URL
    /// Both files are there. While a release is being uploaded one can be missing.
    public let isComplete: Bool
    let image, signature: URL

    /// nil for drafts, previews and anything that doesn't make sense.
    public init?(_ data: Data, from source: UpdateSource) {
        struct Answer: Decodable {
            struct Asset: Decodable { let name: String }
            let tag_name: String, body: String?, draft: Bool?, prerelease: Bool?, assets: [Asset]?
        }
        guard let a = try? JSONDecoder().decode(Answer.self, from: data), a.draft != true, a.prerelease != true,
              let v = Version(a.tag_name.hasPrefix("v") ? String(a.tag_name.dropFirst()) : a.tag_name) else { return nil }
        version = v
        notes = a.body ?? ""
        page = source.page(a.tag_name)
        image = source.file(UpdateSource.imageName(v), tag: a.tag_name)
        signature = source.file(UpdateSource.signatureName(v), tag: a.tag_name)
        isComplete = Set([UpdateSource.imageName(v), UpdateSource.signatureName(v)]).isSubset(of: (a.assets ?? []).map(\.name))
    }

    public init(version: Version, notes: String) {      // for pictures of the windows
        self.version = version; self.notes = notes; isComplete = true
        page = UpdateSource.web; image = page; signature = page
    }
}

public enum UpdateProblem: Error, Equatable, Sendable {
    /// In the system's own words.
    case network(String)
    case server(Int)
    /// The answer makes no sense.
    case answer
    /// The image or its signature is not there (yet).
    case incomplete
    /// Not signed by the owner, changed, too large, or not the app and version it claims to be.
    case notGenuine
    case needsSystem(String)
    case otherMac
    /// The app could not be put in place of the old one.
    case replacing(String)
    /// The animal is not on the disk; quitting now would lose something.
    case unsaved
}

/// The Markdown of the release notes as plain lines. Links are left out: nobody has signed the notes.
public enum ReleaseNotes {
    public enum Kind: Sendable { case heading, bullet, text }
    public struct Line: Identifiable, Sendable { public let id: Int; public let kind: Kind; public let text: String }

    public static func lines(_ markdown: String) -> [Line] {
        var out: [(Kind, String)] = [], isCode = false
        for raw in markdown.prefix(20_000).split(whereSeparator: \.isNewline).prefix(200) {
            var s = raw.trimmingCharacters(in: .whitespaces)
            if s.hasPrefix("```") { isCode.toggle(); continue }
            // The checksum, how to install (whoever reads this has done it), pictures, HTML and rules
            if isCode || s.hasPrefix(">") || s.hasPrefix("SHA-256 checksum") || s.isEmpty || s.hasPrefix("![") || s.hasPrefix("<") || s.allSatisfy({ "-*_= ".contains($0) }) { continue }
            var kind = Kind.text
            if s.hasPrefix("#") { kind = .heading; s = String(s.drop { $0 == "#" || $0 == " " }) }
            else if ["- ", "* ", "+ "].contains(where: s.hasPrefix) { kind = .bullet; s = String(s.dropFirst(2)) }
            if let a = try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) { s = String(a.characters) }
            if !s.isEmpty { out.append((kind, s)) }
        }
        return out.enumerated().map { Line(id: $0.offset, kind: $0.element.0, text: $0.element.1) }
    }
}
