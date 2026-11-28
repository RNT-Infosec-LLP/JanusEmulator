import Foundation

/// janus-mcp — Model Context Protocol server for the Janus rooted Android emulator.
///
///   janus-mcp                      stdio transport (Claude, Cursor, opencode, Codex, Gemini, Antigravity…)
///   janus-mcp --http [--port N]    Streamable HTTP on 127.0.0.1 with a secret URL path (ChatGPT via a tunnel)
///   janus-mcp --version
///
/// Environment: JANUS_AVD overrides which AVD is controlled. JANUS_MCP_TOKEN fixes the HTTP secret.
@main
struct JanusMCP {
    static let name = "janus-emulator"
    static let version = "1.0.2"

    static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        if args.contains("--version") { print("\(name) \(version)"); return }
        if args.contains("--help") || args.contains("-h") {
            print("""
            \(name) \(version) — MCP server for the Janus rooted Android emulator

            Usage:
              janus-mcp                    run over stdio (default)
              janus-mcp --http [--port N]  run over HTTP on 127.0.0.1 (default port 8765)

            Environment:
              JANUS_AVD        AVD to control (default \(JanusConfig.avdName))
              JANUS_MCP_TOKEN  secret path segment for --http (random if unset)
            """)
            return
        }

        let paths = await Paths.resolve()
        let server = MCPServer(tools: JanusTools(paths: paths))

        if args.contains("--http") {
            var port: UInt16 = 8765
            if let i = args.firstIndex(of: "--port"), i + 1 < args.count, let p = UInt16(args[i + 1]) { port = p }
            let token = ProcessInfo.processInfo.environment["JANUS_MCP_TOKEN"] ?? UUID().uuidString.lowercased()
            await HTTPTransport(server: server, port: port, token: token).run()
        } else {
            await StdioTransport(server: server).run()
        }
    }
}

/// Logs go to stderr: stdout belongs to the protocol.
func logErr(_ message: String) {
    FileHandle.standardError.write(Data("[janus-mcp] \(message)\n".utf8))
}
