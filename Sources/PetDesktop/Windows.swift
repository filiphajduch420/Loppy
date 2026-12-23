import AppKit
import Darwin

/// One window on screen: who owns it and where it is. Titles and contents are never read.
struct WindowInfo: Equatable, Sendable {
    var id: Int
    var pid: pid_t
    var layer: Int
    /// Quartz coordinates: origin at the top left of the main screen.
    var frame: CGRect
}

enum WindowList {
    /// The visible windows, front to back. About 0.4 ms of our time, a few ms of waiting for the window server.
    /// Reads the dictionaries directly; bridging them to Swift costs more than the query (from iSnow).
    nonisolated static func onScreen() -> [WindowInfo] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) else { return [] }
        return (0..<CFArrayGetCount(list)).compactMap { i in
            guard let item = CFArrayGetValueAtIndex(list, i) else { return nil }
            let d = Unmanaged<CFDictionary>.fromOpaque(item).takeUnretainedValue()
            guard (number(d, kCGWindowAlpha) ?? 1) >= 0.05, let id = number(d, kCGWindowNumber), let layer = number(d, kCGWindowLayer),
                  let pid = number(d, kCGWindowOwnerPID).flatMap({ pid_t(exactly: $0) }),
                  let b = value(d, kCGWindowBounds), CFGetTypeID(b) == CFDictionaryGetTypeID(),
                  let r = CGRect(dictionaryRepresentation: unsafeDowncast(b, to: CFDictionary.self)) else { return nil }
            return WindowInfo(id: Int(id), pid: pid, layer: Int(layer), frame: r)
        }
    }

    private nonisolated static func value(_ d: CFDictionary, _ key: CFString) -> CFTypeRef? {
        CFDictionaryGetValue(d, Unmanaged.passUnretained(key).toOpaque()).map { Unmanaged<CFTypeRef>.fromOpaque($0).takeUnretainedValue() }
    }

    private nonisolated static func number(_ d: CFDictionary, _ key: CFString) -> Double? {
        guard let v = value(d, key), CFGetTypeID(v) == CFNumberGetTypeID() else { return nil }
        var out = 0.0
        return CFNumberGetValue(unsafeDowncast(v, to: CFNumber.self), .doubleType, &out) ? out : nil
    }

    /// The Dock's own window. It covers its whole screen and is only listed while the Dock is out.
    nonisolated static func dock(in list: [WindowInfo]) -> WindowInfo? {
        let level = Int(CGWindowLevelForKey(.dockWindow))
        return list.first { $0.layer == level && $0.pid != getpid() && Processes.name($0.pid) == "Dock" }
    }

    /// Where the ordinary windows of apps are, ours included; the animal's own two are not ordinary.
    static func ordinary(_ list: [WindowInfo]) -> [CGRect] {
        list.filter { (0..<Int(CGWindowLevelForKey(.dockWindow))).contains($0.layer) }.map(\.frame)
    }

    /// The front app covers all of `screen` (Quartz coordinates) with one ordinary window: a game or a player with
    /// its own full screen. (Full-screen Spaces need no check, our windows do not exist there.) Only the front
    /// app counts, because helper apps keep invisible windows of this size. `filled`: where the menu bar hides, any
    /// maximised window has this size, so only one above the ordinary windows counts.
    nonisolated static func covered(_ screen: CGRect, filled: Bool = false, by front: pid_t?, in list: [WindowInfo]) -> Bool {
        guard let front, front != getpid() else { return false }
        return list.contains {
            $0.pid == front && ((filled ? 1 : 0)..<Int(CGWindowLevelForKey(.dockWindow))).contains($0.layer) && $0.frame.insetBy(dx: -1, dy: -1).contains(screen)
        }
    }
}

enum Processes {
    /// The executable's name, nil when the process is gone.
    nonisolated static func name(_ pid: pid_t) -> String? {
        var buf = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let n = proc_pidpath(pid, &buf, UInt32(buf.count))
        guard n > 0 else { return nil }
        return (String(decoding: buf.prefix(Int(n)), as: UTF8.self) as NSString).lastPathComponent
    }

    /// The task's base priority (one system call): 4 in the background, 31 and more in use.
    nonisolated static func priority(_ pid: pid_t) -> Int32? {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { return nil }
        return info.pti_priority
    }
}
