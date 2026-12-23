import Foundation

// The only file of the app that uses the network; scripts/check.sh makes sure of it. It sends plain GET requests: no
// cookies, no version, no language, nothing about the Mac.

public enum FeedAnswer: Sendable {
    case notModified
    /// 404: nothing is published, or the repository is private.
    case nothing
    case fresh(Data, etag: String?)
}

public extension UpdateSource {
    func ask(etag: String?) async throws(UpdateProblem) -> FeedAnswer {
        var r = URLRequest(url: feed)
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        if let etag { r.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        let (code, data, tag) = try await Transfer.run(r, from: self, limit: 1_000_000, to: nil, progress: nil)
        switch code {
        case 200: return .fresh(data, etag: tag)
        case 304: return .notModified
        case 404: return .nothing
        default: throw .server(code)
        }
    }

    internal func download(_ url: URL, to file: URL, limit: Int, progress: (@Sendable (Double) -> Void)? = nil) async throws(UpdateProblem) {
        guard mayBeSent(to: url) else { throw .answer }
        let handle: FileHandle
        do {
            try Data().write(to: file, options: .withoutOverwriting)
            handle = try FileHandle(forWritingTo: file)
        } catch { throw .replacing(error.localizedDescription) }
        defer { try? handle.close() }
        let (code, _, _) = try await Transfer.run(URLRequest(url: url), from: self, limit: limit, to: handle, progress: progress)
        if code == 404 { throw .incomplete }
        if code != 200 { throw .server(code) }
    }
}

/// One request. It stops as soon as more arrives than allowed, or when it is sent somewhere it has no business.
/// Unchecked: after `run` everything in here happens on the session's own queue, one call after the other.
private final class Transfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    typealias Result = (code: Int, data: Data, etag: String?)
    private let source: UpdateSource, limit: Int, file: FileHandle?, progress: (@Sendable (Double) -> Void)?
    private var data = Data(), received = 0, shown = 0.0, problem: UpdateProblem?
    private var done: CheckedContinuation<Swift.Result<Result, UpdateProblem>, Never>?

    private init(_ source: UpdateSource, _ limit: Int, _ file: FileHandle?, _ progress: (@Sendable (Double) -> Void)?) {
        self.source = source; self.limit = limit; self.file = file; self.progress = progress
    }

    static func run(_ request: URLRequest, from source: UpdateSource, limit: Int, to file: FileHandle?,
                    progress: (@Sendable (Double) -> Void)?) async throws(UpdateProblem) -> Result {
        let c = URLSessionConfiguration.ephemeral
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.urlCache = nil; c.httpCookieStorage = nil; c.urlCredentialStorage = nil
        c.timeoutIntervalForRequest = 30; c.timeoutIntervalForResource = 1800
        c.tlsMinimumSupportedProtocolVersion = .TLSv12
        // Without these two the system would send its version and the owner's languages.
        c.httpAdditionalHeaders = ["User-Agent": "Loppy", "Accept-Language": "en"]
        let t = Transfer(source, limit, file, progress)
        let session = URLSession(configuration: c, delegate: t, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        return try await withCheckedContinuation { t.done = $0; session.dataTask(with: request).resume() }.get()
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest n: URLRequest,
                    completionHandler answer: @escaping (URLRequest?) -> Void) {
        if let u = n.url, source.mayBeSent(to: u) { answer(n) } else { problem = .answer; answer(nil) }
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive r: URLResponse,
                    completionHandler answer: @escaping (URLSession.ResponseDisposition) -> Void) {
        if problem == nil, r.expectedContentLength > limit { problem = .notGenuine }
        answer(problem == nil ? .allow : .cancel)
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive d: Data) {
        guard problem == nil else { return }
        received += d.count
        if received > limit { problem = .notGenuine }
        else if let file { do { try file.write(contentsOf: d) } catch { problem = .replacing(error.localizedDescription) } }
        else { data += d }
        if problem != nil { dataTask.cancel(); return }
        let all = dataTask.response?.expectedContentLength ?? 0, part = Double(received) / Double(max(all, 1))
        if all > 0, part >= shown + 0.01 { shown = part; progress?(min(1, part)) }
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError e: (any Error)?) {
        if let problem { done?.resume(returning: .failure(problem)) }
        else if let e { done?.resume(returning: .failure(.network(e.localizedDescription))) }
        else {
            let h = task.response as? HTTPURLResponse       // nil for a file
            done?.resume(returning: .success((h?.statusCode ?? 200, data, h?.value(forHTTPHeaderField: "ETag"))))
        }
        done = nil
    }
}
