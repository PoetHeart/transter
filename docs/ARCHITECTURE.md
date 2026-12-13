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
├── TransterCore/                 # Pure Swift + Foundation + CoreGraphics + CryptoKit
│   ├── Capture/                  # ScreenCapturing protocol, SendableCGImage
│   ├── Hover/                    # HoverWordEngine, EnglishWordExtractor, AXWordLocator,
│   │                             # IdentifierWordSplitter, WordContext, DictionaryEntry,
│   │                             # StudyLexicon, DictionaryEntryParser, ShiftTap, HoverDwell
│   ├── Layout/                   # OverlayLayout (card & wrapped-block geometry)
│   ├── Models/                   # AppSettings, Defaults, ScreenRegion, OverlayPresenting,
│   │                             # PermissionSnapshot/Tracker, RecentTranslation, WordBookStore, StatusBarAppearance
│   ├── OCR/                      # RecognizedLine, TextRecognizing, LineMerger, HoverImagePrecheck
│   ├── Pipeline/                 # ChangeDetector, PowerPolicy, SleepSuspendState,
│   │                             # LiveRegionPipeline, LiveAudioSubtitlePipeline
│   └── Translation/              # Translator/LanguageDetecting/APIKeyStoring protocols,
│                                 # LanguageMatcher, FallbackTranslator, LRUCache, TranslationCache
├── TransterPlatform/             # macOS system framework adapters
│   ├── Accessibility/            # AccessibilityWordReader (AXUIElement on concurrent queue)
│   ├── Capture/                  # ScreenCapturer, RegionStreamCapture, SystemAudioCapture
│   ├── Dictionary/               # OfflineDictionary, DictionaryDatabase, SystemDictionaryLookup, WordSpeaker
│   ├── Layout/                   # WordCardLayout, WordCardHost, TooltipLayout, TooltipTextFormatter, OverlayView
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
   - `HoverMonitor` uses one waiting task per pointer burst. `HoverDwell` moves the deadline on meaningful movement or modifier changes. Moving away cancels active work, including Vision and subsequent AX calls. AX word lookup requests up to 512 UTF-16 units around the cursor when supported. Long words or missing context fall back to a wider search.
   - Hybrid mode queries `AccessibilityWordReader` off the main thread first; on miss (images, videos, canvas, games) falls back to `ScreenCapturer` → `HoverImagePrecheck` → `TextRecognizer` (accurate bilingual Vision with 0.9s spatial word cache).
   - After a spatial miss or expiry, the engine recaptures the region. A matching region, exclusions, granularity, bitmap format and full SHA-256 digest let it reuse the previous recognition, including an empty result. It keeps only one recognition and no image. Scroll, clicks and workspace changes invalidate it.
   - AX and OCR attach bounded neighbouring tokens to each hit. For Simplified Chinese word lookup, the `OfflineDictionary` actor combines the read-only ECDICT SQLite index, local terminology, NaturalLanguage tags and validated system dictionary entries. The actor caches up to 512 standalone entries in LRU order and ranks each occurrence independently. Only the requested word or split identifier goes to the translation cache and engine on a miss.
   - `WordCardHost` reuses one SwiftUI host and a single unpinned measurement, applying the available screen height separately. Hiding a card detaches its SwiftUI content.
   - Unpinned cards expand after 800 ms. A short, isolated Shift tap pins the nonactivating panel, enabling scrolling and explicit actions. Holding ⌘ still requests whole-line translation separately. `WordSpeaker` uses installed English voices. `WordBookStore` atomically saves selected words and their glosses in `Application Support/Transter/words.json`, separately from the translation cache.
   - `scripts/build_dictionary.py` verifies the pinned CSV hash and prepares indexed entries and reverse inflections. The app build bundles the database and notices before code signing. See [ECDICT attribution](../Resources/ECDICT-NOTICE.txt).
2. **Live Region Translation (`RegionController` → `LiveRegionPipeline`)**
   - `RegionSelector` captures a multi-display `ScreenRegion`.
   - `RegionStreamCapture` streams frames via `SCStream` (`queueDepth = 1`), tagging each frame with a monotonic `frameSequence` so static frames skip even dHash comparison.
   - Once a stream frame is available, `LiveRegionPipeline` waits for a new frame sequence through a single-slot signal stream. ScreenCaptureKit limits frame cadence. A stopped stream closes the signal stream. Startup, screenshot fallback and failed frames keep the retry timer.
   - `LiveRegionPipeline` runs `ChangeDetector` → `TextRecognizer` → `LineMerger` → `TranslationCache` / `Translator` → `OverlayPanel` (`.overlay` or `.panel` mode).
3. **Live System Audio Subtitles (`SubtitleController` → `AudioSubtitleSession`)**
   - `SystemAudioCapture` captures 48 kHz system audio via `SCStream` (excluding current process audio, throttling dummy video to 0.1 fps).
   - `AppleSpeechTranscriber` streams interim & final `TranscriptSegment`s via `SpeechAnalyzer` (macOS 26+) or on-device `SFSpeechRecognizer` (macOS 15).
   - `LiveAudioSubtitlePipeline` keeps a rolling 3-entry bilingual window rendered in `SubtitlePanel`. It suppresses identical partials before layout. Final results require matching text and the same audio time range to be treated as duplicates.
4. **Power & Lifecycle (`AppCoordinator`)**
   - `SleepSuspendState` suspends active region, hover, and subtitle tasks across display sleep, system sleep, screen lock, and session switches, restoring prior activity once all reasons clear.
   - System memory warnings trim the dictionary to 128 entries, return unused SQLite pages and drop cached OCR, filters and hidden word card views. Critical pressure also clears the remaining dictionary cache, closes the database, releases the tagger and drops idle Apple translation sessions. Active translations, saved words and persistent history are preserved.
   - `TranslationCache` shares the actor-owned LRU implementation with the dictionary. It batches atomic writes after two quiet seconds, with a 15-second scheduling limit during continuous updates and an explicit flush at quit.
   - `PowerPolicy` adapts region capture interval when Low Power Mode is active.

## Historical Planning Docs
- Phases 1–18 execution plan archive: [docs/history/PLAN_PHASES_1_18.md](history/PLAN_PHASES_1_18.md)
- Phase verification log & manual desktop checklist: [docs/PROGRESS.md](PROGRESS.md)
