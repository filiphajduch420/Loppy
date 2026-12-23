import Foundation
import PetCore
import UserNotifications

/// System notifications for Survival. Without permission the menu bar icon has to do.
@MainActor
final class Notices: NSObject, UNUserNotificationCenterDelegate {
    /// nil without an app bundle, where the system would stop the process, and in tests.
    private let center: UNUserNotificationCenter? = AppInfo.isBundled && AppInfo.testFolder == nil ? .current() : nil
    private static let key = "announcedAlerts"

    /// What was already said and is not resolved yet ("2.hungry"); it survives a restart.
    private var announced: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Self.key) ?? []) }
        set { UserDefaults.standard.set(newValue.sorted(), forKey: Self.key) }
    }

    override init() { super.init(); center?.delegate = self }

    func ask() {
        guard let center else { return }
        Task { _ = try? await center.requestAuthorization(options: [.alert]) }
    }

    func allowed() async -> Bool? {
        guard let center else { return nil }
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional: return true
        case .denied: return false
        default: return nil
        }
    }

    func update(_ alerts: Set<LifeAlert>, of number: Int, name: String) {
        guard let center else { return }
        let all = announced, old = Set(LifeAlert.allCases.filter { all.contains(Self.id($0, number)) })
        guard alerts != old else { return }
        announced = all.subtracting(old.map { Self.id($0, number) }).union(alerts.map { Self.id($0, number) })
        center.removeDeliveredNotifications(withIdentifiers: old.subtracting(alerts).map { Self.id($0, number) })
        let new = alerts.subtracting(old)
        for a in new.contains(.died) ? [.died] : new {
            let c = UNMutableNotificationContent()
            c.title = name
            c.body = Self.text(a)
            center.add(UNNotificationRequest(identifier: Self.id(a, number), content: c, trigger: nil))
        }
    }

    private static func id(_ a: LifeAlert, _ number: Int) -> String { "\(number).\(a.rawValue)" }

    static func text(_ a: LifeAlert) -> String {
        switch a {
        case .hungry: String(localized: "It's time for some food.")
        case .thirsty: String(localized: "The water bowl is almost empty.")
        case .ill: String(localized: "Not feeling well. Food and water will help.")
        case .died: String(localized: "Is no longer with us. You can bring your pet back from the menu bar.")
        }
    }

    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async
        -> UNNotificationPresentationOptions { [.banner, .list] }
}
