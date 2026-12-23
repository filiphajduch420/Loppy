import Foundation
import PetCore

extension CatRig {
    static let idle = RigPose()
    static let sit = RigPose.make {
        $0.rump = -17; $0.chest = 5; $0.foreNear = Paw(-5); $0.foreFar = Paw(-6)
        $0.hindNear = Paw(17, 3.2, 40); $0.hindFar = Paw(15, 3.2, 40)
        $0.headX = 7; $0.headY = -5; $0.tail = 20; $0.tailCurl = -7
    }
    /// Like a sphinx: elbows and belly on the ground.
    static let lie = RigPose.make {
        $0.rump = -16; $0.chest = -12.5; $0.foreNear = Paw(16); $0.foreFar = Paw(15)
        $0.hindNear = Paw(18, 3.2, 40); $0.hindFar = Paw(17, 3.2, 40)
        $0.headY = 1; $0.eye = 0.86; $0.tail = 36; $0.tailCurl = -4; $0.tailTip = -4
    }
    static let sleep = RigPose.make(lie) {
        $0.chin = 1; $0.headX = 3; $0.headRot = -8; $0.eye = 0; $0.foreNear = Paw(10); $0.foreFar = Paw(12)
        $0.earNear = 8; $0.earFar = 6; $0.scaleX = 0.97; $0.tail = 42; $0.tailCurl = 0; $0.tailTip = -5
    }
    static let dead = RigPose.make(sleep) { $0.headX = 5; $0.headRot = -14; $0.foreNear = Paw(18); $0.foreFar = Paw(16); $0.tail = 42; $0.tailCurl = 4; $0.tailTip = -7 }
    static let weak = RigPose.make {
        $0.chest = -4; $0.rump = -5; $0.headY = -12; $0.headX = 3; $0.headRot = -14; $0.earNear = 26; $0.earFar = 22; $0.eye = 0.55
        $0.tail = 42; $0.tailCurl = 6
    }
    static let petted = RigPose.make {
        $0.rump = 3; $0.chest = -1; $0.headY = 2; $0.headRot = 9; $0.eye = 0; $0.earNear = 10; $0.earFar = 8; $0.tail = -46; $0.tailCurl = 9; $0.tailTip = -26
    }
    /// Carried: everything hangs.
    static let held = RigPose.make {
        $0.rootRot = 16; $0.chest = 4; $0.rump = 1; $0.headRot = -8; $0.earNear = 6; $0.earFar = 4
        $0.foreNear = Paw(1, 0, -42); $0.foreFar = Paw(0, 3, -34); $0.hindNear = Paw(3, 0, -40); $0.hindFar = Paw(2, 4, -30)
        $0.tail = 46; $0.tailCurl = 3; $0.tailTip = -3
    }
    static let crouch = RigPose.make {
        $0.chest = -8; $0.rump = -10; $0.torsoX = -4; $0.headY = -2; $0.headRot = 6; $0.earNear = 8; $0.earFar = 6; $0.tail = 16; $0.tailCurl = 0
    }
    static let push = RigPose.make {
        $0.rootRot = 20; $0.rootY = 6; $0.chest = 3; $0.rump = 1; $0.torsoX = 6; $0.headRot = -10; $0.earNear = 14; $0.earFar = 12
        $0.foreNear = Paw(10, 13, -50); $0.foreFar = Paw(14, 16, -40); $0.hindNear = Paw(-24, 5, -52); $0.hindFar = Paw(-20, 6, -46)
        $0.tail = 28; $0.tailCurl = 6
    }
    /// Long and stretched over the top of the arc.
    static let float = RigPose.make {
        $0.rootRot = 3; $0.scaleX = 1.05; $0.scaleY = 0.96; $0.headX = 3; $0.headY = -2; $0.earNear = 10; $0.earFar = 8
        $0.foreNear = Paw(20, 11, -12); $0.foreFar = Paw(23, 14, -8); $0.hindNear = Paw(-18, 9, -74); $0.hindFar = Paw(-13, 11, -66)
        $0.tail = 14; $0.tailCurl = 9
    }
    static let reach = RigPose.make {
        $0.rootRot = -16; $0.headRot = 12; $0.foreNear = Paw(10, 6, 16); $0.foreFar = Paw(12, 8, 18)
        $0.hindNear = Paw(8, 10, -26); $0.hindFar = Paw(10, 12, -20); $0.tail = -14; $0.tailCurl = 6
    }
    static let squash = RigPose.make { $0.chest = -9; $0.rump = -5; $0.headY = -3; $0.earNear = 8; $0.earFar = 6; $0.tail = -8 }
    static let nibble = RigPose.make {
        $0.chest = -7; $0.graze = 1; $0.headRot = -32; $0.foreNear = Paw(-3); $0.earNear = 6; $0.earFar = 4; $0.tail = 16; $0.tailCurl = 3
    }
    /// The long stretch: chest down, rump high, then forward with one hind leg trailing.
    static let bow = RigPose.make {
        $0.chest = -15; $0.rump = 5; $0.torsoX = -7; $0.foreNear = Paw(19); $0.foreFar = Paw(21); $0.headY = -1; $0.headX = 4; $0.headRot = 12; $0.eye = 0
        $0.earNear = 18; $0.earFar = 15; $0.tail = -52; $0.tailCurl = 4; $0.tailTip = -20
    }
    static let forward = RigPose.make {
        $0.chest = 3; $0.rump = -3; $0.torsoX = 9; $0.scaleX = 1.04; $0.headY = 3; $0.headX = 2; $0.headRot = 6; $0.eye = 0
        $0.hindNear = Paw(-8, 1, -52); $0.hindFar = Paw(-2, 0, -14); $0.tail = 16; $0.tailCurl = 5
    }
    /// A loaf: everything tucked in, eyes almost shut.
    static let lounge = RigPose.make(lie) {
        $0.foreNear = Paw(3, 0, 8); $0.foreFar = Paw(1, 0, 8); $0.headY = -3; $0.headX = -1; $0.eye = 0.4; $0.tail = 30; $0.tailCurl = 9; $0.tailTip = 10; $0.scaleX = 0.97
    }
    static let yawn = RigPose.make { $0.headRot = 17; $0.headY = 2; $0.eye = 0; $0.mouth = 1; $0.earNear = 26; $0.earFar = 20; $0.tail = 8 }
    /// Tail straight up, which is as much joy as a cat will admit.
    static let greet = RigPose.make { $0.rump = 1; $0.headY = 3; $0.headRot = 7; $0.eye = 0.8; $0.tail = -52; $0.tailCurl = 6; $0.tailTip = -20 }
    static let sniff = RigPose.make { $0.chest = -3; $0.torsoX = 3; $0.headX = 6; $0.headY = -7; $0.headRot = -5; $0.earNear = -4; $0.earFar = -4; $0.tail = 4 }
    static let stalk = RigPose.make(crouch) { $0.chest = -13; $0.rump = -5; $0.headY = -4; $0.headX = 4; $0.headRot = 2; $0.tail = 26; $0.foreNear = Paw(6); $0.foreFar = Paw(4) }
    /// A paw goes up, and out.
    static let nudge = RigPose.make { $0.rump = -6; $0.torsoX = -2; $0.headY = -4; $0.headRot = -14; $0.foreNear = Paw(12, 16, -40); $0.earNear = -4; $0.tail = 10 }
    static let push2 = RigPose.make { $0.rump = -4; $0.chest = -3; $0.torsoX = 2; $0.headY = -6; $0.headRot = -18; $0.foreNear = Paw(25, 7, -6); $0.tail = -6 }

