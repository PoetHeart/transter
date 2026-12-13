<p align="center"><a href="README.md">简体中文</a> · <strong>English</strong></p>

<h1 align="center">
  <img src="docs/assets/transter-header.svg" width="100%" alt="Transter — Real-Time Screen, Hover Word & System-Audio Translator for macOS" />
</h1>

<div align="center">

[![CI](https://github.com/PoetHeart/transter/actions/workflows/ci.yml/badge.svg)](https://github.com/PoetHeart/transter/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/PoetHeart/transter?color=0EA5E9&label=Release)](https://github.com/PoetHeart/transter/releases/latest)
![Platform](https://img.shields.io/badge/macOS-15.0%2B-0A7EA4?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white)
![Arch](https://img.shields.io/badge/Apple_Silicon-arm64-4F46E5)
![Deps](https://img.shields.io/badge/Dependencies-Zero_3rd--Party-10B981)
[![License: MIT](https://img.shields.io/badge/License-MIT-F59E0B.svg)](LICENSE)

<p>
  <strong><a href="https://github.com/PoetHeart/transter/releases/latest">⬇️ Download for Mac (.dmg)</a></strong>
  &nbsp;·&nbsp; <a href="https://github.com/PoetHeart/transter/releases">Releases</a>
  &nbsp;·&nbsp; <a href="#-key-features">Features</a>
  &nbsp;·&nbsp; <a href="#️-keyboard-shortcuts">Shortcuts</a>
  &nbsp;·&nbsp; <a href="#️-permissions--translation-engines">Engines &amp; Permissions</a>
  &nbsp;·&nbsp; <a href="#️-architecture">Architecture</a>
  &nbsp;·&nbsp; <a href="https://github.com/PoetHeart/transter/issues">Feedback</a>
  &nbsp;·&nbsp; <a href="https://poetheart.github.io/#transter">Author Site</a>
</p>

</div>

---

## ✨ Key Features

| Module | Highlights |
| :--- | :--- |
| **🖱️ Global hover lookup** | Hover for **0.22 s** to see pronunciation and meanings grouped by part of speech. Keep hovering for **0.8 s** to see word forms, collocations and available examples. Tap **⇧** to pin, scroll, listen, copy or save. Accessibility text is preferred, with Vision OCR as a fallback. Code identifiers and **⌘** whole-line translation remain available. |
| **📚 Offline English–Chinese dictionary** | With Simplified Chinese selected, Transter combines bundled entries, technical terminology and macOS dictionary results. It recognises inflections and phrases, ranks meanings locally and lets you search saved words in English or Chinese. |
| **📐 Live Screen-Region Translation** | Press **`⌘⇧T`** to select any region across displays, choosing between **in-place overlay** or an **adaptive side card** that automatically docks to the side with the most available space.<br>• Persistent `SCStream` frame deduplication + `9×8` perceptual dHash + smart paragraph line merging keep static screens near **0% CPU usage**. |
| **🎧 System-Audio Bilingual Subtitles** | Captures Mac speaker/headphone output directly via `ScreenCaptureKit` (excluding Transter's own process), streams live transcription via on-device `SpeechAnalyzer` (macOS 26+) or `SFSpeechRecognizer`, and renders the latest **3 bilingual subtitle lines** in a click-through floating bar. |
| **🤖 Dual On-Device & LLM Engines** | • **Apple On-Device Translation**: Works offline out of the box and reuses warm `TranslationSession` instances on macOS 26+.<br>• **OpenAI-Compatible & Local Ollama**: Built-in one-click presets and latency testing for **Ollama**, **OpenAI**, and **DeepSeek**; API keys are stored securely in macOS **Keychain**, with automatic seamless fallback to Apple on-device translation on timeout (12s) or network errors. |
| **⚡ Power Efficiency & Anti-Loop Safety** | • **O(1) Doubly-Linked LRU Cache**: Persists up to **5,000 recent translations** locally (case-insensitive sharing for normal words while preserving all-caps acronyms like `API`).<br>• **Smart Power Policy**: Automatically suspends capture pipelines on display sleep, lock screen, or session switch, and relaxes sampling intervals under macOS Low Power Mode.<br>• **Zero Self-Capture Loops**: Floating panels are click-through until pinned. Each sets `sharingType = .none`, and explicitly excludes Transter's windows in `SCContentFilter`. |

---

## ⌨️ Keyboard Shortcuts

| Shortcut | Action |
| :---: | :--- |
| **`⌘ ⇧ T`** | Select a screen region for live translation / stop active region translation |
| **`⌘ ⇧ H`** | Toggle global mouse hover word lookup on / off |
| **`⌘ ⇧ C`** | Copy the most recent translation (works across hover, region, and finalized subtitles) |
| **Tap `⇧`** | Pin or dismiss the current word card. Keep ⌥ held if required by your hover settings. |
| **Hold `⌘` while hovering** | Switch hover lookup temporarily to translate the **entire English line** under the pointer |
| **Hold `⌥` while hovering** | Trigger modifier when *"Translate only while holding ⌥"* is enabled in Settings (`⌥⌘` for full line) |
| **`Esc`** | Cancel an in-progress screen region selection |

---

## 🚀 Installation & Quick Start

### Requirements
- **OS**: macOS 15.0 or later (macOS 26+ recommended for direct `TranslationSession` and `SpeechAnalyzer` pipelines)
- **Hardware**: Apple Silicon (`arm64`)

### Option 1: Download Prebuilt DMG (Recommended)
1. Download `Transter-v*-macos-arm64.dmg` (or `.zip`) from the [Latest Release](https://github.com/PoetHeart/transter/releases/latest).
2. Open the DMG, drag **Transter.app** into **Applications**, and launch it. The stacked **"A / 文"** icon will appear in your menu bar.
3. Click the menu bar icon → **"权限检测…" (Permission Check)** → **"一键申请权限" (Grant Missing Permissions)** and follow the macOS prompts.

> [!NOTE]
> Release binaries are signed with a fixed self-signed certificate without Apple Developer ID notarization. If macOS Gatekeeper blocks the first launch, click **"Open Anyway"** under *System Settings → Privacy & Security*, or run `xattr -cr /Applications/Transter.app` once in Terminal. Every release includes `SHA256SUMS.txt` for checksum verification.

### Option 2: Build & Run from Source (Developers)
Requires Xcode with the Swift 6 toolchain (built purely with **Swift Package Manager**, no third-party runtime packages). Double-click **`启动 Transter.command`** in Finder, or run:

```bash
git clone https://github.com/PoetHeart/transter.git
cd transter
./"启动 Transter.command"
```
> Automatically compiles a Release `.app` bundle on first run or when source files change, and smoothly restarts any older running instance.

<details>
<summary><b>🛠️ Common Development, Testing &amp; Packaging Commands</b></summary>

```bash
# Build and run the full unit test suite using the Xcode toolchain
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift build
/usr/bin/python3 scripts/build_dictionary.py
swift test

# Package build/Transter.app (generates AppIcon.icns and stamps CFBundleVersion from git commit count)
./scripts/build_app.sh

# Create distributable release artifacts (.dmg, .zip, SHA256SUMS.txt in build/release/)
./scripts/package_release.sh

# Build and install directly to /Applications/Transter.app
./scripts/install_app.sh
```

</details>

---

## 📖 Offline lookup and saved words

Enable offline dictionary lookup with Simplified Chinese as the target. For example, `train a model` prioritises the verb and `take the train` the noun. Local rules and phrase matches use contiguous text near the pointer. Phrases span two to five tokens, and results depend on text recognition and available entries.

- Surrounding words stay in memory on the Mac. With the dictionary disabled or no entry found, the configured engine receives the word or split identifier. Holding ⌘ explicitly requests whole-line translation.
- Pin the card for British or American speech. The menu item **我的单词本…** opens saved words. Clearing the translation cache leaves `~/Library/Application Support/Transter/words.json` intact.
- Installers include the database. The first source build of the app bundle retrieves a [pinned ECDICT revision](https://github.com/skywind3000/ECDICT/tree/82c9872576b23118d7c42e920c11beb77f510ae2), verifies SHA-256 and indexes 770,611 source records including phrases and inflections. To build offline, put the verified CSV in `.build/Dictionary/ecdict.csv`. See the [notice](Resources/ECDICT-NOTICE.txt) and [licence](Resources/ECDICT-LICENSE.txt).

## ⚙️ Permissions & Translation Engines

### 1. Guided Permission Check
Open the **"A / 文"** menu bar icon → **"权限检测…"** and click **"一键申请权限"** to request only missing permissions in order:

| Permission | Used For | Notes |
| :--- | :--- | :--- |
| **Accessibility** | Instant zero-recording hover word lookup | Sufficient on its own for native apps, browsers, and code editors without lighting up the macOS screen-recording indicator. |
| **Screen Recording** | Live region translation / image OCR fallback / system audio | Requires restarting the app once after granting for the first time. |
| **Speech Recognition** | Live system-audio bilingual subtitles | Powers on-device streaming speech-to-text transcription. |

> **Apple Offline Language Packs**: On first use of a language pair, macOS will prompt to download the offline translation model; afterwards everything runs locally on device.

### 2. Local Ollama or Cloud LLM Setup
Open **Settings… → Engine & Subtitles**:
1. Pick a service preset for **Local Ollama** (defaults to `http://localhost:11434/v1` · `qwen2.5:7b`), **OpenAI**, or **DeepSeek**.
2. Enter an optional API key (encrypted per endpoint in macOS **Keychain**, never written to plist/disk files).
3. Click **Test Connection** to verify sample output and round-trip latency in milliseconds, then switch the active engine to **OpenAI-Compatible / Ollama**.

<details>
<summary><b>🔐 Optional: Local Fixed Code-Signing Identity (Preserve TCC Permissions Across Rebuilds)</b></summary>

macOS ties Screen Recording and Accessibility grants to code-signing identity. Ad-hoc signatures change hashes on every rebuild; for frequent local development, create a persistent local certificate once:

1. Open **Keychain Access** → select the **login** keychain → **Certificate Assistant → Create a Certificate…**
2. Name it **`Transter Dev`**, choose **Self-Signed Root**, set Certificate Type to **Code Signing**, and trust it for code signing.
3. Find its 40-character SHA-1 fingerprint via `security find-identity -v -p codesigning` and configure it locally:
   ```bash
   git config --local transter.signingIdentity "YOUR_40_CHAR_FINGERPRINT"
   ./scripts/build_app.sh
   codesign --verify --deep --strict build/Transter.app
   ```

</details>

---

## 🏗️ Architecture

Transter enforces strict Swift 6 concurrency (`swiftLanguageModes: [.v6]`) across a 3-layer target boundary so domain pipelines, layout math, and caches remain 100% framework-free and unit-testable without a GUI session:

```mermaid
flowchart TB
    subgraph App["Transter (Executable · Menu Bar & Floating Panels)"]
        Coordinator["AppCoordinator"] --> HC["HoverController"]
        Coordinator --> RC["RegionController"]
        Coordinator --> SC["SubtitleController"]
    end

    subgraph Platform["TransterPlatform (macOS Framework Adapters)"]
        AX["AccessibilityWordReader<br/>(AXUIElement)"]
        SCK["ScreenCapturer / RegionStreamCapture<br/>SystemAudioCapture (ScreenCaptureKit)"]
        OCR["TextRecognizer<br/>(Vision Bilingual OCR)"]
        Trans["AppleTranslator / LLMTranslator<br/>OfflineDictionary / SQLite / KeychainStore"]
        Speech["AppleSpeechTranscriber<br/>(SpeechAnalyzer / SFSpeechRecognizer)"]
    end

    subgraph Core["TransterCore (Pure Domain · Geometry · O(1) LRU Cache · Pipelines)"]
        HE["HoverWordEngine"]
        RP["LiveRegionPipeline"]
        AP["LiveAudioSubtitlePipeline"]
        Cache["TranslationCache (5000 LRU)"]
    end

    HC & RC & SC --> Platform
    HC --> HE
    RC --> RP
    SC --> AP
    Platform --> Core
    HE & RP & AP --> Cache
```

- Detailed architecture & module boundaries: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- Phase verification & manual QA checklist: [docs/PROGRESS.md](docs/PROGRESS.md)
- Historical phase roadmap archive: [docs/history/PLAN_PHASES_1_18.md](docs/history/PLAN_PHASES_1_18.md)

---

<div align="center">

Crafted by **[Evan Wei](https://poetheart.github.io)** ([GitHub @PoetHeart](https://github.com/PoetHeart)) · Released under the [MIT License](LICENSE)

</div>
