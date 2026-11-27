# Building from Source

## Needs

- Apple silicon Mac, macOS 14+
- **Xcode 16 or newer** (Swift 6)
- Optional: [XcodeGen](https://github.com/yonaskolb/XcodeGen), only if you add or remove source files (`project.yml` is the source of truth)

## Build and run

```bash
git clone https://github.com/RNT-Infosec-LLP/JanusEmulator.git
cd JanusEmulator
open JanusEmulator.xcodeproj
```

Press **⌘R**. From the command line:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project JanusEmulator.xcodeproj -scheme JanusEmulator -configuration Release build
```

`DEVELOPER_DIR` is only needed when `xcode-select` points at the Command Line Tools.

## Make the installer

```bash
./scripts/make-dmg.sh
```

This builds the Release app, checks its signature, and writes `dist/JanusEmulator-<version>-arm64.dmg` plus a `.sha256` file.

## Tests

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project JanusEmulator.xcodeproj -scheme JanusEmulator test
```

The payload tests skip themselves when `Payload/` is empty. The end-to-end root test boots a real emulator and waits for you to tap **Grant**, so it only runs when you ask for it:

```bash
TEST_RUNNER_JANUS_LIVE=1 xcodebuild -project JanusEmulator.xcodeproj -scheme JanusEmulator \
  test -only-testing:JanusEmulatorTests/LiveRootTests
```

## Layout

```
JanusEmulator/        SwiftUI app: UI, setup engine, steps, services
JanusMCP/             janus-mcp server (stdio + HTTP)
JanusEmulatorTests/   Unit tests and the live root test
Payload/              Your APKs and Magisk modules (empty in git)
scripts/              make-dmg.sh, render-icons.sh
docs/                 SDD, design system, wiki sources
project.yml           XcodeGen spec
```

After adding a Swift file, run `xcodegen generate` to update the Xcode project.
