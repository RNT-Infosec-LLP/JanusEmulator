# Connect the Janus emulator to an AI agent (MCP)

Janus Emulator ships an **MCP server**, `janus-mcp`, inside the app. Any agent that speaks the [Model Context Protocol](https://modelcontextprotocol.io) can use it to drive Janus emulators, both the Magisk-rooted one and the stock one. It can start them, run root shell commands, install APKs, take screenshots, tap and type, read logcat, inspect Magisk modules, and send all traffic through Burp or mitmproxy.

- [What the agent can do](#what-the-agent-can-do)
- [Before you start](#before-you-start)
- [Claude Code](#claude-code) · [Claude Desktop](#claude-desktop) · [Cursor](#cursor) · [opencode](#opencode) · [Antigravity](#antigravity) · [ChatGPT](#chatgpt) · [Codex CLI](#codex-cli) · [Gemini CLI](#gemini-cli) · [VS Code (Copilot)](#vs-code-github-copilot) · [Windsurf](#windsurf) · [Anything else](#any-other-mcp-client)
- [Options](#options) · [Try it](#try-it) · [Troubleshooting](#troubleshooting) · [Security](#security)

---

## What the agent can do

| Tool | What it does | Changes things? |
|---|---|---|
| `emulator_status` | Each Janus emulator (rooted and stock): stopped / booting / running, serial, Android and Magisk version, proxy | No |
| `emulator_start` | Cold-boots `variant: "rooted"` (default) or `"stock"`, optionally headless, and waits for boot | Yes |
| `emulator_stop` | Clean shutdown of whichever Janus emulator is running | Yes |
| `proxy_get` | Traffic-proxy settings and whether the running emulator uses them | No |
| `proxy_set` | Sends all emulator traffic to a proxy (Burp, mitmproxy…), or turns it off | Yes |
| `proxy_install_ca` | Installs the proxy's CA certificate (trusted system CA on the rooted emulator) | Yes |
| `adb_shell` | Runs a shell command; `root: true` runs it as root through Magisk `su` | Yes |
| `install_apk` | Installs an APK from your Mac (replaces existing, grants permissions) | Yes |
| `list_packages` | Installed packages, optionally filtered or third-party only | No |
| `launch_app` | Opens an app by package name | Yes |
| `screenshot` | PNG of the screen, returned as an image | No |
| `ui_dump` | View hierarchy XML (text, IDs, bounds) for finding what to tap | No |
| `ui_input` | `tap`, `swipe`, `text`, `key` (HOME, BACK, ENTER…) | Yes |
| `logcat` | Recent log lines, filter by text or app | No |
| `push_file` / `pull_file` | Copy files between Mac and device | Yes |
| `magisk_modules` | Installed modules, their state and description, and whether Zygisk is on | No |

Tools are marked with MCP read-only and destructive hints, so clients that support them can auto-approve the safe ones and ask before the rest.

---

## Before you start

1. Install **Janus Emulator** in `/Applications` and run **Set Up** once, so the SDK and the emulator exist.
2. The server binary is at:

   ```
   /Applications/Janus Emulator.app/Contents/MacOS/janus-mcp
   ```

   In the app, **Emulator → Copy MCP path** puts the exact path on your clipboard. Use it if the app lives somewhere else.

3. Check that it runs:

   ```bash
   "/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp" --version
   ```

   It should print `janus-emulator` and the app version (for example `janus-emulator 1.0.1`).

> The path contains a space. In JSON and TOML configs, put the whole path in one string, exactly as shown. Don't escape the space.

The agent doesn't need the emulator running first; it can call `emulator_start` itself.

---

## Claude Code

```bash
claude mcp add janus-emulator --scope user -- "/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp"
```

- `--scope user` makes it available in every project. Leave it out to add it to the current project only.
- Check with `claude mcp list`, or type `/mcp` inside Claude Code.

## Claude Desktop

Open **Settings → Developer → Edit Config**. That opens `~/Library/Application Support/Claude/claude_desktop_config.json`. Add:

```json
{
  "mcpServers": {
    "janus-emulator": {
      "command": "/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp"
    }
  }
}
```

Quit and reopen Claude Desktop. The tools appear under the tools (🔨) menu in a chat.

## Cursor

Global: `~/.cursor/mcp.json`. Per project: `.cursor/mcp.json` in the repo.

```json
{
  "mcpServers": {
    "janus-emulator": {
      "command": "/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp"
    }
  }
}
```

Then open **Cursor Settings → MCP** and make sure `janus-emulator` is enabled (green dot). Use it from Agent mode.

## opencode

Global: `~/.config/opencode/opencode.json`. Per project: `opencode.json` in the repo.

```json
{
  "$schema": "https://opencode.ai/config.json",
  "mcp": {
    "janus-emulator": {
      "type": "local",
      "command": ["/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp"],
      "enabled": true
    }
  }
}
```

opencode takes `command` as an **array**, not a string.

## Antigravity

1. Open the Agent panel, click **⋯ → MCP Servers → Manage MCP Servers → View raw config**.
2. That opens `mcp_config.json` (usually `~/.gemini/antigravity/mcp_config.json`). Add:

```json
{
  "mcpServers": {
    "janus-emulator": {
      "command": "/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp"
    }
  }
}
```

3. Save, then click **Refresh** in Manage MCP Servers.

## ChatGPT

ChatGPT can't start programs on your Mac. It only connects to MCP servers over **HTTPS on the internet** (custom connectors in **Developer mode**). So you run `janus-mcp` in HTTP mode and expose it through a tunnel.

> ⚠️ **Read [Security](#security) first.** Anyone who has the URL gets a **root shell** on your emulator and can read and write files on your Mac through `push_file`/`pull_file`. Only do this while you're using it, and stop the tunnel afterwards.

1. **Start the server in HTTP mode** with a long random secret:

   ```bash
   export JANUS_MCP_TOKEN="$(openssl rand -hex 24)"
   "/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp" --http --port 8765
   ```

   It prints `http://127.0.0.1:8765/mcp/<token>`. It only listens on 127.0.0.1, so nothing else on your network can reach it.

2. **Open a tunnel** in a second terminal (Cloudflare shown; ngrok works the same way):

   ```bash
   cloudflared tunnel --url http://127.0.0.1:8765
   ```

   It prints a URL like `https://random-words.trycloudflare.com`.

3. **Enable Developer mode in ChatGPT:** **Settings → Apps & Connectors → Advanced settings → Developer mode**. This needs a plan that includes it.

4. **Create the connector:** **Settings → Apps & Connectors → Create**.
   - **MCP Server URL:** `https://random-words.trycloudflare.com/mcp/<token>` (the tunnel URL plus `/mcp/` and your token)
   - **Authentication:** No authentication. The secret token in the path is the authentication.

5. In a chat, open **+ → Developer mode** and pick the Janus connector.

When you're done, stop the tunnel (Ctrl-C) and the server. Use a new token next time.

## Codex CLI

`~/.codex/config.toml`:

```toml
[mcp_servers.janus-emulator]
command = "/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp"
```

## Gemini CLI

`~/.gemini/settings.json` (or `.gemini/settings.json` in a project):

```json
{
  "mcpServers": {
    "janus-emulator": {
      "command": "/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp"
    }
  }
}
```

Check with `/mcp` inside Gemini CLI.

## VS Code (GitHub Copilot)

`.vscode/mcp.json` in your workspace (or run **MCP: Add Server** from the Command Palette):

```json
{
  "servers": {
    "janus-emulator": {
      "type": "stdio",
      "command": "/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp"
    }
  }
}
```

Use it from Copilot Chat in **Agent** mode.

## Windsurf

`~/.codeium/windsurf/mcp_config.json`:

```json
{
  "mcpServers": {
    "janus-emulator": {
      "command": "/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp"
    }
  }
}
```

## Any other MCP client

- **Local (stdio) clients:** command `/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp`, no arguments.
- **HTTP-only clients:** run `janus-mcp --http` and use `http://127.0.0.1:8765/mcp/<token>`, or send `Authorization: Bearer <token>` to `http://127.0.0.1:8765/mcp`.

Config file locations change between releases. If a path above doesn't exist, check your tool's MCP docs; the command itself never changes.

---

## Options

| Setting | How | Default |
|---|---|---|
| Which emulator | `variant` argument of `emulator_start`, or env `JANUS_AVD` to pin one AVD | rooted (`Janus_Pixel8_API35`); stock is `Janus_Pixel8_API35_Stock` |
| HTTP mode | `--http` | off (stdio) |
| HTTP port | `--port 8765` | 8765 |
| HTTP secret | env `JANUS_MCP_TOKEN` | random each start |

To drive a different AVD, for example one you made in Android Studio, add an `env` block. Claude Desktop, Cursor, Antigravity, Gemini and Windsurf all use the same shape:

```json
"janus-emulator": {
  "command": "/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp",
  "env": { "JANUS_AVD": "RootedPixel" }
}
```

In opencode the key is `"environment"`. In Claude Code, use `claude mcp add janus-emulator -e JANUS_AVD=RootedPixel -- "…/janus-mcp"`.

---

## Try it

Ask your agent things like:

- "Start the Janus emulator and tell me if it's rooted."
- "Install ~/Downloads/target.apk, open it, and take a screenshot."
- "List the third-party apps and dump `/data/data/<package>/shared_prefs` as root."
- "Which Magisk modules are active? Is Zygisk on?"
- "Open Settings, find the Wi-Fi page using the UI dump, and tap it."
- "Show me the last 200 logcat lines for com.example.app that mention 'token'."
- "Proxy all traffic to Burp on 127.0.0.1:8080, install ~/Downloads/cacert.der, restart the emulator, then open the app."
- "Start the stock emulator and check whether the app still works without root."

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| Client says the server failed to start | Run the `--version` command above. If macOS blocks it, open the app once so Gatekeeper approves the bundle. |
| `isn't running. Call emulator_start first.` | Expected when the emulator is off. Ask the agent to start it, or press **Launch** in the app. |
| `emulator_start` says the emulator isn't installed | Open Janus Emulator and finish **Set Up**. |
| Always "stopped" even though an emulator is open | The server only controls `JANUS_AVD`. Set it to that AVD's name (`emulator -list-avds` shows names). |
| `root: true` commands fail | On the stock emulator that's expected. On the rooted one, root hasn't been granted yet: tap **Grant** in the Magisk prompt in the emulator window once. |
| Proxy sees some traffic but not all | Restart the emulator after `proxy_set`. Capturing apps that ignore the system proxy only starts at launch. |
| HTTPS fails through the proxy | Install the proxy's CA with `proxy_install_ca`, then reboot. On the stock emulator, apps only trust it if they opt in, so use the rooted one. |
| Tools don't show up in the client | Restart the client after editing its config. Check for JSON syntax errors, such as a trailing comma. |
| ChatGPT can't connect | The URL must be the **https** tunnel URL plus `/mcp/<token>`. Check the tunnel is still running and the token matches. |

Server logs go to **stderr**. Most clients show them in their MCP log panel. In Claude Code, run `claude --debug`.

---

## Security

- **Root access.** Anything connected to `janus-mcp` can run root commands on the emulator. Only connect agents you trust, and keep your client's tool-approval prompts on for destructive tools (`adb_shell`, `install_apk`, `push_file`, `pull_file`, `emulator_stop`).
- **Your Mac's files.** `install_apk`, `push_file` and `pull_file` read and write paths on your Mac as your user.
- **Stdio mode is local.** The agent starts its own copy of the server; nothing listens on the network.
- **HTTP mode** listens on 127.0.0.1 only and rejects every request without the secret token. Exposing it with a tunnel makes it reachable from the internet. Use a long random token, share the URL with no one, and stop the tunnel when you're done.
- The emulator is a VM. Commands affect the emulated device, not macOS itself, except for the file-transfer tools above.

---

*Janus Emulator · Crafted by RNT Infosec*
