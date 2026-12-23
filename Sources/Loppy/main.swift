import AppKit
import PetArt
import PetCore
import PetDesktop
import SwiftUI

AppLanguage.followFirst()

let args = CommandLine.arguments
func value(_ name: String) -> String? { args.firstIndex(of: name).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } }
let species = value("--species").flatMap(Species.init(rawValue:)) ?? .rabbit

// Debug pictures.
if let out = value("--sheet") {
    DebugMemoryGuard.start()
    exit(PoseSheet.render(Samples.all(species)).map { ImageFile.writePNG($0, to: out) } == true ? 0 : 1)
}
if let out = value("--kinds") {                 // every type of dog and cat, every build
    DebugMemoryGuard.start()
    exit(PoseSheet.kinds().map { ImageFile.writePNG($0, to: out) } == true ? 0 : 1)
}
if let out = value("--habits") {                // yawning, greeting, playing
    DebugMemoryGuard.start()
    exit(PoseSheet.habits(species).map { ImageFile.writePNG($0, to: out) } == true ? 0 : 1)
}
if let out = value("--wardrobe") {              // collars, scarves and hats
    DebugMemoryGuard.start()
    exit(PoseSheet.wardrobe(species).map { ImageFile.writePNG($0, to: out) } == true ? 0 : 1)
}
if let file = value("--pet"), let out = value("--out") {        // one saved pet in every hat, large
    DebugMemoryGuard.start()
    guard let p = try? PetFile.read(URL(fileURLWithPath: file)) else { exit(1) }
    let looks = Outfit.Hat.allCases.map { h in var l = p.appearance; l.outfit.hat = h; return l }
    exit(PoseSheet.portraits(looks).map { ImageFile.writePNG($0, to: out) } == true ? 0 : 1)
}
if let out = value("--portraits") {             // the resting pose, large
    DebugMemoryGuard.start()
    exit(PoseSheet.portraits(Samples.all(species)).map { ImageFile.writePNG($0, to: out) } == true ? 0 : 1)
}
if let i = args.firstIndex(of: "--analyze"), let out = value("--out"), let end = args.firstIndex(of: "--out"), end > i {
    DebugMemoryGuard.start()                    // --analyze photo... --out picture.png
    exit(AnalyzeReport.run(Array(args[(i + 1)..<end].filter { $0 != "--species" && Species(rawValue: $0) == nil }), species: species, out: out) ? 0 : 1)
}
if let folder = value("--showcase") {              // the pictures of the README and the website
    if let s = value("--scale").flatMap(Double.init) { Showcase.scale = min(3, max(0.5, s)) }
    Showcase.run(folder, only: value("--only"))
}
if let path = value("--frame"), let out = value("--to") {
    Showcase.frame(path, to: out, title: value("--title"), crop: value("--crop").flatMap(Int.init) ?? 0, dark: args.contains("--dark"))
}
if let out = value("--ui") { UISnapshot.run(out: out, only: value("--screen")) }
if let h = value("--simulate-hours").flatMap(Int.init) {
    Simulate.run(hours: h, mode: value("--mode").flatMap(LifeMode.init(rawValue:)) ?? .survival)
    exit(0)
}
if args.contains("--demo") || args.contains("--probe-dock") { Demo.run() }       // the animal alone, for measuring

// The pictures and measurements above need no lock, the app does. After a relaunch the old copy may take a moment to go.
switch FolderLock.take(AppInfo.folder, patience: args.contains(AppInfo.relaunched) ? 10 : 1) {
case .taken(let l): FolderLock.current = l
case .busy: exit(0)
case .impossible: break
}
PetApp.main()
