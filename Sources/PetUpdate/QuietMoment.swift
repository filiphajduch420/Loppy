import Foundation

/// When the app may be replaced without anyone noticing.
public struct QuietMoment {
    public static let idle: TimeInterval = 5 * 60
    /// Seconds since the last key or mouse movement.
    public var idle: TimeInterval
    public var isLocked, hasOpenWindow, holdsMouse, hasUnsaved: Bool

    public init(idle: TimeInterval, isLocked: Bool, hasOpenWindow: Bool, holdsMouse: Bool, hasUnsaved: Bool) {
        self.idle = idle; self.isLocked = isLocked; self.hasOpenWindow = hasOpenWindow; self.holdsMouse = holdsMouse; self.hasUnsaved = hasUnsaved
    }
    public var isNow: Bool { !hasOpenWindow && !holdsMouse && !hasUnsaved && (isLocked || idle >= Self.idle) }
}
