# Apps and Magisk Modules

Janus installs every APK and Magisk module bundled in the app, on every Set Up, and verifies each one.

| Folder (in the repo) | Inside the app | Installed on |
|---|---|---|
| `Payload/APK/*.apk` | `Contents/Resources/Payload/APK` | Rooted and Stock |
| `Payload/Modules/*.zip` | `Contents/Resources/Payload/Modules` | Rooted only |

## What happens

- **APKs:** `adb install -r -g` (replace, and grant all runtime permissions). Janus reads each package name straight from the APK's binary manifest and checks it with `pm list packages`.
- **Modules:** each zip is pushed to the device and installed with `magisk --install-module`. If any module ships Zygisk libraries, Zygisk is turned on first. One reboot activates them, then Janus checks each module is under `/data/adb/modules/<id>` and not disabled.

## Use your own

The release DMG comes with a sample payload. To ship your own:

1. Clone the repo (see [Building from Source](Building-from-Source.md)).
2. Put your `.apk` files in `Payload/APK/` and Magisk module `.zip` files in `Payload/Modules/`.
3. Build (`⌘R` in Xcode, or `./scripts/make-dmg.sh` for an installer).

The payload binaries are **not committed to git**: third-party apps and modules come under their own licenses. An empty payload is fine, and Set Up skips those steps.
