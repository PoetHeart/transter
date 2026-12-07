# AGENTS.md — Engineering Guide for Transter

## Project Overview
Transter is a macOS menu-bar real-time screen and audio translation app (hover English word/line lookup, live screen-region translation, and live system-audio bilingual subtitles).
Read `docs/ARCHITECTURE.md` for the current 3-layer architecture and module boundaries, and `docs/PROGRESS.md` for phase history and manual verification checklists.

## Verified Local Environment (Do Not Guess)
- **OS**: macOS 27.2.1 (Apple Silicon, `arm64`)
- **Toolchain**: Swift 6.4.2 (`swift build` / `swift test`). Active `xcode-select` may point to `/Library/Developer/CommandLineTools`, while Xcode 27.2 is installed at `/Applications/Xcode.app`.
  - **Important**: Swift Testing (`TestingMacros`) and SwiftUI `@State` (`SwiftUIMacros`) require the full Xcode toolchain plugins. Run SwiftPM build/test with:
    ```bash
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
    swift build
    swift test
    ```
- **Build Choice**: Intentionally use **Swift Package Manager** (`Package.swift` + `scripts/build_app.sh`) — do NOT create `.xcodeproj` or rely on `xcodebuild`.

## Build, Test & Packaging Commands
- Build: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift build`
- Test: `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`
- Package `.app`: `./scripts/build_app.sh` (automatically sets `DEVELOPER_DIR` if Xcode is installed, generates `AppIcon.icns` if missing, stamps `CFBundleVersion` from `git rev-list --count HEAD`, signs with `Transter Dev` if present or falls back to ad-hoc `-` with warning, and touches the bundle to refresh Finder icon cache).
- Launch locally: `./"启动 Transter.command"` (builds if stale, restarts an older running process if rebuilt, and opens `build/Transter.app`).
- Install to `/Applications`: `./scripts/install_app.sh` (never run automatically during unattended agent tasks unless explicitly requested).
- If running inside a write-restricted sandbox where `~/Library/Caches` is blocked, redirect caches into the workspace:
  ```bash
  export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache"
  export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/swiftpm-cache"
  ```

## Architecture & Coding Rules
- **3-Layer Target Separation (`Package.swift`)**:
  1. `TransterCore`: Pure domain logic, models, coordinate math, geometry layout, caches, pipelines, and protocols. **MUST NOT import** `AppKit`, `SwiftUI`, `ScreenCaptureKit`, `Vision`, `Translation`, `ApplicationServices`, `CoreServices`, `Security`, `Speech`, or `NaturalLanguage`.
  2. `TransterPlatform` (depends on `TransterCore`): macOS system-framework adapters (`ScreenCaptureKit`, `Vision`, `Translation`, `ApplicationServices` AX, `CoreServices` Dictionary, `Security` Keychain, `NaturalLanguage`, `Speech`) and testable AppKit/SwiftUI view/layout helpers.
  3. `Transter` (executable, depends on `TransterCore`, `TransterPlatform`): Thin AppKit/SwiftUI UI shell — `AppCoordinator` delegates feature lifecycles to `HoverController`, `RegionController`, and `SubtitleController`.
  4. `TransterTests` (depends ONLY on `TransterCore` and `TransterPlatform`): **MUST NOT depend on the executable target `Transter`**.
- **Swift 6 strict concurrency**: keep `swiftLanguageModes: [.v6]` in `Package.swift`.
  - UI & AppKit/SwiftUI types: `@MainActor`.
  - Capture / OCR / Cache / Translation / Pipeline logic: `actor` or `Sendable` value types.
  - Offload blocking cross-process AX IPC off `@MainActor`.
- **No external third-party packages** unless strictly necessary — use Apple system frameworks only.
- **Prevent OCR self-capture loops**:
  - Floating panels (`OverlayPanel`, `HoverTooltipPanel`, `SubtitlePanel`) MUST set `sharingType = .none` AND `ScreenCapturer` MUST exclude the current process's windows in `SCContentFilter`.
- **Coordinate system clarity**:
  - Keep conversions documented and unit-tested between AppKit global coordinates (bottom-left origin, points), CG/ScreenCaptureKit/AX coordinates (top-left origin), and Vision normalized bounding boxes (bottom-left `[0, 1]`).
- **UI Language**: Simplified Chinese (`zh-Hans`) for menus, settings, and prompts; default translation target is `zh-Hans`.

## Verification Workflow
1. After any code change:
   - Run `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test` — all tests MUST pass with zero warnings and zero errors.
   - When packaging or touching UI/Info.plist/scripts, run `./scripts/build_app.sh` and verify `plutil -lint build/Transter.app/Contents/Info.plist` and `codesign --verify --deep --strict build/Transter.app`.
   - Record significant changes and manual GUI verification steps in `docs/PROGRESS.md`.
2. Do NOT block waiting for interactive GUI clicks or macOS TCC permission dialogs in CLI; list desktop checks under Manual Verification in `docs/PROGRESS.md`.
