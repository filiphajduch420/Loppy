import Foundation
import Network

/// A tiny web server on 127.0.0.1 that can also misbehave.
final class Server: Sendable {
    struct Reply: Sendable {
        var status = 200, headers: [String: String] = [:], body = Data()
        /// What the header says; more than `body` means that the connection breaks in the middle, nil says nothing.
        var length: Int?
        init(_ status: Int = 200, _ body: Data = Data(), headers: [String: String] = [:]) {
            self.status = status; self.body = body; self.headers = headers; length = body.count
        }
    }
    private let listener: NWListener
    let port: UInt16

    init(_ answer: @escaping @Sendable (_ path: String, _ request: String) -> Reply) async throws {
        let p = NWParameters.tcp
        p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let l = try NWListener(using: p)
        l.newConnectionHandler = { c in
            c.start(queue: .global())
            c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { d, _, _, _ in
                let request = String(decoding: d ?? Data(), as: UTF8.self)
                let r = answer(request.split(separator: " ").dropFirst().first.map(String.init) ?? "", request)
                var head = "HTTP/1.1 \(r.status) X\r\nConnection: close\r\n"
                if let n = r.length { head += "Content-Length: \(n)\r\n" }
                for (k, v) in r.headers { head += "\(k): \(v)\r\n" }
                c.send(content: Data((head + "\r\n").utf8) + r.body, contentContext: .finalMessage, isComplete: true,
                       completion: .contentProcessed { _ in c.cancel() })
            }
        }
        listener = l
        port = try await withCheckedThrowingContinuation { k in
            l.stateUpdateHandler = { s in
                switch s {
                case .ready: l.stateUpdateHandler = nil; k.resume(returning: l.port!.rawValue)
                case .failed(let e): l.stateUpdateHandler = nil; k.resume(throwing: e)
                default: break
                }
            }
            l.start(queue: .global())
        }
    }
    deinit { listener.cancel() }
    var feed: URL { URL(string: "http://127.0.0.1:\(port)/latest.json")! }
}
