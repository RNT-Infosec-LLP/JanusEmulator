import Foundation
import Network

/// Streamable HTTP transport (JSON responses only, no SSE), bound to 127.0.0.1.
/// The endpoint is `http://127.0.0.1:<port>/mcp/<token>`. Requests to any other path get 404, so the
/// token acts as a bearer secret for clients (like ChatGPT connectors) that can't send custom headers.
/// `Authorization: Bearer <token>` on `/mcp` is accepted too.
struct HTTPTransport {
    let server: MCPServer
    let port: UInt16
    let token: String

    func run() async {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
        params.allowLocalEndpointReuse = true
        guard let listener = try? NWListener(using: params) else {
            logErr("could not listen on 127.0.0.1:\(port)")
            return
        }
        let server = self.server, token = self.token
        listener.newConnectionHandler = { connection in
            HTTPConnection(connection: connection, server: server, token: token).start()
        }
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready:
                logErr("ready on http://127.0.0.1:\(port)/mcp/\(token)  (AVD \(JanusConfig.targetAVD))")
                print("http://127.0.0.1:\(port)/mcp/\(token)")
                fflush(stdout)
            case .failed(let error):
                logErr("listener failed: \(error)")
                exit(1)
            default: break
            }
        }
        listener.start(queue: .global())
        // Keep the process alive.
        while true { try? await Task.sleep(for: .seconds(3600)) }
    }
}

private final class HTTPConnection: @unchecked Sendable {
    let connection: NWConnection
    let server: MCPServer
    let token: String
    private var buffer = Data()

    init(connection: NWConnection, server: MCPServer, token: String) {
        self.connection = connection
        self.server = server
        self.token = token
    }

    func start() {
        connection.start(queue: .global())
        receive()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [self] data, _, isComplete, error in
            if let data { buffer.append(data) }
            if let request = parseRequest() {
                Task { await respond(to: request) }
            } else if isComplete || error != nil {
                connection.cancel()
            } else {
                receive()
            }
        }
    }

    private struct Request { let method: String; let path: String; let headers: [String: String]; let body: Data }

    private func parseRequest() -> Request? {
        guard let headerEnd = buffer.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let head = String(decoding: buffer[..<headerEnd.lowerBound], as: UTF8.self)
        var lines = head.components(separatedBy: "\r\n")
        let requestLine = lines.removeFirst().split(separator: " ")
        guard requestLine.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "0") ?? 0
        let bodyStart = headerEnd.upperBound
        guard buffer.count - bodyStart >= length else { return nil }
        let body = buffer[bodyStart..<(bodyStart + length)]
        return Request(method: String(requestLine[0]), path: String(requestLine[1]), headers: headers, body: Data(body))
    }

    private func authorized(_ request: Request) -> Bool {
        let path = request.path.split(separator: "?").first.map(String.init) ?? request.path
        if path == "/mcp/\(token)" { return true }
        if path == "/mcp", request.headers["authorization"] == "Bearer \(token)" { return true }
        return false
    }

    private func respond(to request: Request) async {
        guard authorized(request) else { return send(404, body: Data("Not found".utf8), type: "text/plain") }
        switch request.method {
        case "POST":
            if let reply = await server.handle(request.body) {
                send(200, body: reply, type: "application/json")
            } else {
                send(202, body: Data(), type: nil)
            }
        case "GET":
            // No server-initiated stream.
            send(405, body: Data(), type: nil, extra: ["Allow": "POST"])
        case "DELETE":
            send(200, body: Data(), type: nil)
        default:
            send(405, body: Data(), type: nil, extra: ["Allow": "POST"])
        }
    }

    private func send(_ status: Int, body: Data, type: String?, extra: [String: String] = [:]) {
        let reason = [200: "OK", 202: "Accepted", 404: "Not Found", 405: "Method Not Allowed"][status] ?? "OK"
        var head = "HTTP/1.1 \(status) \(reason)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n"
        if let type { head += "Content-Type: \(type)\r\n" }
        for (k, v) in extra { head += "\(k): \(v)\r\n" }
        head += "\r\n"
        connection.send(content: Data(head.utf8) + body, completion: .contentProcessed { [connection] _ in
            connection.cancel()
        })
    }
}
