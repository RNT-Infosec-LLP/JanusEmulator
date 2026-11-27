<div align="center">

<img src="docs/assets/janus-logo.png" width="140" alt="Janus Emulator logo" />

# Janus Emulator

### A rooted Android emulator on your Mac in one click, which your AI agent can drive too.

Magisk root, your apps, your modules, full traffic interception and a built-in **MCP server**,<br/>
in a native macOS app that looks as good as it works.

<br/>

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)
![Apple Silicon M1–M6](https://img.shields.io/badge/Apple%20Silicon-M1%E2%80%93M6-A8EEFF?logoColor=111)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![Android 15](https://img.shields.io/badge/Android-15%20%C2%B7%20API%2035-B8F5D8?logo=android&logoColor=111)
![Magisk 31.1](https://img.shields.io/badge/Magisk-31.1-D2C6FF)
![MCP](https://img.shields.io/badge/MCP-ready-FFC8DE)
![Dependencies](https://img.shields.io/badge/dependencies-0-B8F5D8)

<br/>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/janus-night.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/janus-day.png" />
  <img src="docs/assets/janus-day.png" width="860" alt="Janus Emulator: setup checklist, emulator controls, traffic proxy and log, in a soft clay interface" />
</picture>

<sub>Day and Night themes. The screenshot follows your GitHub theme.</sub>

</div>

---

## Why Janus?

Rooting an Android emulator usually means a 20-step ritual: install a JDK, find the right SDK packages, accept licenses, create an AVD, patch a ramdisk with Magisk, cold-boot, tap Grant, sideload apps, push modules, turn on Zygisk, reboot, set a proxy, convert and hash a CA certificate…

**Janus does all of it for you, then gets out of the way.**

- 🔍 **It checks** what's already on your Mac (Java, SDK, emulator, system image, Magisk).
- 📦 **It installs** only what's missing. No sudo, no Homebrew required.
- 🤖 **It creates** a Pixel 8 · Android 15 emulator, roots it with Magisk, and loads your apps and modules.
- 🧠 **It exposes** the whole thing to AI agents through MCP, so Claude, Cursor, opencode, ChatGPT and others can operate the device for you.

There's no login and no settings page. Open it, press **Set Up**, done.

---

## ✨ Features

<table>
<tr>
<td width="50%" valign="top">

### 🔓 Rooted or Stock: your pick
Flip one switch. **Rooted** gets Magisk, Zygisk and your modules. **Stock** is plain Android with no root, for testing how apps behave on a normal phone. Both can live side by side.

### 📲 Your apps and modules, pre-installed
Drop APKs into `Payload/APK` and Magisk modules into `Payload/Modules`. Janus installs every one and **verifies** each package is present and each module is *active*. Zygisk is turned on automatically when a module ships Zygisk libraries.

### 🛰️ Intercept *all* traffic
Point it at Burp, mitmproxy or Charles. Janus routes **every TCP connection** from the emulator through your proxy, even apps that ignore Android's proxy setting. On the rooted emulator it also blocks QUIC so HTTP/3 falls back to TCP, and installs your CA as a **trusted system certificate**.

</td>
<td width="50%" valign="top">

### 🤖 Built-in MCP server
`janus-mcp` ships inside the app. **17 tools**: boot, root shell, install, screenshot, UI dump, tap and type, logcat, file transfer, Magisk modules, proxy control. Works over stdio, or over HTTP with a secret token.

### 🎨 A UI you'll actually enjoy
Soft **claymorphism**, pastel neon accents, a cyberpunk helmet logo, and **Day / Night / Auto** themes. Every step shows live status, progress and its own log.

### ⚡ Native, tiny, zero dependencies
Pure Swift 6 and SwiftUI. No Electron, no Python runtime, no third-party packages. Tuned for **every Apple silicon Mac, M1 through M6**: emulator RAM and CPU scale to your machine.

</td>
</tr>
</table>

---

## 🚀 Quick start

### Download

Grab **`JanusEmulator-1.0.1-arm64.dmg`** from the [latest release](https://github.com/RNT-Infosec-LLP/JanusEmulator/releases/latest), open it, and drag **Janus Emulator** into **Applications**.

The build is ad-hoc signed, not notarized yet, so the first launch needs one extra step: right-click the app, choose **Open**, then confirm. You can also run:

```bash
xattr -dr com.apple.quarantine "/Applications/Janus Emulator.app"
```

### Build from source

```bash
git clone https://github.com/RNT-Infosec-LLP/JanusEmulator.git && cd JanusEmulator
open JanusEmulator.xcodeproj          # ⌘R to run
```

`Payload/APK` and `Payload/Modules` are empty in git. Add your own APKs and Magisk modules before you build. To produce the installer, run `./scripts/make-dmg.sh`.

1. Pick **Rooted** or **Stock**.
2. Press **Set Up**. Janus downloads Magisk, creates and roots the emulator, and installs your apps and modules.
3. Press **Launch**. That's it.

Prefer the command line?

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project JanusEmulator.xcodeproj -scheme JanusEmulator -configuration Release build
```

---

## 🧠 Let your AI agent drive the emulator

One line for **Claude Code**:

```bash
claude mcp add janus-emulator --scope user -- "/Applications/Janus Emulator.app/Contents/MacOS/janus-mcp"
```

Then just ask:

> *"Start the rooted emulator, proxy all traffic to Burp on 8080, install `~/Downloads/target.apk`, open it, and show me a screenshot and any logcat lines mentioning 'token'."*

| Tool | What it does |
|---|---|
| `emulator_status` · `emulator_start` · `emulator_stop` | Boot rooted or stock, headless or windowed |
| `adb_shell` | Any shell command, **as root** with `root: true` |
| `install_apk` · `list_packages` · `launch_app` | Manage apps |
| `screenshot` · `ui_dump` · `ui_input` | See the screen and tap, swipe, type or press keys |
| `logcat` · `push_file` · `pull_file` | Logs and files |
| `magisk_modules` | Module state and Zygisk status |
| `proxy_get` · `proxy_set` · `proxy_install_ca` | Traffic interception |

**Works with:** Claude Code · Claude Desktop · Cursor · opencode · Antigravity · ChatGPT · Codex CLI · Gemini CLI · VS Code Copilot · Windsurf, and anything else that speaks MCP.

👉 **[Step-by-step setup for every agent →](docs/wiki/Connect-AI-Agents.md)**

---

## 🛰️ Traffic interception, done properly

```
 app ──► Android ──► emulator network stack ──► -http-proxy ──► Burp / mitmproxy ──► internet
          │                                         ▲
          └── system proxy (10.0.2.2) ──────────────┘   + QUIC blocked + CA trusted as system
```

| | Rooted | Stock |
|---|:---:|:---:|
| Every TCP connection proxied (even proxy-unaware apps) | ✅ | ✅ |
| Android system proxy set automatically | ✅ | ✅ |
| QUIC / HTTP/3 forced back to TCP | ✅ | — |
| Proxy CA trusted by **all** apps | ✅ | opt-in apps only |

Tested live on Android 15: Google services, DNS-over-TLS (853) and connections straight to IP addresses all went through the proxy.

---

## 🧩 How it works

```mermaid
flowchart LR
    A[Check Mac<br/>M1–M6 · disk · HV] --> B[Java 17]
    B --> C[SDK tools · licenses]
    C --> D[Emulator · system image]
    D --> E[Create AVD]
    E -->|Rooted| F[Patch ramdisk<br/>with Magisk]
    F --> G[Boot · Grant root]
    G --> H[Install APKs]
    H --> I[Install modules<br/>+ Zygisk · reboot]
    E -->|Stock| G2[Boot]
    G2 --> H2[Install APKs]
    I --> V[Verify]
    H2 --> V
```

Every step is **idempotent**: it checks first, does only what's missing, then re-checks. Quit at any point and Janus picks up where it left off. The stock system image is never modified; the Magisk-patched ramdisk is kept per emulator.

---

## 💻 Compatibility

| | |
|---|---|
| **Macs** | Every Apple silicon Mac: M1, M2, M3, M4, M5, M6 and their Pro, Max and Ultra versions |
| **macOS** | 14 Sonoma or newer |
| **Emulator** | Pixel 8 · Android 15 (API 35) · Google Play · arm64 |
| **Memory** | Scales automatically: 2 GB on 8 GB Macs, 3 GB on 16 GB, 4 GB above that |
| **Intel Macs** | Not supported (the app says so clearly) |

---

## 🗺️ Project status

Janus is in **active development**. Here's where it stands:

- [x] Native clay UI with Day / Night / Auto themes
- [x] Prerequisite checks, live on any Mac
- [x] Rooted and Stock emulator variants
- [x] App and Magisk module install with Zygisk, verified on device
- [x] Full-traffic proxy, QUIC block, system CA install (tested live)
- [x] MCP server with 17 tools over stdio and HTTP (tested live)
- [x] Launch / Stop / Root shell
- [ ] Automatic installers for JDK, SDK packages and the system image
- [x] Magisk download, AVD creation and ramdisk patching from the app (no tap needed for root)
- [x] Downloadable `.dmg` installer (ad-hoc signed)
- [ ] Developer ID signed and notarized `.dmg`

⭐ **Star the repo** to follow along. It's the best way to hear about new releases.

---

## 🗂️ Repository layout

```
JanusEmulator/        SwiftUI app: UI, setup engine, steps, services
JanusMCP/             janus-mcp server (stdio + HTTP)
Payload/APK/          APKs installed on every emulator (empty in git: add your own)
Payload/Modules/      Magisk modules installed on the rooted emulator (empty in git)
scripts/make-dmg.sh   Builds the Release app and the .dmg installer
design/logo/          Logo source (build-logo.py) and icon set
docs/SDD.md           Software design document
docs/DESIGN.md        Design system: colors, clay surfaces, typography
docs/wiki/            Wiki source pages (mirrored to the GitHub wiki)
```

To add your own apps or modules, drop them into `Payload/` and rebuild. That's it.

---

## 🔐 Responsible use

Janus is built for **security research, app testing and development** on software you own or are authorized to test. The emulator is a local virtual machine; root access applies to it, not to your Mac. The MCP server gives connected agents root on the emulator and access to files on your Mac, so connect only agents you trust. HTTP mode listens on `127.0.0.1` only and requires a secret token. Read the [security notes](docs/wiki/Connect-AI-Agents.md#security) before exposing it through a tunnel.

---

## 🤝 Contributing

Issues and pull requests are welcome. Good first areas:

- SDK and JDK installers (see the step list in [`docs/SDD.md`](docs/SDD.md))
- More MCP tools (Frida, network capture export)
- More device profiles and Android versions

Before opening a PR, run the tests:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project JanusEmulator.xcodeproj -scheme JanusEmulator test
```

---

## 🙏 Credits

- [Magisk](https://github.com/topjohnwu/Magisk) by topjohnwu, the root that makes it all possible
- The authors of the bundled modules and apps, under their own licenses
- Android Emulator and SDK by Google

<div align="center">
<br/>

**Crafted by RNT Infosec**

<sub>If Janus saved you an afternoon of rooting rituals, a ⭐ goes a long way.</sub>

</div>
