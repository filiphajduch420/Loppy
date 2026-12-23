import Foundation

/// The app's name lives here and in Info.plist, nowhere else.
enum AppInfo {
    static let name = "Loppy"
    static let author = "Filip Hajduch"
    static let authorsPage = URL(string: "https://filiphajduch.dev")!
    static let authorsGitHub = URL(string: "https://github.com/filiphajduch420")!
    /// Tells a copy that another one started it and is about to quit.
    static let relaunched = "--relaunched"
    static let bundleID = "io.github.filiphajduch420.loppy"
    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev" }
    /// False for `.build/release/Loppy`: notifications, the login item and relaunching need a real app.
    static var isBundled: Bool { Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil }
    /// `LOPPY_FOLDER` lets tests and debug runs use another place than the owner's animal.
    static let testFolder = ProcessInfo.processInfo.environment["LOPPY_FOLDER"]
    static var folder: URL {
        if let testFolder { return URL(fileURLWithPath: testFolder, isDirectory: true) }
        return URL.applicationSupportDirectory.appending(path: bundleID, directoryHint: .isDirectory)
    }
}

/// The language is the per-app setting of macOS itself (System Settings shows and changes the same one).
enum AppLanguage: String, CaseIterable {
    case system, en, cs
    private static let key = "AppleLanguages"

    static var current: AppLanguage {
        // The app's own domain only: the plain lookup would return the system's list.
        let own = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?[key] as? [String]
        return own?.first.flatMap { l in [.en, .cs].first { l.hasPrefix($0.rawValue) } } ?? .system
    }
    /// Only the first language of the system counts: Czech when it is Czech, otherwise English. macOS itself would go down
    /// the list and take Czech for German with Czech second. Lasts for this run and is not saved, so the owner's choice
    /// stays one, and a change in System Settings works. To be called before the first text is looked up.
    static func followFirst() {
        let d = UserDefaults.standard
        var given = d.volatileDomain(forName: UserDefaults.argumentDomain)
        let system = d.persistentDomain(forName: UserDefaults.globalDomain)?[key] as? [String] ?? []
        guard given[key] == nil, needsEnglish(chosen: current != .system, system: system) else { return }
        given[key] = [en.rawValue]
        d.setVolatileDomain(given, forName: UserDefaults.argumentDomain)
    }

    static func needsEnglish(chosen: Bool, system: [String]) -> Bool {
        guard !chosen, let first = system.first else { return false }
        return Locale(identifier: first).language.languageCode?.identifier != cs.rawValue
    }

    func use() {
        if self == .system { UserDefaults.standard.removeObject(forKey: Self.key) }
        else { UserDefaults.standard.set([rawValue], forKey: Self.key) }
    }
}
