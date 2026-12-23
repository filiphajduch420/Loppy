import Foundation
import PetCore

/// The rabbit's movements. Ears are angles added to their rest position.
extension RabbitRig {
    static let idle = RigPose()
    static let sit = RigPose.make {
        $0.torsoRot = 40; $0.torsoY = 3; $0.headRot = -36; $0.headX = -3; $0.headY = 1
        $0.armNear = -14; $0.armFar = 2; $0.earNear = -5; $0.earFar = -3; $0.haunch = 6
    }
    /// Stretched out on its belly: front paws ahead, hind feet behind.
    static let lie = RigPose.make {
        $0.scaleY = 0.76; $0.scaleX = 1.1; $0.headY = -5; $0.headX = 3; $0.headRot = 2
        $0.earNear = 24; $0.earFar = 18; $0.eye = 0.86; $0.torsoRot = -3; $0.torsoY = 1
        $0.armNear = 66; $0.armFar = 72; $0.footX = -21; $0.haunch = -5; $0.tail = 6
    }
    static let sleep = RigPose.make {
        $0.scaleY = 0.9; $0.scaleX = 1.05; $0.headY = -17; $0.headX = 1; $0.headRot = -5
        $0.earNear = 66; $0.earFar = 58; $0.eye = 0; $0.torsoRot = -2
        $0.armNear = 50; $0.armFar = 56
    }
    static let dead = RigPose.make(sleep) { $0.scaleY = 0.8; $0.headY = -19; $0.headX = 3; $0.headRot = -10; $0.footX = -14; $0.armNear = 64; $0.armFar = 70 }
    static let crouch = RigPose.make {
        $0.scaleY = 0.84; $0.scaleX = 1.08; $0.headY = -4; $0.earNear = 16; $0.earFar = 14; $0.haunch = -6
    }
    static let push = RigPose.make {
        $0.scaleY = 1.04; $0.scaleX = 1.04; $0.rootRot = 15; $0.rootY = 7; $0.torsoRot = 4; $0.headRot = -7
        $0.earNear = 38; $0.earFar = 33; $0.armNear = 58; $0.armFar = 70
        $0.haunch = -16; $0.footNear = -36; $0.footFar = -30; $0.tail = -8
    }
    static let float = RigPose.make {
        $0.scaleX = 1.02; $0.rootRot = 2; $0.earNear = 14; $0.earFar = 10; $0.headRot = -2
        $0.armNear = 46; $0.armFar = 58; $0.haunch = 4; $0.footNear = -26; $0.footFar = -20
    }
    static let reach = RigPose.make {
        $0.rootRot = -13; $0.headRot = 8; $0.earNear = -9; $0.earFar = -12
        $0.armNear = 26; $0.armFar = 38; $0.haunch = 14; $0.footNear = 16; $0.footFar = 20
    }
    static let squash = RigPose.make {
        $0.scaleY = 0.82; $0.scaleX = 1.1; $0.headY = -3; $0.earNear = 22; $0.earFar = 19; $0.armNear = 10; $0.armFar = 16
    }
    static let petted = RigPose.make {
        $0.scaleY = 0.93; $0.scaleX = 1.03; $0.headY = -5; $0.headRot = 5; $0.earNear = 48; $0.earFar = 42; $0.eye = 0
    }
    static let held = RigPose.make {
        $0.rootRot = 24; $0.scaleY = 1.07; $0.scaleX = 0.97; $0.headRot = -14; $0.earNear = 8; $0.earFar = 4
        $0.armNear = 24; $0.armFar = 36; $0.footNear = -42; $0.footFar = -30; $0.haunch = -10
    }
    static let weak = RigPose.make {
        $0.scaleY = 0.92; $0.scaleX = 1.03; $0.headY = -12; $0.headRot = -10; $0.earNear = 56; $0.earFar = 44; $0.eye = 0.55
    }
    static let nibble = RigPose.make {
        $0.torsoRot = -6; $0.headY = -17; $0.headX = 5; $0.headRot = -14; $0.earNear = 14; $0.earFar = 10; $0.armNear = 18
    }
    /// Thrown on its side: hind feet stretched out, the head back on the ground.
    static let lounge = RigPose.make(lie) {
        $0.scaleY = 0.74; $0.scaleX = 1.13; $0.headY = -20; $0.headX = 7; $0.headRot = 9; $0.eye = 0.62
        $0.earNear = 62; $0.earFar = 40; $0.footX = -27; $0.footNear = -9; $0.footFar = 9; $0.armNear = 84; $0.armFar = 58; $0.haunch = -14; $0.tail = 10
    }
    static let yawn = RigPose.make { $0.headRot = 15; $0.headY = 1.5; $0.eye = 0; $0.mouth = 1; $0.earNear = 30; $0.earFar = 25; $0.torsoRot = 3 }
    static let stretched = RigPose.make {
        $0.scaleX = 1.13; $0.scaleY = 0.88; $0.torsoRot = -8; $0.headY = -4; $0.headX = 5; $0.headRot = 14; $0.eye = 0
        $0.armNear = 58; $0.armFar = 66; $0.footX = -13; $0.earNear = 40; $0.earFar = 34; $0.tail = -10
    }
    /// Up on its hind legs to see better.
    static let greet = RigPose.make(sit) { $0.torsoRot = 50; $0.torsoY = 4; $0.headRot = -40; $0.armNear = -30; $0.armFar = -12; $0.earNear = -9; $0.earFar = -8 }
    static let sniff = RigPose.make { $0.torsoRot = -3; $0.scaleX = 1.04; $0.headX = 6; $0.headY = -4; $0.headRot = -4; $0.earNear = -10; $0.earFar = -14 }
    static let stalk = RigPose.make(crouch) { $0.headX = 3; $0.earNear = -6; $0.earFar = -8 }
    static let nudge = RigPose.make(nibble) { $0.headX = 2; $0.earNear = 26; $0.earFar = 22 }
    static let push2 = RigPose.make(nibble) { $0.headX = 10; $0.headY = -13; $0.headRot = 4; $0.earNear = 20; $0.earFar = 16; $0.scaleX = 1.05 }

