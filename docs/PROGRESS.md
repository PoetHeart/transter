# Transter Implementation Progress

- [x] **Phase 1**: Project skeleton (`Package.swift`, `TransterCore`, `Transter`, `TransterTests`), menu bar app, `build_app.sh` & `run.sh`
- [x] **Phase 2**: Screen Recording permission detection & guided prompt (`PermissionManager`)
- [x] **Phase 3**: Multi-display region selection (`RegionSelector`) & coordinate conversion + unit tests
- [x] **Phase 4**: ScreenCaptureKit capture (`ScreenCapturer`), Vision OCR (`TextRecognizer`), paragraph merging (`LineMerger`) + unit tests
- [x] **Phase 5**: Language detection (`LanguageDetector`), Apple Translation (`AppleTranslator`), LRU cache (`TranslationCache`) + unit tests
- [x] **Phase 6**: Non-activating click-through overlay (`OverlayPanel`, `OverlayView` in overlay & panel modes)
- [x] **Phase 7**: `ChangeDetector`, `LiveRegionPipeline` actor, global hotkey (`⌘⇧T`) + pipeline & detector unit tests
- [ ] **Phase 8**: `SettingsView` + `AppSettings`, `README.md`, full release build & test verification

## Verification Log
*(Codex CLI: append phase completion notes, test outputs, and manual verification reminders below.)*

阶段 1 · Debug、测试、Release 打包通过。已核验 plist、可执行文件、Resources 目录与严格签名。

阶段 2 · swift build 和 swift test 通过（1 项）。授权与重启须在 GUI 验证。

阶段 3 · swift build、swift test（2 项）通过，覆盖四种屏幕布局、Retina 点/像素换算、边缘裁剪与 Vision 翻转。

阶段 4 · 使用完整 Xcode 工具链运行 SwiftPM，swift build 和 swift test 通过（4 项），含真实 Vision 双行识别和坐标断言。CLT 增量测试构建出现 TestingMacros 缺失。

阶段 5 · swift build、swift test（6 项）通过，覆盖中英日识别、简繁区分和 500 条 LRU 淘汰。

阶段 6 · swift build、swift test（6 项）通过，覆盖和卡片视图编译通过。穿透、焦点、Space 与自捕获待 GUI 验收。

阶段 7 · swift build、swift test（8 项）通过。模拟管线验证三帧相同只 OCR/翻译一次、文字移动复用译文、跨选区缓存和停止后不再截图。
