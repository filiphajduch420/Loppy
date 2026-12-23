import Foundation
import PetCore

extension DogRig {
    static let idle = RigPose()
    static let sit = RigPose.make {
        $0.rump = -23; $0.chest = 3; $0.foreNear = Paw(-6); $0.foreFar = Paw(-8)
        $0.hindNear = Paw(22, 3.6, 40); $0.hindFar = Paw(19, 3.6, 40)
        $0.headX = 9; $0.headY = -6; $0.tail = 26; $0.tailCurl = 6
    }
    static let lie = RigPose.make {
        $0.rump = -25; $0.chest = -18; $0.foreNear = Paw(22); $0.foreFar = Paw(20)
        $0.hindNear = Paw(23, 3.6, 40); $0.hindFar = Paw(20, 3.6, 40)
        $0.eye = 0.86; $0.tail = 48; $0.tailCurl = 8; $0.tailTip = -10
    }
    static let sleep = RigPose.make(lie) {
        $0.chin = 1; $0.headX = 7; $0.headRot = -5; $0.eye = 0; $0.foreNear = Paw(26); $0.foreFar = Paw(24)
        $0.earNear = 10; $0.earFar = 8; $0.tail = 46; $0.tailCurl = 16
    }
    static let dead = RigPose.make(sleep) { $0.headRot = -9; $0.tailCurl = 18 }
    static let weak = RigPose.make {
        $0.chest = -5; $0.rump = -7; $0.headY = -16; $0.headX = 4; $0.headRot = -14; $0.earNear = 26; $0.earFar = 22; $0.eye = 0.55
        $0.tail = 92; $0.tailCurl = 12
    }
    static let petted = RigPose.make {
        $0.rump = -2; $0.headY = 2; $0.headRot = 11; $0.eye = 0; $0.earNear = 26; $0.earFar = 22; $0.tail = -8; $0.tongue = 1
    }
    static let held = RigPose.make {
        $0.rootRot = 16; $0.chest = 4; $0.rump = 1; $0.headRot = -8; $0.earNear = 8; $0.earFar = 6
        $0.foreNear = Paw(1, 0, -42); $0.foreFar = Paw(0, 3, -34); $0.hindNear = Paw(4, 0, -40); $0.hindFar = Paw(3, 4, -30)
        $0.tail = 78; $0.tailCurl = 14
    }
    static let crouch = RigPose.make {
        $0.chest = -10; $0.rump = -12; $0.torsoX = -4; $0.headY = -3; $0.headRot = 6; $0.earNear = 14; $0.earFar = 12
    }
    static let push = RigPose.make {
        $0.rootRot = 18; $0.rootY = 6; $0.chest = 3; $0.torsoX = 5; $0.headRot = -8; $0.earNear = 24; $0.earFar = 20
        $0.foreNear = Paw(10, 15, -52); $0.foreFar = Paw(14, 19, -42); $0.hindNear = Paw(-26, 7, -50); $0.hindFar = Paw(-22, 8, -44); $0.tail = 14
    }
    static let float = RigPose.make {
        $0.rootRot = 3; $0.scaleX = 1.03; $0.headX = 2; $0.earNear = -14; $0.earFar = -10; $0.tongue = 0.8
        $0.foreNear = Paw(20, 14, -12); $0.foreFar = Paw(24, 18, -8); $0.hindNear = Paw(-19, 11, -72); $0.hindFar = Paw(-14, 14, -64); $0.tail = 6
    }
    static let reach = RigPose.make {
        $0.rootRot = -14; $0.headRot = 10; $0.earNear = -10; $0.earFar = -8
        $0.foreNear = Paw(10, 6, 16); $0.foreFar = Paw(12, 9, 18); $0.hindNear = Paw(8, 12, -26); $0.hindFar = Paw(10, 15, -20); $0.tail = -12
    }
    static let squash = RigPose.make { $0.chest = -11; $0.rump = -7; $0.headY = -4; $0.earNear = 20; $0.earFar = 17 }
    static let nibble = RigPose.make {
        $0.chest = -12; $0.graze = 1; $0.headRot = -36; $0.foreNear = Paw(3); $0.foreFar = Paw(4); $0.earNear = -20; $0.earFar = -16
    }
    /// The invitation to play: elbows down, rump and tail up.
    static let bow = RigPose.make {
        $0.chest = -22; $0.rump = 1; $0.torsoX = -5; $0.foreNear = Paw(22); $0.foreFar = Paw(25); $0.headY = 3; $0.headX = 2; $0.headRot = 10
        $0.earNear = 6; $0.earFar = 4; $0.tail = -26; $0.tongue = 1
    }
    /// Flat on the ground, but nothing escapes it.
    static let lounge = RigPose.make(lie) {
        $0.chin = 1; $0.headX = 6; $0.headRot = -4; $0.eye = 0.92; $0.foreNear = Paw(27); $0.foreFar = Paw(25); $0.earNear = 10; $0.earFar = 8; $0.tail = 47; $0.tailCurl = 12
    }
    static let yawn = RigPose.make { $0.headRot = 18; $0.headY = 2; $0.eye = 0; $0.mouth = 1; $0.earNear = 20; $0.earFar = 16; $0.tail = 10 }
    static let greet = RigPose.make { $0.rump = -1; $0.headY = 3; $0.headRot = 9; $0.earNear = 8; $0.earFar = 6; $0.tail = -14; $0.tongue = 1 }
    static let sniff = RigPose.make { $0.chest = -4; $0.torsoX = 3; $0.headX = 6; $0.headY = -9; $0.headRot = -8; $0.earNear = -8; $0.earFar = -6; $0.tail = -8 }
    static let stalk = RigPose.make(bow) { $0.tongue = 0; $0.headY = 1; $0.headRot = 6 }
    static let nudge = RigPose.make(nibble) { $0.mouth = 0.5 }
    static let push2 = nibble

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
        case .special:
            var up = bow; up.chest = -17; up.headY = 5; up.headRot = 16
            return Clip(keys: [(0, idle), (0.2, bow), (0.36, up), (0.48, bow), (0.62, up), (0.74, bow), (1, idle)])
        case .land: return Clip(keys: [(0, squash), (1, idle)])
        case .fall: return Clip(keys: [(0, held), (1, reach)])
        case .petted: return Clip(keys: [(0, idle), (0.2, petted), (0.8, petted), (1, idle)])
        case .lounge: return Clip(lounge)
        case .stretch:
            let long = RigPose.make(bow) { $0.tongue = 0; $0.eye = 0; $0.tail = 6; $0.headRot = 14 }
            return Clip(keys: [(0, idle), (0.3, long), (0.66, long), (1, idle)])
        case .greet: return Clip(keys: [(0, idle), (0.15, greet), (0.88, greet), (1, idle)])
        case .yawn: return Clip(keys: [(0, idle), (0.3, yawn), (0.68, yawn), (1, idle)])
        case .sniff:
            let up = RigPose.make(sniff) { $0.headY += 2.2; $0.headRot += 4 }
            return Clip(keys: [(0, idle), (0.2, sniff), (0.32, up), (0.44, sniff), (0.56, up), (0.68, sniff), (0.8, up), (1, idle)])
        case .stalk: return Clip(keys: [(0, idle), (0.25, stalk), (1, stalk)])
        case .nudge: return Clip(keys: [(0, idle), (0.4, nudge), (0.62, push2), (1, idle)])
        case .eat, .drink: return Clip.meal(nibble, lift: 2.4)
        }
    }

    static func life(_ p: inout RigPose, _ pose: PetPose, t: Double) {
        func wag(_ size: Double, _ times: Double, until end: Double) { p.tail += size * sin(t / end * times * 2 * .pi) * bump(t, 0, end) }
        switch pose {
        case .idle, .sit, .lie:
            p.earNear += 8 * bump(t, 0.75, 1.1)
            if t > 1.1, t < 1.24 { p.eye = 0 }
            wag(pose == .idle ? 13 : 9, 4, until: 1.3)
        case .lounge: wag(8, 3, until: 1.5); if t > 1.1, t < 1.24 { p.eye = 0 }
        case .stalk: p.tail += 20 * sin(t * 24) * min(1, t * 3)
        case .sniff: p.tail += 13 * sin(t * 20) * bump(t, 0, 1.8)
        case .petted, .special, .greet:
            p.tail += 24 * sin(t * 30) * min(1, t * 3)
            p.rump += 1.2 * sin(t * 30 - 0.8) * min(1, t * 3)
        default: break
        }
    }

    static func sway(_ p: inout RigPose, phase: Double) {
        let a = phase * 2 * .pi
        p.rump += 1.5 * sin(2 * a + 0.6); p.chest += 1.5 * sin(2 * a) - 0.5
        p.headX += 1.5; p.headY += 1.3 * sin(2 * a - 0.6); p.headRot += 1.5 * sin(2 * a - 0.9)
        p.earNear += 9 * sin(2 * a - 1.5); p.earFar += 9 * sin(2 * a - 1.5)
        p.tail += -4 + 11 * sin(a * 2 - 0.5); p.tailCurl += 2 * sin(a * 2 - 1.4)
    }
}
