# Troubleshooting

## "Janus Emulator can't be opened" / "unidentified developer"

The build isn't notarized yet. Right-click the app and choose **Open**, or run:

```bash
xattr -dr com.apple.quarantine "/Applications/Janus Emulator.app"
```

## Java or SDK missing

Automatic installers for these are still in progress. Install them once:

```bash
brew install openjdk@17
```

Then install the Android SDK command-line tools (from Android Studio's SDK Manager, or the [command-line tools download](https://developer.android.com/studio#command-line-tools-only) unzipped to `~/Library/Android/sdk/cmdline-tools/latest`) and run:

```bash
~/Library/Android/sdk/cmdline-tools/latest/bin/sdkmanager --licenses
```

```bash
~/Library/Android/sdk/cmdline-tools/latest/bin/sdkmanager "platform-tools" "emulator" "platforms;android-35" "system-images;android-35;google_apis_playstore;arm64-v8a"
```

Press **Set Up** again. Janus picks up where it stopped.

## Magisk download fails or "doesn't match the official release"

Janus checks Magisk against the SHA-256 published on its GitHub release. A mismatch means the file was corrupted or tampered with. Delete `~/Library/Application Support/JanusEmulator/downloads/Magisk-v31.1.apk` and press **Set Up** again. Make sure `github.com` is reachable.

## "Every ramdisk in the system image is already patched"

The shared system image was rooted by hand at some point, and no stock backup (`ramdisk.img.orig`) is left. Reinstall the system image:

```bash
~/Library/Android/sdk/cmdline-tools/latest/bin/sdkmanager --uninstall "system-images;android-35;google_apis_playstore;arm64-v8a"
```

```bash
~/Library/Android/sdk/cmdline-tools/latest/bin/sdkmanager "system-images;android-35;google_apis_playstore;arm64-v8a"
```

## Root isn't granted

Janus 1.0.1+ grants root to adb shell at every boot, so a reboot fixes a stored *deny*. If you rooted with an older version, delete the patched ramdisk (see below) and press **Set Up** to re-patch, or open the **Magisk** app in the emulator, go to **Superuser**, and allow **Shell**.

## Re-root from scratch

Delete `~/Library/Application Support/JanusEmulator/avd/Janus_Pixel8_API35/ramdisk-magisk.img` and press **Set Up**. The next run boots stock and patches a fresh ramdisk. Apps and data inside the emulator are kept.

## Start completely fresh

Press **Clear cache & files** on the Emulator card, confirm, then press **Set Up**. This removes both Janus emulators with all their data, the patched ramdisk, downloads, logs and proxy settings, and rebuilds them. Use it when an emulator is badly broken or after updating the system image.

## Emulator stuck "offline" or won't boot

Stop it and start again. Janus always cold-boots and never saves snapshots. If it still fails, check `~/Library/Application Support/JanusEmulator/logs/emulator.log`.

## Proxy sees only some traffic / HTTPS fails

See [Traffic Interception](Traffic-Interception.md): restart the emulator after changing the proxy, and install the proxy's CA (use the rooted emulator for apps that don't trust user CAs).

## MCP problems

See [Connect AI Agents → Troubleshooting](Connect-AI-Agents.md#troubleshooting).