    static func clip(_ pose: PetPose) -> Clip {
        switch pose {
        case .walk, .jump:
            return Clip(keys: [(0, idle), (0.14, crouch), (0.27, push), (0.5, float), (0.72, reach), (0.86, squash), (1, idle)])
        case .special:      // the binky: a happy jump with a twist
            var twist = push; twist.rootRot = -20; twist.headRot = 20; twist.earNear = -12; twist.earFar = -20; twist.footNear = -34; twist.footFar = -22
            return Clip(keys: [(0, idle), (0.14, crouch), (0.3, push), (0.5, twist), (0.72, reach), (0.86, squash), (1, idle)])
        case .land: return Clip(keys: [(0, squash), (1, idle)])
        case .fall: return Clip(keys: [(0, held), (1, reach)])
        case .sit: return Clip(keys: [(0, sit), (1, sit)])
        case .lie: return Clip(keys: [(0, lie), (1, lie)])
        case .sleep: return Clip(keys: [(0, sleep), (1, sleep)])
        case .petted: return Clip(keys: [(0, idle), (0.2, petted), (0.8, petted), (1, idle)])
        case .held: return Clip(keys: [(0, held), (1, held)])
        case .weak: return Clip(keys: [(0, weak), (1, weak)])
        case .dead: return Clip(dead)
        case .lounge: return Clip(lounge)
        case .stretch: return Clip(keys: [(0, idle), (0.35, stretched), (0.7, stretched), (1, idle)])
        case .greet: return Clip(keys: [(0, idle), (0.18, greet), (0.85, greet), (1, idle)])
        case .yawn: return Clip(keys: [(0, idle), (0.3, yawn), (0.68, yawn), (1, idle)])
        case .sniff:
            let up = RigPose.make(sniff) { $0.headY += 2.2; $0.headRot += 4 }
            return Clip(keys: [(0, idle), (0.2, sniff), (0.32, up), (0.44, sniff), (0.56, up), (0.68, sniff), (0.8, up), (1, idle)])
        case .stalk: return Clip(keys: [(0, idle), (0.25, stalk), (1, stalk)])
        case .nudge: return Clip(keys: [(0, idle), (0.4, nudge), (0.62, push2), (1, idle)])
        case .eat, .drink: return Clip.meal(nibble, lift: 1.4)
        case .idle: return Clip(keys: [(0, idle), (1, idle)])
        }
    }


    static func life(_ p: inout RigPose, _ pose: PetPose, t: Double) {
        if pose == .idle || pose == .sit || pose == .lie || pose == .lounge {
            p.earNear += 7 * bump(t, 0.7, 1.05)
            if t > 1.1, t < 1.24 { p.eye = 0 }
        }
        if pose == .greet { p.headY += 0.9 * sin(t * 17) * bump(t, 0.4, 1.9); p.earFar += 9 * bump(t, 0.7, 1.1) }       // its nose never rests
    }

    /// Creeping: a rabbit too weak to hop pulls itself along, front paws first.
    static func sway(_ p: inout RigPose, phase: Double) {
        let a = phase * 2 * .pi
        p.torsoRot += 2.5 * sin(a); p.scaleX += 0.03 * sin(a + 1); p.scaleY -= 0.03 * sin(a + 1)
        p.headY += 1.2 * sin(a - 0.5); p.earNear += 5 * sin(a - 1); p.earFar += 4 * sin(a - 1)
    }
}