    static func clip(_ pose: PetPose) -> Clip {
        switch pose {
        case .idle: return Clip(idle)
        case .sit: return Clip(sit)
        case .lie: return Clip(lie)
        case .sleep: return Clip(sleep)
        case .held: return Clip(held)
        case .weak: return Clip(weak)
        case .dead: return Clip(dead)
        case .walk, .jump:
            return Clip(keys: [(0, idle), (0.15, crouch), (0.28, push), (0.5, float), (0.73, reach), (0.87, squash), (1, idle)])
        case .special: return Clip(keys: [(0, idle), (0.22, bow), (0.48, bow), (0.68, forward), (0.82, forward), (1, idle)])
        case .land: return Clip(keys: [(0, squash), (1, idle)])
        case .fall: return Clip(keys: [(0, held), (1, reach)])
        case .petted: return Clip(keys: [(0, idle), (0.2, petted), (0.8, petted), (1, idle)])
        case .lounge: return Clip(lounge)
        case .stretch: return Clip(keys: [(0, idle), (0.22, bow), (0.48, bow), (0.68, forward), (0.82, forward), (1, idle)])
        case .greet: return Clip(keys: [(0, idle), (0.2, greet), (0.85, greet), (1, idle)])
        case .yawn: return Clip(keys: [(0, idle), (0.3, yawn), (0.68, yawn), (1, idle)])
        case .sniff:
            let up = RigPose.make(sniff) { $0.headY += 2.2; $0.headRot += 4 }
            return Clip(keys: [(0, idle), (0.2, sniff), (0.32, up), (0.44, sniff), (0.56, up), (0.68, sniff), (0.8, up), (1, idle)])
        case .stalk: return Clip(keys: [(0, idle), (0.25, stalk), (1, stalk)])
        case .nudge: return Clip(keys: [(0, idle), (0.4, nudge), (0.62, push2), (1, idle)])
        case .eat, .drink: return Clip.meal(nibble, lift: 1.6)
        }
    }

