# AGENTS.md — Codex CLI Execution Guide for Transter

## Project Overview
Transter is a macOS menu-bar real-time screen translation app (similar to Translix).
Read `docs/PLAN.md` for the full architecture and phase specifications, and track progress in `docs/PROGRESS.md`.

## Verified Local Environment (Do Not Guess)
- **OS**: macOS 27.2.1 (Apple Silicon, `arm64`)
- **Toolchain**: Swift 6.4.2 (`swift build` / `swift test`), active `xcode-select` is `/Library/Developer/CommandLineTools` (Xcode 27.2 is also installed at `/Applications/Xcode.app`).
- **Build Choice**: Intentionally use **Swift Package Manager** (`Package.swift` + `scripts/build_app.sh`) — do NOT create `.xcodeproj` or rely on `xcodebuild`.
- **Available System Frameworks** (verified in `/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk`):
  - `ScreenCaptureKit` (`SCShareableContent`, `SCContentFilter`, `SCScreenshotManager`)
  - `Vision` (`VNRecognizeTextRequest`)
  - `Translation` + `_Translation_SwiftUI`:
    - `LanguageAvailability().status(from:to:)` checks `.installed`, `.supported`, `.unsupported`.
    - `@available(macOS 26.0, *)` provides `TranslationSession(installedSource:target:)` directly without SwiftUI!
    - For `.supported` (not yet downloaded) language pairs, trigger download via a SwiftUI helper view using `.translationTask(...)` + `session.prepareTranslation()`.
  - `NaturalLanguage` (`NLLanguageRecognizer`)
  - `Carbon` (`RegisterEventHotKey` for global shortcut without Accessibility permission)
  - `SwiftUI` & `AppKit` (`NSStatusItem`, `NSPanel`)

## Build, Test & Packaging Commands
- Build: `swift build` (release: `swift build -c release`)
- Test: `swift test`
- Package `.app`: `./scripts/build_app.sh`
- If running inside a write-restricted sandbox where `~/Library/Caches` is blocked, redirect caches into the workspace:
  ```bash
  export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache"
  export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/swiftpm-cache"
  ```
- Code signing: `./scripts/build_app.sh` should sign with local certificate `Transter Dev` if present in Keychain (`security find-identity -v -p codesigning`), and otherwise fall back to ad-hoc signing (`codesign --force --deep --sign -`) with a visible warning. Never fail the build solely because `Transter Dev` is absent.

## Architecture & Coding Rules
- **Swift 6 strict concurrency**: keep `swiftLanguageModes: [.v6]` in `Package.swift`.
  - UI & AppKit/SwiftUI types: `@MainActor`.
  - Capture / OCR / Cache / Translation / Pipeline logic: `actor` or `Sendable` value types.
  - Wrap `CGImage` cleanly (e.g. `@unchecked Sendable` box if needed) when crossing isolation boundaries.
- **No external third-party packages for MVP** unless strictly necessary — use Apple system frameworks only.
- **Testable by design**:
  - Put core pure/mockable logic in a library target `TransterCore` and keep the executable entry point thin in `Transter` (so `swift test` can directly `@testable import TransterCore` without launching `NSApplication`).
  - Always inject dependencies via protocols (`ScreenCapturing`, `TextRecognizing`, `Translator`, `LanguageDetecting`, `OverlayPresenting`).
- **Prevent OCR self-capture loops**:
  - `OverlayPanel` MUST set `sharingType = .none` AND `ScreenCapturer` MUST exclude the current process's overlay window(s) in `SCContentFilter`.
- **Coordinate system clarity**:
  - Document and unit-test every conversion between AppKit global screen coordinates (bottom-left origin, points), CG/ScreenCaptureKit display coordinates (top-left origin, points/pixels), and Vision normalized bounding boxes (bottom-left origin, `[0, 1]`).
- **UI Language**: Simplified Chinese (`zh-Hans`) for menus, settings, and permission prompts; default translation target language is Simplified Chinese (`zh-Hans`).

## Execution Workflow
1. Work strictly **one phase at a time** (Phases 1 → 8 in `docs/PLAN.md`). Do NOT start V2 unless explicitly asked.
2. After completing each phase:
   - Run `swift build` and `swift test` — both MUST pass with zero errors.
   - Where applicable (Phase 1 & Phase 8), run `./scripts/build_app.sh` and verify `build/Transter.app` structure (`Info.plist`, executable, `codesign --verify`).
   - Update `docs/PROGRESS.md` with status, verified checks, and any caveats.
   - Make a concise git commit per completed phase (e.g. `feat(phase-1): menu bar app skeleton and packaging script`).
3. Do NOT block waiting for interactive GUI clicks or macOS TCC permission dialogs (you cannot click them in CLI). Clearly record any manual GUI checks under "Manual Verification" in `docs/PROGRESS.md`.
