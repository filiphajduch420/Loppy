// Signs releases, so that Loppy accepts them as updates (Ed25519).
//   swift scripts/sign-update.swift genkey          once: makes the key and writes its public half into the app's source
//   swift scripts/sign-update.swift pubkey          prints the public half
//   swift scripts/sign-update.swift sign <file>     writes <file>.sig
//   swift scripts/sign-update.swift verify <file>   checks <file>.sig against the public key in the source, as the app does
// The private key is only in the login keychain. It is never printed, written to a file or passed as an argument.
// macOS asks before it is used: choose "Allow", not "Always Allow", so that no other program can sign in your name.
// For tests: LOPPY_TEST_KEYCHAIN=<keychain file> uses that keychain and leaves the source alone.
import CryptoKit
import Foundation

let service = "Loppy update signing", account = "ed25519"
let testKeychain = ProcessInfo.processInfo.environment["LOPPY_TEST_KEYCHAIN"]
let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../Sources/PetUpdate/UpdateSource.swift").standardizedFileURL

func fail(_ s: String) -> Never { FileHandle.standardError.write(Data("error: \(s)\n".utf8)); exit(1) }

func security(_ arguments: [String], input: String? = nil) -> (ok: Bool, text: String) {
    let p = Process(), out = Pipe(), inp = Pipe()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/security"); p.arguments = arguments
    p.standardOutput = out; p.standardError = FileHandle.nullDevice; p.standardInput = input == nil ? FileHandle.nullDevice : inp
    do { try p.run() } catch { fail("security doesn't start") }
    if let input { inp.fileHandleForWriting.write(Data(input.utf8)); try? inp.fileHandleForWriting.close() }
    let d = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return (p.terminationStatus == 0, String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
}

let item = ["-s", service, "-a", account], place = testKeychain.map { [$0] } ?? []
/// Without the secret itself, so macOS doesn't ask.
var exists: Bool { security(["find-generic-password"] + item + place).ok }

func privateKey() -> Curve25519.Signing.PrivateKey {
    guard exists else { fail("there is no key yet. Make it once with: swift scripts/sign-update.swift genkey") }
    let r = security(["find-generic-password"] + item + ["-w"] + place)
    guard r.ok, let d = Data(base64Encoded: r.text), let k = try? Curve25519.Signing.PrivateKey(rawRepresentation: d) else {
        fail("the key in the keychain can't be used (was access denied?)")
    }
    return k
}

/// The public key the app is built with.
func keyInSource() -> String {
    guard let s = try? String(contentsOf: source, encoding: .utf8), let m = s.firstMatch(of: #/static let ownersKey = "([^"]*)"/#) else { fail("ownersKey not found in \(source.path)") }
    return String(m.1)
}
func bytes(_ path: String) -> Data {
    guard let d = try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe) else { fail("\(path) can't be read") }
    return d
}

// `security` would quietly take the login keychain instead of one that is not there.
if let k = testKeychain, !FileManager.default.fileExists(atPath: k) { fail("\(k) doesn't exist. Make it first: security create-keychain") }

let args = Array(CommandLine.arguments.dropFirst())
switch (args.first, args.count) {
case ("genkey", 1):
    if exists { fail("there already is a key. A new one would cut off everyone who has Loppy installed: their copies accept only the old one") }
    if testKeychain == nil, !keyInSource().isEmpty { fail("the source already has a public key, but its private half is not in this keychain. Bring over the old keychain") }
    let k = Curve25519.Signing.PrivateKey(), pub = k.publicKey.rawRepresentation.base64EncodedString()
    // Through standard input: arguments can be seen by every process. -T "" trusts no program, so macOS asks each time.
    let trust = testKeychain == nil ? "-T \"\"" : "-T /usr/bin/security"
    _ = security(["-i"], input: "add-generic-password -s \"\(service)\" -a \(account) -l \"\(service)\" \(trust) -w \(k.rawRepresentation.base64EncodedString()) \(place.map { "\"\($0)\"" }.joined())\n")
    guard exists else { fail("the key couldn't be stored in the keychain") }
    if testKeychain == nil {
        do {
            let s = try String(contentsOf: source, encoding: .utf8)
            try s.replacing("static let ownersKey = \"\"", with: "static let ownersKey = \"\(pub)\"").write(to: source, atomically: true, encoding: .utf8)
        } catch { fail("the key is stored, but \(source.path) couldn't be changed. Put this between the quotes of ownersKey: \(pub)") }
        print("The private key is in your login keychain as \"\(service)\". Keep a backup of this Mac (Time Machine): without the key")
        print("nobody who has Loppy installed can be given an update again.")
        print("The public key is now in Sources/PetUpdate/UpdateSource.swift. Commit that file.")
    }
    print(pub)
case ("pubkey", 1):
    print(privateKey().publicKey.rawRepresentation.base64EncodedString())
case ("sign", 2):
    let k = privateKey(), d = bytes(args[1])
    if testKeychain == nil, k.publicKey.rawRepresentation.base64EncodedString() != keyInSource() { fail("the key in the keychain is not the one in \(source.path)") }
    do { try Data((k.signature(for: d).base64EncodedString() + "\n").utf8).write(to: URL(fileURLWithPath: args[1] + ".sig")) }
    catch { fail("\(args[1]).sig can't be written") }
    print("Signed: \(args[1]).sig")
case ("verify", 2):
    let pub = testKeychain == nil ? keyInSource() : privateKey().publicKey.rawRepresentation.base64EncodedString()
    guard let raw = Data(base64Encoded: pub), let k = try? Curve25519.Signing.PublicKey(rawRepresentation: raw) else { fail("there is no public key in the source yet") }
    guard let s = Data(base64Encoded: String(decoding: bytes(args[1] + ".sig"), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)),
          k.isValidSignature(s, for: bytes(args[1])) else { fail("the signature of \(args[1]) is WRONG") }
    print("The signature is right.")
default: fail("usage: swift scripts/sign-update.swift genkey | pubkey | sign <file> | verify <file>")
}