    static func life(_ p: inout RigPose, _ pose: PetPose, t: Double) {
        switch pose {
        case .idle, .sit, .lie:
            p.earNear += 9 * bump(t, 0.75, 1.05)
            if t > 1.1, t < 1.24 { p.eye = 0 }
            // One slow swish, mostly with the tip.
            p.tail += (pose == .idle ? 7 : 0) * sin(min(1, max(0, t / 1.6)) * 2 * .pi)
            p.tailTip += 13 * sin(min(1, max(0, (t - 0.1) / 1.5)) * 2 * .pi)
        case .lounge: p.tailTip += 9 * sin(min(1, max(0, (t - 0.1) / 1.5)) * 2 * .pi)
        case .stalk: p.rump += 2.2 * sin(t * 26) * bump(t, 0.35, 1.2); p.tailTip += 16 * sin(t * 12) * min(1, t * 2)
        case .greet: p.tailTip += 12 * sin(t * 6) * min(1, t); p.headX += 1.2 * sin(t * 5) * min(1, t)
        case .sleep: p.tailTip += 8 * bump(t, 0.5, 1.5)
        case .petted: p.tailTip += 14 * sin(t * 5) * min(1, t); p.headX += 1.6 * sin(t * 8) * min(1, t * 2)
        default: break
        }
    }

    static func sway(_ p: inout RigPose, phase: Double) {
        let a = phase * 2 * .pi
        p.rump += 1.1 * sin(2 * a + 0.4); p.chest += 1.1 * sin(2 * a - 1.1) - 0.6
        p.headX += 2 + 0.7 * sin(2 * a); p.headY += -2 + 0.6 * sin(2 * a - 0.7)
        p.tail += -8 + 4 * sin(a / 2); p.tailCurl += 1.2 * sin(a / 2 - 0.7); p.tailTip += 4 * sin(a / 2 - 1.6)
        p.earNear += 1.5 * sin(2 * a); p.earFar += 1.5 * sin(2 * a)
    }
}
