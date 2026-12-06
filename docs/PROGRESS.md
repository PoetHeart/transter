# Transter Implementation Progress

- [x] **Phase 1**: Project skeleton (`Package.swift`, `TransterCore`, `Transter`, `TransterTests`), menu bar app, `build_app.sh` & `run.sh`
- [x] **Phase 2**: Screen Recording permission detection & guided prompt (`PermissionManager`)
- [x] **Phase 3**: Multi-display region selection (`RegionSelector`) & coordinate conversion + unit tests
- [ ] **Phase 4**: ScreenCaptureKit capture (`ScreenCapturer`), Vision OCR (`TextRecognizer`), paragraph merging (`LineMerger`) + unit tests
- [ ] **Phase 5**: Language detection (`LanguageDetector`), Apple Translation (`AppleTranslator`), LRU cache (`TranslationCache`) + unit tests
- [ ] **Phase 6**: Non-activating click-through overlay (`OverlayPanel`, `OverlayView` in overlay & panel modes)
- [ ] **Phase 7**: `ChangeDetector`, `LiveRegionPipeline` actor, global hotkey (`⌘⇧T`) + pipeline & detector unit tests
- [ ] **Phase 8**: `SettingsView` + `AppSettings`, `README.md`, full release build & test verification

## Verification Log
*(Codex CLI: append phase completion notes, test outputs, and manual verification reminders below.)*

阶段 1 · Debug、测试、Release 打包通过。已核验 plist、可执行文件、Resources 目录与严格签名。

阶段 2 · swift build 和 swift test 通过（1 项）。授权与重启须在 GUI 验证。

阶段 3 · swift build、swift test（2 项）通过，覆盖四种屏幕布局、Retina 点/像素换算、边缘裁剪与 Vision 翻转。
