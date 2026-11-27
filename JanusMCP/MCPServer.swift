import Foundation

/// Minimal MCP (JSON-RPC 2.0) server: initialize, ping, tools/list, tools/call.
final class MCPServer: Sendable {
    static let supportedVersions = ["2025-06-18", "2025-03-26", "2024-11-05"]

    private let tools: JanusTools

    init(tools: JanusTools) { self.tools = tools }

    /// Handles one raw JSON-RPC message (or batch). Returns the response body, or nil for notifications.
    func handle(_ data: Data) async -> Data? {
        guard let json = try? JSONSerialization.jsonObject(with: data) else {
            return encode(error(id: NSNull(), code: -32700, message: "Parse error"))
        }
        if let batch = json as? [[String: Any]] {
            var replies: [[String: Any]] = []
            for message in batch { if let r = await handleMessage(message) { replies.append(r) } }
            return replies.isEmpty ? nil : try? JSONSerialization.data(withJSONObject: replies)
        }
        guard let message = json as? [String: Any] else {
            return encode(error(id: NSNull(), code: -32600, message: "Invalid Request"))
        }
        return await handleMessage(message).flatMap(encode)
    }

    private func handleMessage(_ message: [String: Any]) async -> [String: Any]? {
        let method = message["method"] as? String
        let params = message["params"] as? [String: Any] ?? [:]
        guard let id = message["id"] else { return nil } // notification (e.g. notifications/initialized)

        switch method {
        case "initialize":
            let requested = params["protocolVersion"] as? String
            let version = requested.flatMap { Self.supportedVersions.contains($0) ? $0 : nil } ?? Self.supportedVersions[0]
            return result(id: id, [
                "protocolVersion": version,
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": JanusMCP.name, "title": "Janus Emulator", "version": JanusMCP.version],
                "instructions": """
                Controls Janus Android emulators (\(JanusConfig.deviceDisplayName), \(JanusConfig.androidVersion)) on this Mac: \
                a Magisk-rooted one and a stock one. Call emulator_status first; use emulator_start (variant rooted or stock) \
                if none is running. adb_shell with root=true runs commands as root (rooted emulator only). Use screenshot and \
                ui_dump to see the screen, ui_input to interact. proxy_set routes all traffic through Burp/mitmproxy; \
                proxy_install_ca installs the proxy's CA.
                """,
            ])
        case "ping":
            return result(id: id, [:])
        case "tools/list":
            return result(id: id, ["tools": JanusTools.definitions])
        case "tools/call":
            guard let name = params["name"] as? String else {
                return error(id: id, code: -32602, message: "Missing tool name")
            }
            let arguments = params["arguments"] as? [String: Any] ?? [:]
            guard JanusTools.definitions.contains(where: { $0["name"] as? String == name }) else {
                return error(id: id, code: -32602, message: "Unknown tool: \(name)")
            }
            let output = await tools.call(name, arguments)
            return result(id: id, output.json)
        default:
            return error(id: id, code: -32601, message: "Method not found: \(method ?? "nil")")
        }
    }

    private func result(id: Any, _ value: [String: Any]) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "result": value]
    }

    private func error(id: Any, code: Int, message: String) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
    }

    private func encode(_ object: [String: Any]) -> Data? {
        try? JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes])
    }
}

/// Newline-delimited JSON-RPC over stdin/stdout.
struct StdioTransport {
    let server: MCPServer

    func run() async {
        logErr("ready on stdio (AVD \(JanusConfig.targetAVD))")
        let out = FileHandle.standardOutput
        do {
            for try await line in FileHandle.standardInput.bytes.lines {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { continue }
                if let reply = await server.handle(Data(trimmed.utf8)) {
                    out.write(reply + Data("\n".utf8))
                }
            }
        } catch {
            logErr("stdin closed: \(error)")
        }
    }
}
