import AppKit
import PetArt
import PetCore
import PetDesktop

/// `Loppy --demo move|rest|normal|hidden [--species cat|dog|rabbit] [--fake-dock x,y,w,h] [--seconds n]`:
/// the animal without the app around it. More options:
///
///     --height 48…120  --name text
///     --do 2:food,5:water,9:call,12:pause,15:resume,18:weak,21:strong,24:dead,27:alive,30:hide,33:show,36:h100
///                       things that happen, each after so many seconds
///                       (out, in, real: a pretended Dock slides out and in, the real one is back; cover, uncover: an
///                       ordinary grey window over the animal; front, behind: always in front of windows or not)
///     --count n         so many animals at once, of all three species
///     --unseen          all of it happens, but nobody can see or click it
///     --soak seed       anything in any order, for ever, with a line of numbers every 20 s (scripts/soak.sh)
///     --log             every step, the state of the Dock and each coming and going, with the time
///     --always          goes on although nobody can see the window (a full-screen Space is in front)
///     --clicks          asks the system who would get a click on the animal and 5 points beside it
///     --film out.png    the live layers over 8 seconds in one picture (--film-every s, 0.13 by default)
///                       (--grid 400: many small pictures of the middle of the screen, one after another)
///     --probe-dock      only prints where the Dock is and how that is known
@MainActor
enum Demo {
    /// One picture with the live layers drawn every 0.13 s, and the planned feet as red dots.
    private static func film(_ all: [PetController], dock: DockWatcher, out: String) {
        guard let s = NSScreen.main?.frame, let ctx = CGContext(data: nil, width: Int(s.width), height: 260, bitsPerComponent: 8,
              bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        ctx.setFillColor(CGColor(red: 0.8, green: 0.87, blue: 0.93, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: s.width, height: 260))
        if let d = dock.frame {
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.6))
            ctx.addPath(CGPath(roundedRect: d, cornerWidth: 16, cornerHeight: 16, transform: nil)); ctx.fillPath()
        }
        let every = min(1, max(0.05, value("--film-every").flatMap(Double.init) ?? 0.13))
        Task { @MainActor in
            for _ in 0..<60 {
                try? await Task.sleep(for: .seconds(every))
                for c in all {
                let p = c.snapshot(in: ctx)
                ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4))
                }
            }
            exit(ctx.makeImage().map { ImageFile.writePNG($0, to: out) } == true ? 0 : 1)
        }
    }

    /// Twelve pictures a row, one every `--film-every` seconds, of `--grid` points around the middle of the screen.
    private static func grid(_ all: [PetController], width: CGFloat, out: String) {
        let high = 150.0, cols = Int(max(1, 2400 / width)), rows = 40 / cols + 1, left = (all[0].screenFrame.width - width) / 2
        guard let ctx = CGContext(data: nil, width: Int(width) * cols, height: Int(high) * rows, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        let every = min(1, max(0.05, value("--film-every").flatMap(Double.init) ?? 0.3))
        Task { @MainActor in
            for i in 0..<(cols * rows) {
                try? await Task.sleep(for: .seconds(every))
                let r = CGRect(x: Double(i % cols) * width, y: Double(rows - 1 - i / cols) * high, width: width, height: high)
                ctx.saveGState(); ctx.clip(to: r.insetBy(dx: 1, dy: 1))
                ctx.setFillColor(CGColor(red: 0.8, green: 0.87, blue: 0.93, alpha: 1)); ctx.fill(r)
                ctx.translateBy(x: r.minX - left, y: r.minY + 6)
                for c in all { _ = c.snapshot(in: ctx) }
                ctx.restoreGState()
            }
            exit(ctx.makeImage().map { ImageFile.writePNG($0, to: out) } == true ? 0 : 1)
        }
    }

    private static func perform(_ what: String, on c: PetController) {
        switch what {
        case "ball": c.throwBall()
        case "snack": c.giveSnack()
        case "sniff", "chase", "nap": c.meet(what)
        case "food": c.serve(.food)
        case "water": c.serve(.water)
        case "call": c.call()
        case "pause": c.paused = true
        case "resume": c.paused = false
        case "weak": c.isWeak = true
        case "strong": c.isWeak = false
        case "dead": c.isDead = true
        case "alive": c.isDead = false
        case "hide": c.hide()
        case "show": c.show()
        case "out": c.dock.pretend(CGRect(x: 560, y: 4, width: 400, height: 62))
        case "in": c.dock.pretend(nil)
        case "real": c.dock.stopPretending()
        case "front": c.staysInFront = true
        case "behind": c.staysInFront = false
        case "cover": cover(c)
        case "uncover": cloth?.orderOut(nil); cloth = nil
        default:
            if what.first == "h", let h = Double(what.dropFirst()), (48...120).contains(h) { c.resize(h) } else { print("unknown: \(what)") }
        }
    }

    /// Somebody else's window, as far as the animal can tell.
    private static var cloth: NSWindow?
    private static func cover(_ c: PetController) {
        guard let b = c.clickableBox else { print("nothing to cover"); return }
        let w = NSPanel(contentRect: b.insetBy(dx: -30, dy: -30), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.level = .normal; w.isFloatingPanel = false; w.hidesOnDeactivate = false; w.isReleasedWhenClosed = false
        w.backgroundColor = .lightGray; w.collectionBehavior = c.isOnActiveSpace ? [.canJoinAllSpaces, .fullScreenAuxiliary] : []
        w.orderFrontRegardless()
        cloth = w
    }

    // MARK: The long run

    /// SplitMix64: the same seed does the same things.
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func roll(_ n: Int) -> Int { Int.random(in: 0..<n, using: &self) }
    }

    private static func soak(_ c: PetController, seed: UInt64) {
        setlinebuf(stdout)
        var dice = Dice(state: seed), done = 0
        /// Most things end by themselves; these are undone soon, or the rest of the run would be a sleeping animal.
        let undo = ["pause": "resume", "weak": "strong", "dead": "alive", "hide": "show", "front": "behind"]
        func act() {
            done += 1
            var pause = Double(5 + dice.roll(40)) / 10
            switch dice.roll(23) {
            case 0...2: perform(dice.roll(2) == 0 ? "food" : "water", on: c)
            case 3, 4: perform("call", on: c)
            case 5, 6: perform("h\(48 + dice.roll(73))", on: c)
            case 7, 8:
                let all = Species.allCases.flatMap(Samples.all)
                c.update(look: all[dice.roll(all.count)])
            case 9: c.show(name: dice.roll(3) == 0 ? nil : "Micka \(dice.roll(100))")
            case 10...12: perform(["out", "in", "real"][dice.roll(3)], on: c)
            case 13...17:
                let what = undo.keys.sorted()[dice.roll(undo.count)]
                perform(what, on: c)
                after(Double(5 + dice.roll(25)) / 10) { perform(undo[what]!, on: c) }
                pause += 3
            case 20, 21: perform(["ball", "snack"][dice.roll(2)], on: c)
            case 22: perform(["sniff", "chase", "nap"][dice.roll(3)], on: c)
            case 18: c.activity = Activity.allCases[dice.roll(3)]
            default: pause += 6                 // left alone
            }
            after(pause, act)
        }
        after(1, act)
        Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { _ in MainActor.assumeIsolated { print("actions \(done) steps \(c.stepCount)") } }
    }

    private static func after(_ s: Double, _ f: @escaping @MainActor () -> Void) {
        Timer.scheduledTimer(withTimeInterval: s, repeats: false) { _ in MainActor.assumeIsolated { f() } }
    }

    /// Asks the window server who would get a click; no click is made.
    private static func checkClicks(_ c: PetController) {
        guard c.isOnActiveSpace, let b = c.clickableBox else { print("clicks: a full-screen Space is in front, nothing to check"); return }
        let inside = c.isClickable(at: CGPoint(x: b.midX, y: b.midY))
        let beside = [CGPoint(x: b.minX - 5, y: b.midY), CGPoint(x: b.maxX + 5, y: b.midY), CGPoint(x: b.midX, y: b.maxY + 5)]
        print("clicks: animal \(inside ? "ok" : "NOT HIT"), 5 points beside it \(beside.contains(where: c.isOwnWindow) ? "BLOCKED" : "go to the app below")")
    }

    static func run() -> Never {
        DebugMemoryGuard.start()
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        setlinebuf(stdout)
        if args.contains("--probe-dock") {
            DockWatcher.report { print($0); exit(0) }
            app.run()
            exit(0)
        }
        let what = value("--demo") ?? "normal", begin = Date()
        let n = value("--fake-dock")?.split(separator: ",").compactMap { Double($0) } ?? []
        let dock = DockWatcher(fixed: n.count == 4 ? CGRect(x: n[0], y: n[1], width: n[2], height: n[3]) : nil)
        let species = value("--species").flatMap(Species.init(rawValue:)) ?? .rabbit
        let c = PetController(look: Samples.standard(species), height: value("--height").flatMap(Double.init) ?? 72, dock: dock,
                              mode: what == "move" ? .alwaysMoving : what == "rest" ? .alwaysResting : .normal,
                              unseen: args.contains("--unseen"))
        // Measuring and filming must work while the owner is in a full-screen Space.
        c.ignoresOcclusion = args.contains("--unseen") || args.contains("--always") || what == "move" || what == "rest" || value("--film") != nil
        if args.contains("--log") {
            func log(_ s: String) { print(String(format: "%6.2f  ", Date().timeIntervalSince(begin)) + s) }
            c.onStep = { s in
                log("\(s.pose.rawValue) (\(Int(s.from.x)),\(Int(s.from.y))) → (\(Int(s.to.x)),\(Int(s.to.y))) \(String(format: "%.2f", s.duration)) s"
                    + (dock.frame.map { ", Dock top \(Int($0.maxY))" } ?? ""))
            }
            c.onAbsence = { log($0.isEmpty ? "on the desktop" : "away: " + $0.joined(separator: ", ")) }
        }
        c.show(name: value("--name"))
        var others: [PetController] = []
        for i in 1..<max(1, min(AppModel.limit, value("--count").flatMap(Int.init) ?? 1)) {
            let o = PetController(look: Samples.standard(Species.allCases[i % 3]), dock: DockWatcher(fixed: dock.frame),
                                  mode: what == "move" ? .alwaysMoving : what == "rest" ? .alwaysResting : .normal, unseen: args.contains("--unseen"))
            o.ignoresOcclusion = c.ignoresOcclusion
            o.enters(at: CGFloat(i) / 7)
            others.append(o)
        }
        let all = [c] + others
        for p in all { p.others = { all.filter { $0 !== p } } }
        for o in others { o.show() }
        if what != "hidden" { c.show() }
        if let seed = value("--soak").flatMap(UInt64.init) { soak(c, seed: seed) } else { DebugMemoryGuard.stop() }
        for item in value("--do")?.split(separator: ",") ?? [] {
            let p = item.split(separator: ":")
            if p.count == 2, let t = Double(p[0]) { after(t) { perform(String(p[1]), on: c) } }
        }
        if args.contains("--clicks") { for t in [1.2, 3] { after(t) { checkClicks(c) } } }
        if let out = value("--film"), let w = value("--grid").flatMap(Double.init) { grid(all, width: w, out: out) }
        else if let out = value("--film") { film(all, dock: dock, out: out) }
        if let s = value("--seconds").flatMap(Double.init) {
            after(s) { print("steps:", c.stepCount, "dock:", c.dock.source.rawValue); exit(0) }
        }
        withExtendedLifetime(c) { app.run() }
        exit(0)
    }
}
