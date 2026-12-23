import AppKit
import PetArt
import Testing
@testable import PetDesktop

/// iSnow takes any window between the Dock's level and the menus for an open menu and clears the whole bottom of the
/// screen. Below the ordinary windows it only looks at the process with the widgets.
@Test @MainActor func windowsUseOnlyLevelsThatISnowIgnores() {
    #expect(Stage.frontLevel.rawValue == Int(CGWindowLevelForKey(.dockWindow)))
    #expect(Stage.backLevel.rawValue < 0 && Stage.backLevel.rawValue > Int(CGWindowLevelForKey(.desktopIconWindow)))
    let s = Stage(pet: PetLayer(), screen: CGRect(x: 0, y: 0, width: 1000, height: 800), unit: 0.75, sight: .none)
    #expect(s.window.level == Stage.backLevel)
    s.setFront(true, soft: false); #expect(s.window.level == Stage.frontLevel)
    s.setFront(false, soft: true); #expect(s.window.level == Stage.frontLevel)      // still fading
    s.setFront(true, soft: true); #expect(s.window.level == Stage.frontLevel)
    s.setFront(false, soft: false); #expect(s.window.level == Stage.backLevel)
}

// MARK: Which level

private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982), dock = CGRect(x: 500, y: 4, width: 512, height: 60)
private func front(_ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), dock d: CGRect? = dock, was: Bool = false) -> Bool {
    Layering.isInFront(from: CGPoint(x: a.0, y: a.1), to: CGPoint(x: b.0, y: b.1), dock: d, ground: 0, was: was)
}

@Test func onTheGroundBehindAndOnTheDockInFront() {
    for was in [false, true] {
        #expect(!front((100, 0), (150, 0), was: was) && !front((100, 0), (100, 0), was: was))      // walks, rests
        #expect(front((600, 64), (650, 64), was: was) && front((600, 64), (600, 64), was: was))
        #expect(front((460, 0), (520, 64), was: was) && front((520, 64), (460, 0), was: was))      // jumps on and off
        #expect(!front((600, 0), (600, 0), dock: nil, was: was))
    }
    #expect(front((600, 0), (600, 64)))                                 // the Dock slides out under it
    #expect(front((600, 64), (600, 0), dock: nil, was: true))           // and leaves: it falls in front …
    #expect(!front((600, 0), (600, 0), dock: nil, was: true))           // … and goes behind once it is down
    #expect(front((300, 500), (300, 0), was: true))                     // let go by the mouse
    #expect(!front((300, 150), (300, 0), was: false))                   // comes in after it was hidden
}

@Test func findsAPlaceToBeSeen() {
    func spot(_ x: CGFloat, _ w: [CGRect], dock d: CGRect? = nil) -> CGFloat? {
        Layering.freeSpot(near: x, half: 30, height: 72, windows: w, dock: d, screen: screen)
    }
    let leftHalf = CGRect(x: 0, y: 0, width: 756, height: 949), all = CGRect(x: 0, y: 0, width: 1512, height: 949)
    #expect(spot(300, [leftHalf]) == 786)
    #expect(spot(300, [all]) == nil)
    #expect(spot(300, [all], dock: dock) == 530)                        // the Dock is in front of windows
    #expect(spot(300, []) == 300)
    #expect(spot(300, [leftHalf.offsetBy(dx: 0, dy: 300)]) == 300)      // high above the ground
    #expect(spot(300, [leftHalf, CGRect(x: 790, y: 0, width: 722, height: 900)]) == nil)           // the gap is too narrow
    #expect(spot(700, [CGRect(x: 100, y: 0, width: 1412, height: 900)]) == 70)
}
