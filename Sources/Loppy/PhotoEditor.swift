import CoreGraphics
import Foundation
import PetPhoto

/// One photo opened large, to choose the right object and to correct the points. The big picture and everything
/// Vision found live only as long as this does.
@MainActor @Observable
final class PhotoEditor: Identifiable {
    /// The photo's number in the tray.
    let id: UUID
    let picture: CGImage
    private(set) var scan: PhotoScan?
    private(set) var points: [PhotoPoint] = []
    private(set) var failed = false

    @ObservationIgnored private let original: PhotoTray.Photo
    @ObservationIgnored private weak var tray: PhotoTray?
    /// Where a point was before it was marked as not visible.
    @ObservationIgnored private var last: [PhotoPoint.Part: CGPoint] = [:]
    @ObservationIgnored private var reader: Task<Void, Never>?
    @ObservationIgnored private var chooser: Task<Void, Never>?
    @ObservationIgnored private var changed = false
    @ObservationIgnored private var cancelled = false

    init?(_ p: PhotoTray.Photo, in tray: PhotoTray) {
        guard let picture = p.picture else { return nil }
        id = p.id; original = p; self.picture = picture; self.tray = tray
    }

    /// Scans the photo again, because only its small copy was kept. That one serves when the file is gone by now.
    func load() async {
        guard scan == nil, !failed else { return }
        let source = original.source, small = picture
        let found = await Task.detached(priority: .userInitiated) { () -> PhotoScan? in
            let image = source.flatMap(PhotoTray.open) ?? small
            return (try? PhotoAnalyzer.scan(image)) ?? (try? PhotoAnalyzer.scanWithoutMask(image))
        }.value
        guard !cancelled, !Task.isCancelled else { return }
        guard var s = found else { failed = true; return }
        if let box = original.box, let same = s.candidates.min(by: { Self.apart($0.box, box) < Self.apart($1.box, box) }) {
            s = s.choosing(same.id)
        }
        scan = s
        points = original.points ?? s.points
        remember()
        if original.points != nil || original.box != nil || !s.hasMask { read() }
    }

    private static func apart(_ a: CGRect, _ b: CGRect) -> CGFloat {
        abs(a.minX - b.minX) + abs(a.minY - b.minY) + abs(a.maxX - b.maxX) + abs(a.maxY - b.maxY)
    }

    private func remember() { for p in points { if let at = p.position { last[p.part] = at } } }

    // MARK: Choosing

    var candidates: [PhotoScan.Candidate] { scan?.candidates ?? [] }
    var chosenBox: CGRect? { scan.flatMap { s in s.chosen.map { s.candidates[$0].box } } }

    /// The smallest object under the click: a toy lying in front of the animal has its box inside the animal's.
    func choose(at p: CGPoint) {
        let hit = candidates.filter { $0.box.contains(p) }.min { $0.box.width * $0.box.height < $1.box.width * $1.box.height }
        if let hit { choose(hit.id) }
    }

    func choose(_ candidate: Int) {
        guard let scan, scan.chosen != candidate, candidates.indices.contains(candidate) else { return }
        chooser?.cancel()
        chooser = Task {
            let s = await Task.detached(priority: .userInitiated) { scan.choosing(candidate) }.value
            guard !Task.isCancelled, !cancelled else { return }
            self.scan = s
            points = s.points; last = [:]
            remember(); read()
        }
    }

    // MARK: Points

    func position(_ part: PhotoPoint.Part) -> CGPoint? { points.first { $0.part == part }?.position }

    /// nil: not visible in this photo.
    func place(_ part: PhotoPoint.Part, at p: CGPoint?) {
        guard scan != nil, let i = points.firstIndex(where: { $0.part == part }) else { return }
        let new = p.map { CGPoint(x: min(1, max(0, $0.x)), y: min(1, max(0, $0.y))) }
        guard points[i].position != new else { return }
        points[i].position = new
        if let new { last[part] = new }
        read()
    }

    func nudge(_ part: PhotoPoint.Part, x: Double, y: Double) {
        if let p = position(part) { place(part, at: CGPoint(x: p.x + x, y: p.y + y)) }
    }

    func setVisible(_ part: PhotoPoint.Part, _ on: Bool) {
        guard on != (position(part) != nil) else { return }
        let box = chosenBox ?? CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        place(part, at: on ? last[part] ?? CGPoint(x: box.midX, y: box.midY) : nil)
    }

    var isCorrected: Bool { scan.map { $0.points != points } ?? false }

    /// Back to where the points were found.
    func reset() {
        guard let scan, isCorrected else { return }
        points = scan.points
        remember(); read()
    }

    // MARK: Closing

    func done() {
        tray?.check(id)
        tray?.opened = nil
    }

    /// The photo says again what it said before.
    func cancel() {
        cancelled = true
        chooser?.cancel()
        tray?.restore(original)
        tray?.opened = nil
    }

    /// Off the main thread, and never more than one at a time: a drag brings more changes than can be read.
    /// Keeps going after `done`, so that the last change always counts.
    private func read() {
        changed = true
        guard reader == nil else { return }
        reader = Task {
            while changed, !cancelled, let scan {
                changed = false
                let points = points, corrected = isCorrected, box = chosenBox
                let r = await Task.detached(priority: .userInitiated) { scan.reading(with: points) }.value
                if !cancelled { tray?.correct(id, box: box, points: corrected ? points : nil, reading: r) }
            }
            reader = nil
        }
    }
}
