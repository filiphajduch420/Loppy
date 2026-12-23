import CoreGraphics
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Quits the process when it uses far too much memory (a runaway loop), before the Mac runs out of it.
enum DebugMemoryGuard {
    nonisolated(unsafe) private static var timer: DispatchSourceTimer?

    static func start(limitMB: UInt64 = 2048) {
        let t = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        t.schedule(deadline: .now() + 0.1, repeating: 0.1)
        t.setEventHandler {
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
            let kr = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
                }
            }
            if kr == KERN_SUCCESS, info.phys_footprint > limitMB * 1_048_576 {
                fputs("Loppy: over \(limitMB) MB of memory – stopped (runaway loop?)\n", stderr)
                exit(3)
            }
        }
        t.resume()
        timer = t
    }
    static func stop() { timer?.cancel(); timer = nil }
}

enum ImageFile {
    static func writePNG(_ image: CGImage, to path: String) -> Bool {
        guard let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return false }
        CGImageDestinationAddImage(d, image, nil)
        return CGImageDestinationFinalize(d)
    }
}
