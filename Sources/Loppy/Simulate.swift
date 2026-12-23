import Foundation
import PetCore

/// `Loppy --simulate-hours 48 [--mode survival]`: hunger, thirst and health by the hour, without waiting.
enum Simulate {
    static func run(hours: Int, mode: LifeMode) {
        var life = Life(mode: mode)
        print("hour   food  water  health  alerts")
        for h in 0...min(max(0, hours), 2000) {
            if h > 0 { life.advance(active: 3600) }
            let v = life.vitals, a = LifeAlert.allCases.filter(life.alerts.contains).map(\.rawValue).joined(separator: ", ")
            print(String(format: "%4d %6.1f %6.1f %7.1f  ", h, v.food, v.water, v.health) + a + (life.isWeak ? " (weak)" : ""))
        }
    }
}
