# Using Janus Emulator

## 1. Pick a variant

| | Rooted | Stock |
|---|---|---|
| AVD name | `Janus_Pixel8_API35` | `Janus_Pixel8_API35_Stock` |
| Root | Magisk 31.1, Zygisk when needed | None |
| Magisk modules | Installed and verified | Skipped |
| Your APKs | Installed | Installed |
| Proxy CA | Trusted by every app (system CA) | Only apps that opt in |

Both can live side by side. Switching re-checks every step for that variant.

## 2. Press Set Up

Janus runs an ordered pipeline. Every step **checks first** and only does work when something is missing, so it's safe to run again or quit halfway.

**Prerequisites:** Mac check → Java 17 → SDK tools → SDK licenses → platform-tools → emulator → system image → Magisk download (checksum verified against the official release) → bundled apps and modules.

**Emulator setup:**

1. **Create emulator.** `avdmanager` creates the Pixel 8 AVD. RAM and CPU are sized to your Mac (2 GB on 8 GB Macs, 3 GB on 16 GB, 4 GB above that).
2. **Root with Magisk** (rooted only). Janus boots the emulator stock once, runs Magisk's `magiskboot` on it to patch the ramdisk (the same steps as Magisk's own `boot_patch.sh`), and saves the result to `~/Library/Application Support/JanusEmulator/avd/Janus_Pixel8_API35/ramdisk-magisk.img`. The shared system image is never modified. To un-root, delete that file.
3. **First boot.** A cold boot, with `-ramdisk ramdisk-magisk.img` for the rooted variant.
4. **Magisk app** is installed.
5. **Grant root.** No tap needed: the patched ramdisk carries a small init script (`overlay.d/janus.rc`) that sets Magisk's "allow Shell" policy at every boot, so `adb shell su` works right away. If you use an older patched ramdisk, Magisk shows a prompt in the emulator window instead; tap **Grant**.
6. **Install apps**, then **install modules** (with Zygisk and one reboot), then **verify** everything.

## 3. Launch, stop, root shell

The **Emulator** card has:

- **Launch:** cold boot, never snapshots (snapshots can leave adb stuck "offline").
- **Stop:** a clean shutdown (`sync` → power off → wait → `emu kill` as a last resort).
- **Root shell:** opens Terminal with `adb shell su`. macOS asks once for Automation permission.
- **Copy MCP path:** puts the path of `janus-mcp` on your clipboard (see [Connect AI Agents](Connect-AI-Agents.md)).
- **Clear cache & files:** stops any running Janus emulator and deletes everything Janus created: both emulators (`Janus_Pixel8_API35` and `Janus_Pixel8_API35_Stock`) with all their apps and data, the patched ramdisk, the Magisk download, logs and proxy settings. It asks first and shows how much space it frees. The Android SDK, the system image and emulators you made yourself (for example in Android Studio) are kept. Press **Set Up** afterwards to build everything fresh.

## Logs

Each step shows its own log in the app. The emulator's output goes to `~/Library/Application Support/JanusEmulator/logs/emulator.log`.
