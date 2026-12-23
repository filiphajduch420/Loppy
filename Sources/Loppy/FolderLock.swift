import Foundation

/// One running copy per data folder: each keeps the whole animal in memory, so two would overwrite each other's.
/// The system lets go of the lock when the process ends, however it ends.
@MainActor
final class FolderLock {
    enum Outcome { case taken(FolderLock), busy, impossible }
    /// The lock of the running app.
    static var current: FolderLock?

    private var file: Int32
    private init(_ file: Int32) { self.file = file }
    isolated deinit { release() }

    /// Tries for `patience` seconds. `.impossible`: the folder can't be written to, so there is nothing to protect either.
    static func take(_ folder: URL, patience: TimeInterval = 0) -> Outcome {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let f = open(folder.appending(path: "lock").path, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard f >= 0 else { return .impossible }
        for i in 0...max(0, Int(patience * 10)) {
            if i > 0 { usleep(100_000) }
            if flock(f, LOCK_EX | LOCK_NB) == 0 { return .taken(FolderLock(f)) }
            if errno != EWOULDBLOCK, errno != EINTR { close(f); return .impossible }
        }
        close(f)
        return .busy
    }

    func release() { if file >= 0 { close(file); file = -1 } }
}
