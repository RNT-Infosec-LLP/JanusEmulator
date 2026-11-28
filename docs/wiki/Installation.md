# Installation

## Requirements

| | |
|---|---|
| Mac | Apple silicon: M1, M2, M3, M4, M5, M6 (any Pro / Max / Ultra). Intel Macs are not supported. |
| macOS | 14 Sonoma or newer |
| Disk | At least 20 GB free |
| Java | JDK 17 or newer (needed by the Android SDK tools) |
| Android SDK | cmdline-tools, platform-tools, emulator and the `android-35;google_apis_playstore;arm64-v8a` system image |

Janus checks every requirement on launch and shows what's missing. It downloads Magisk, creates the emulator and roots it by itself. Automatic installers for Java and the SDK packages are still in progress, so install those first if Janus reports them missing (see [Troubleshooting](Troubleshooting.md#java-or-sdk-missing)).

## Install the app

1. Download **`JanusEmulator-<version>-arm64.dmg`** from the [latest release](https://github.com/RNT-Infosec-LLP/JanusEmulator/releases/latest).
2. Optional: check the download against the `.sha256` file attached to the release.

   ```bash
   shasum -a 256 ~/Downloads/JanusEmulator-*-arm64.dmg
   ```

3. Open the DMG and drag **Janus Emulator** into **Applications**.

## First launch

The current build is ad-hoc signed and **not notarized yet**, so macOS Gatekeeper blocks a plain double-click the first time. Do one of the following:

- Right-click **Janus Emulator** in Applications, choose **Open**, then click **Open** again, or
- Clear the quarantine flag:

  ```bash
  xattr -dr com.apple.quarantine "/Applications/Janus Emulator.app"
  ```

After that it opens normally.

## Update

Download the new DMG and replace the app in Applications. Your emulators, the patched ramdisk and settings live outside the app, so they survive an update.

| What | Where |
|---|---|
| App data, downloads, patched ramdisk, logs | `~/Library/Application Support/JanusEmulator/` |
| Android SDK | `~/Library/Android/sdk` (or `$ANDROID_HOME`) |
| Emulators (AVDs) | `~/.android/avd/Janus_Pixel8_API35*.avd` |

## Uninstall

1. In the app, press **Clear cache & files** (on the Emulator card). It stops the emulators and removes both Janus emulators and all of Janus's data.
2. Quit the app and delete `/Applications/Janus Emulator.app`.

The Android SDK stays installed, since other tools use it too.
