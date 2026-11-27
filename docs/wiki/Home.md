# Janus Emulator

**A rooted Android emulator on your Mac in one click, which your AI agent can drive too.**

Janus Emulator is a native macOS app (Swift 6 / SwiftUI, no dependencies). It sets up a Pixel 8 · Android 15 emulator, roots it with Magisk 31.1, installs your apps and Magisk modules, routes all traffic through your proxy, and exposes everything to AI agents through a built-in MCP server (`janus-mcp`).

## Start here

| Page | What's in it |
|---|---|
| [Installation](Installation.md) | Download the DMG, first launch, requirements |
| [Using Janus Emulator](Using-Janus-Emulator.md) | Rooted vs Stock, Set Up, Launch, root shell, the setup pipeline |
| [Apps and Magisk Modules](Apps-and-Magisk-Modules.md) | Bundling your own APKs and modules |
| [Traffic Interception](Traffic-Interception.md) | Burp / mitmproxy / Charles, CA install, QUIC block |
| [Connect AI Agents](Connect-AI-Agents.md) | MCP setup for Claude, Cursor, ChatGPT, Codex, Gemini and more |
| [Building from Source](Building-from-Source.md) | Xcode build, tests, making the DMG |
| [Troubleshooting](Troubleshooting.md) | Common problems and fixes |

## At a glance

- **Macs:** Apple silicon only (M1 through M6), macOS 14 Sonoma or newer
- **Emulator:** Pixel 8 · Android 15 (API 35) · Google Play · arm64
- **Root:** Magisk 31.1, with Zygisk turned on automatically when a module needs it
- **MCP:** 17 tools over stdio, or over HTTP with a secret token

## Responsible use

Janus is built for security research, app testing and development on software you own or are authorized to test. The MCP server gives connected agents root on the emulator and access to files on your Mac, so connect only agents you trust.
