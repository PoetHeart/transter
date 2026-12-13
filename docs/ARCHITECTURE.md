# Transter Architecture

Transter is a native macOS menu-bar translation app built with Swift 6 and Swift Package Manager, structured into three cleanly isolated targets plus a library-only test target.

## Target Layering

```text
Transter (Executable — AppKit / SwiftUI UI Shell)
   ├── depends on TransterPlatform
   └── depends on TransterCore
          ▲
TransterPlatform (macOS Framework Adapters & View/Layout Helpers)
   └── depends on TransterCore
          ▲
TransterCore (Pure Logic, Protocols, Models, Pipelines — Zero System UI/IO Frameworks)

TransterTests ──► TransterCore, TransterPlatform (never imports executable Transter)
```

## Directory Layout

```text
Sources/
├── TransterCore/                 # Pure Swift + Foundation + CoreGraphics only
│   ├── Capture/                  # ScreenCapturing protocol, SendableCGImage
│   ├── Hover/                    # HoverWordEngine, EnglishWordExtractor, AXWordLocator,
│   │                             # IdentifierWordSplitter, WordContext, DictionaryEntry,
│   │                             # StudyLexicon, DictionaryEntryParser, ShiftTap
│   ├── Layout/                   # OverlayLayout (card & wrapped-block geometry)
│   ├── Models/                   # AppSettings, Defaults, ScreenRegion, OverlayPresenting,
│   │                             # PermissionSnapshot/Tracker, RecentTranslation, WordBookStore, StatusBarAppearance
│   ├── OCR/                      # RecognizedLine, TextRecognizing, LineMerger, HoverImagePrecheck
│   ├── Pipeline/                 # ChangeDetector, PowerPolicy, SleepSuspendState,
│   │                             # LiveRegionPipeline, LiveAudioSubtitlePipeline
│   └── Translation/              # Translator/LanguageDetecting/APIKeyStoring protocols,
│                                 # LanguageMatcher, FallbackTranslator, O(1) TranslationCache
├── TransterPlatform/             # macOS system framework adapters
│   ├── Accessibility/            # AccessibilityWordReader (AXUIElement on concurrent queue)
│   ├── Capture/                  # ScreenCapturer, RegionStreamCapture, SystemAudioCapture
│   ├── Dictionary/               # OfflineDictionary, DictionaryDatabase, SystemDictionaryLookup, WordSpeaker
│   ├── Layout/                   # WordCardLayout, TooltipLayout, TooltipTextFormatter, OverlayView
│   ├── OCR/                      # TextRecognizer (Vision bilingual accurate OCR + 2x upscaling)
│   ├── Pasteboard/               # RecentTranslation + NSPasteboard bridge
│   ├── Security/                 # KeychainStore (Security.framework)
│   ├── Speech/                   # AppleSpeechTranscriber (SpeechAnalyzer / SFSpeechRecognizer),
│   │                             # PermissionSnapshot + SFSpeechRecognizerAuthorizationStatus
│   └── Translation/              # AppleTranslator, LLMTranslator, LanguageDetector
└── Transter/                     # Thin menu-bar application shell
    ├── App/                      # TransterApp, AppCoordinator, StatusBarController,
    │                             # StatusBarIcon, GlobalHotkeyManager, LaunchAtLoginManager
    ├── Controllers/              # HoverController, RegionController, SubtitleController
    ├── Audio/                    # AudioSubtitleSession
    ├── Capture/                  # RegionSelector
    ├── Hover/                    # HoverMonitor, HoverTooltipPanel, WordCard
    ├── Overlay/                  # OverlayPanel, SubtitlePanel
    ├── Permissions/              # PermissionManager, PermissionCheckWindow
    ├── Settings/                 # SettingsView, WordBookView
    └── Translation/              # LanguagePackDownloadWindow
```

## Core Data Flows

1. **Global Hover Lookup (`HoverController` → `HoverWordEngine`)**
   - `HoverMonitor` listens to mouse/modifier/workspace events, debounces stationary pauses, and checks app exclusions.
   - Hybrid mode queries `AccessibilityWordReader` off the main thread first; on miss (images, videos, canvas, games) falls back to `ScreenCapturer` → `HoverImagePrecheck` → `TextRecognizer` (accurate bilingual Vision with 0.9s spatial word cache).
   - AX and OCR attach bounded neighbouring tokens to each hit. For Simplified Chinese word lookup, the `OfflineDictionary` actor combines the read-only ECDICT SQLite index, local terminology, NaturalLanguage tags and validated system dictionary entries. The actor caches up to 512 standalone entries and ranks each occurrence independently. Only the requested word or split identifier goes to the translation cache and engine on a miss.
   - Unpinned cards expand after 800 ms. A short, isolated Shift tap pins the nonactivating panel, enabling scrolling and explicit actions. Holding ⌘ still requests whole-line translation separately. `WordSpeaker` uses installed English voices. `WordBookStore` atomically saves selected words and their glosses in `Application Support/Transter/words.json`, separately from the translation cache.
   - `scripts/build_dictionary.py` verifies the pinned CSV hash and prepares indexed entries and reverse inflections. The app build bundles the database and notices before code signing. See [ECDICT attribution](../Resources/ECDICT-NOTICE.txt).
2. **Live Region Translation (`RegionController` → `LiveRegionPipeline`)**
   - `RegionSelector` captures a multi-display `ScreenRegion`.
   - `RegionStreamCapture` streams frames via `SCStream` (`queueDepth = 1`), tagging each frame with a monotonic `frameSequence` so static frames skip even dHash comparison.
   - `LiveRegionPipeline` runs `ChangeDetector` → `TextRecognizer` → `LineMerger` → `TranslationCache` / `Translator` → `OverlayPanel` (`.overlay` or `.panel` mode).
3. **Live System Audio Subtitles (`SubtitleController` → `AudioSubtitleSession`)**
   - `SystemAudioCapture` captures 48 kHz system audio via `SCStream` (excluding current process audio, throttling dummy video to 0.1 fps).
   - `AppleSpeechTranscriber` streams interim & final `TranscriptSegment`s via `SpeechAnalyzer` (macOS 26+) or on-device `SFSpeechRecognizer` (macOS 15).
   - `LiveAudioSubtitlePipeline` keeps a rolling 3-entry bilingual window rendered in `SubtitlePanel`.
4. **Power & Lifecycle (`AppCoordinator`)**
   - `SleepSuspendState` suspends active region, hover, and subtitle tasks across display sleep, system sleep, screen lock, and session switches, restoring prior activity once all reasons clear.
   - `PowerPolicy` adapts region capture interval when Low Power Mode is active.

## Historical Planning Docs
- Phases 1–18 execution plan archive: [docs/history/PLAN_PHASES_1_18.md](history/PLAN_PHASES_1_18.md)
- Phase verification log & manual desktop checklist: [docs/PROGRESS.md](PROGRESS.md)
