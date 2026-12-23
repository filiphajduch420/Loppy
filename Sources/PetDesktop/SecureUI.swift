import AppKit
import Darwin

/// Finds system authorization UI: the Apple Pay sheet, Touch ID, password and permission prompts. It checks that no
/// other process's window lies above it (protection against clickjacking), and refuses the confirmation when one
/// does, even a transparent one that lets clicks through. So all our windows go away while it is shown.
/// (The signals were found and measured in iSnow.)
///
/// - Agents with windows of their own are recognised in the window list by the name of their executable.
/// - The Apple Pay sheet is a small window of Safari itself with the view of a service inside. The service wakes up
///   from background priority about 0.7 s before; the small window the front app then opens is taken for the sheet
///   until it closes. The priority alone cannot tell the end, it stays high for minutes, and a second sheet may
///   open without another wake-up.
///
/// This part decides, `Lookout` reads.
struct SecureWatch {
    /// Executables that show authorization UI in windows of their own.
    static let owners: Set<String> = [
        "SecurityAgent",                                    // administrator password
        "coreautha",                                        // Touch ID / password (sudo, apps)
        "LocalAuthenticationRemoteService",                 // Touch ID sheets inside apps
        "AuthorizationPromptService",                       // privacy permissions
        "universalAccessAuthWarn",                          // Accessibility permission
        "UserNotificationCenter",                           // system alerts with Allow / Deny
        "AuthenticationServicesAgent",                      // passkeys, passwords
        "AKAuthorizationRemoteViewService",                 // Sign in with Apple
        "AuthKitUIMacService",
        "com.apple.PassKit.PaymentAuthorizationUIExtension",  // Apple Pay
        "com.apple.PassKitUIXPCService",
        "AMSUIPaymentViewService_macOS",                    // App Store purchases
        "ServicesPaymentAngel",
    ]
    /// Services (bundle IDs) that draw inside another app's window.
    static let services: Set<String> = [
        "com.apple.PassKit.PaymentAuthorizationUIExtension",
        "com.apple.AMSUIPaymentViewService",
        "com.apple.LocalAuthenticationRemoteService",
        "com.apple.AuthKitUI.AKAuthorizationRemoteViewService",
    ]
    static let idlePriority: Int32 = 20
    /// How long to wait for the sheet after a service woke up. None by then: it woke up for something else.
    static let grace: TimeInterval = 1.6
    /// Bigger new windows of the front app are ordinary windows.
    static let sheet = CGSize(width: 800, height: 900)

    /// A slow sheet: this long after a wake-up a new window counts even when its app has only just come to the front.
    static let slow: TimeInterval = 10
    /// A window opens a moment after the click, and the owner may have switched to another app in between.
    static let recent: TimeInterval = 3
    /// The service sleeps although "its" window is still open: that was no sheet, or nobody is using it. The time is
    /// long on purpose, an animal over a real sheet is worse than one that comes back late.
    static let idleLimit: TimeInterval = 120

    private var awake = false
    private var wokeAt = -1000.0, lastAwake = -1000.0
    private var known: Set<Int>?            // ordinary windows of the last look
    private var past: Set<Int> = []         // … and of the last one before a rest
    private var front: pid_t?               // at the last look
    private var fronts: [pid_t: TimeInterval] = [:]
    /// Windows taken for sheets, newest last. They are remembered when they go: a sheet that comes back from
    /// another Space, or whose service wakes up again, is not a new window any more.
    private var sheets: [Int] = []

    /// Nobody looks for a while. What is open afterwards may have been opened in the meantime.
    mutating func rest() { past = known ?? past; known = nil; awake = false; front = nil; fronts = [:] }

    /// Whether authorization UI is on screen, or about to be.
    ///
    /// While a service is awake (for minutes after a payment) a new small window is taken for a sheet when its app was
    /// in front before the window appeared. The windows of an app the owner just switched to are new in the list, too;
    /// they only count shortly after a wake-up.
    mutating func look(_ list: [WindowInfo], isOwner: (pid_t) -> Bool, front now: pid_t?, awake isAwake: Bool, at t: TimeInterval) -> Bool {
        // Already awake at the first look: it has not just woken up, there is nothing to wait for.
        if isAwake, !awake, known != nil { wokeAt = t }
        awake = isAwake
        if awake { lastAwake = t }
        fronts = fronts.filter { t - $0.value < Self.recent || $0.key == front }
        let plain = list.filter { $0.layer == 0 && $0.pid != getpid() }
        if awake {
            let fresh = plain.filter {
                !(known ?? past).contains($0.id) && !sheets.contains($0.id)
                    && $0.frame.width <= Self.sheet.width && $0.frame.height <= Self.sheet.height
                    && (fronts[$0.pid] != nil || $0.pid == now && (known == nil || t - wokeAt < Self.slow))
            }
            sheets = (sheets + fresh.map(\.id)).suffix(20)
        }
        known = Set(plain.map(\.id))
        front = now
        if let now { fronts[now] = t }
        let open = t - lastAwake < Self.idleLimit && plain.contains { sheets.contains($0.id) }
        return open || awake && t - wokeAt < Self.grace
            || list.contains { $0.layer >= 0 && $0.frame.width >= 40 && $0.frame.height >= 40 && isOwner($0.pid) }
    }
}
