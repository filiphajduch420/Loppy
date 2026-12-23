import CoreGraphics
import Foundation
import Vision

/// What Vision calls the things in a picture, "dog" or "dachshund", each with its confidence from 0 to 1.
///
/// `VNClassifyImageRequest` waits for a thread of Swift's shared pool. When all of them are busy or waiting, it never
/// comes back, so it runs on a thread of its own and is given up after a while. Colors and points do not depend on it.
enum Labels {
    /// Usually 0.02 s, the first time 0.1 s.
    static let patience = 3.0
    private static let one = Deadline()

    /// Labels for every part of the picture (pixels, origin at the top left); empty ones when Vision took too long.
    static func of(_ image: CGImage, in parts: [CGRect], within seconds: Double) -> [[String: Double]] {
        let all = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        // Some surroundings help: a dog cut off at its outline is a rarer sight than one with a bit of grass.
        let crops = parts.map { image.cropping(to: $0.insetBy(dx: -$0.width * 0.1, dy: -$0.height * 0.1).integral.intersection(all)) }
        return one.run(within: seconds) { crops.map { $0.map(classify) ?? [:] } } ?? parts.map { _ in [:] }
    }

    private static func classify(_ image: CGImage) -> [String: Double] {
        let request = VNClassifyImageRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return Dictionary((request.results ?? []).filter { $0.confidence >= 0.02 }.map { ($0.identifier, Double($0.confidence)) },
                          uniquingKeysWith: max)
    }
}

/// Runs one job at a time on a thread of its own and does not wait longer than told.
final class Deadline: @unchecked Sendable {
    private let lock = NSLock()
    private var isBusy = false

    private final class Box<T>: @unchecked Sendable { var value: T? }

    /// nil when time ran out, or when an earlier job that was given up has still not ended.
    func run<T: Sendable>(within seconds: Double, _ work: @escaping @Sendable () -> T) -> T? {
        guard lock.withLock({ if isBusy { return false }; isBusy = true; return true }) else { return nil }
        let done = DispatchSemaphore(value: 0), box = Box<T>()
        let thread = Thread { [self] in
            box.value = work()
            lock.withLock { isBusy = false }
            done.signal()
        }
        thread.qualityOfService = .userInitiated
        thread.stackSize = 4 << 20
        thread.start()
        return done.wait(timeout: .now() + seconds) == .success ? box.value : nil
    }
}
