import Foundation
import Testing
@testable import PetUpdate

@Suite struct ReleaseTests {
    @Test func versionsCompareByNumber() {
        func v(_ s: String) -> Version { Version(s)! }
        #expect(v("1.10") > v("1.9")); #expect(v("0.2") > v("0.1.9")); #expect(v("1.0.1") > v("1")); #expect(v("2") > v("1.99.99"))
        #expect(v("1.2") == v("1.2.0")); #expect(!(v("1.2.0") > v("1.2")))
        for s in ["", "1.", ".1", "1..2", "1.2-beta", "v1", "1.2.3.4.5", "-1", "1 ", "١", "9999999"] { #expect(Version(s) == nil, "\(s)") }
    }

    @Test func addressesNeverComeFromTheAnswer() throws {
        let r = try #require(Release(Fixture.answer("0.2.0"), from: .github))
        #expect(r.image.absoluteString == "https://github.com/filiphajduch420/Loppy/releases/download/v0.2.0/Loppy-v0.2.0.dmg")
        #expect(r.signature.absoluteString == r.image.absoluteString + ".sig")
        #expect(r.page.absoluteString == "https://github.com/filiphajduch420/Loppy/releases/tag/v0.2.0")
        #expect(r.isComplete)
        #expect(Release(Fixture.answer("0.2.0", assets: ["Loppy-v0.2.0.dmg"]), from: .github)?.isComplete == false)
    }

    @Test func oddAnswersAreNoRelease() {
        for s in ["", "[]", "<html>", #"{"message": "Not Found"}"#, #"{"tag_name": "nightly"}"#, #"{"tag_name": "v1/../../x"}"#,
                  #"{"tag_name": "v9.0", "draft": true}"#, #"{"tag_name": "v9.0", "prerelease": true}"#] {
            #expect(Release(Data(s.utf8), from: .github) == nil, "\(s)")
        }
    }

    @Test func onlyGitHubGetsRequests() {
        let g = UpdateSource.github
        for s in ["https://github.com/a", "https://api.github.com/x", "https://release-assets.githubusercontent.com/x"] { #expect(g.mayBeSent(to: URL(string: s)!), "\(s)") }
        for s in ["http://github.com/a", "https://github.com.evil.example/", "https://evilgithubusercontent.com/", "https://x@github.com/",
                  "https://github.com:8443/", "file:///etc/passwd", "http://127.0.0.1/x"] { #expect(!g.mayBeSent(to: URL(string: s)!), "\(s)") }
        for s in ["http://192.168.1.2/f", "https://example.com/f", "http://127.0.0.1.evil.example/f"] { #expect(UpdateSource.local(feed: URL(string: s)!, publicKey: "x") == nil) }
    }

    @Test func notesBecomePlainLines() {
        let l = ReleaseNotes.lines("# 0.2\n\n- **Bold** and `code`\n* [a link](https://evil.example)\n![x](y)\n<img src=x>\n---\n```\nabcdef\n```\nThe end")
        #expect(l.map(\.text) == ["0.2", "Bold and code", "a link", "The end"])
        #expect(l.map(\.kind) == [.heading, .bullet, .bullet, .text])
    }

    @Test func quietOnlyWhenNothingIsDisturbed() {
        var q = QuietMoment(idle: 301, isLocked: false, hasOpenWindow: false, holdsMouse: false, hasUnsaved: false)
        #expect(q.isNow)
        q.idle = 10; #expect(!q.isNow)
        q.isLocked = true; #expect(q.isNow)
        q.hasOpenWindow = true; #expect(!q.isNow); q.hasOpenWindow = false
        q.holdsMouse = true; #expect(!q.isNow); q.holdsMouse = false
        q.hasUnsaved = true; #expect(!q.isNow)
    }
}

@Test func notesLeaveOutTheChecksumAndTheInstallation() {
    let notes = "SHA-256 checksum:\n```\nabc  Loppy.dmg\n```\n\n> **First launch:** allow it\n\nThe first version.\n\n- Cats"
    #expect(ReleaseNotes.lines(notes).map(\.text) == ["The first version.", "Cats"])
}
