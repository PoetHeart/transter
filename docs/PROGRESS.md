# Transter Implementation Progress

- [x] **Phase 1**: Project skeleton (`Package.swift`, `TransterCore`, `Transter`, `TransterTests`), menu bar app, `build_app.sh` & `run.sh`
- [x] **Phase 2**: Screen Recording permission detection & guided prompt (`PermissionManager`)
- [x] **Phase 3**: Multi-display region selection (`RegionSelector`) & coordinate conversion + unit tests
- [x] **Phase 4**: ScreenCaptureKit capture (`ScreenCapturer`), Vision OCR (`TextRecognizer`), paragraph merging (`LineMerger`) + unit tests
- [x] **Phase 5**: Language detection (`LanguageDetector`), Apple Translation (`AppleTranslator`), LRU cache (`TranslationCache`) + unit tests
- [x] **Phase 6**: Non-activating click-through overlay (`OverlayPanel`, `OverlayView` in overlay & panel modes)
- [x] **Phase 7**: `ChangeDetector`, `LiveRegionPipeline` actor, global hotkey (`⌘⇧T`) + pipeline & detector unit tests
- [x] **Phase 8**: `SettingsView` + `AppSettings`, `README.md`, full release build & test verification
- [ ] **Phase 9**: Global hover English word single-line translation (`HoverWordLookup`, `HoverTooltipPanel`, `HoverMonitor`, settings & unit tests)

## Verification Log
*(Codex CLI: append phase completion notes, test outputs, and manual verification reminders below.)*

阶段 1 · Debug、测试、Release 打包通过。已核验 plist、可执行文件、Resources 目录与严格签名。

阶段 2 · swift build 和 swift test 通过（1 项）。授权与重启须在 GUI 验证。

阶段 3 · swift build、swift test（2 项）通过，覆盖四种屏幕布局、Retina 点/像素换算、边缘裁剪与 Vision 翻转。

阶段 4 · 使用完整 Xcode 工具链运行 SwiftPM，swift build 和 swift test 通过（4 项），含真实 Vision 双行识别和坐标断言。CLT 增量测试构建出现 TestingMacros 缺失。

阶段 5 · swift build、swift test（6 项）通过，覆盖中英日识别、简繁区分和 500 条 LRU 淘汰。

阶段 6 · swift build、swift test（6 项）通过，覆盖和卡片视图编译通过。穿透、焦点、Space 与自捕获待 GUI 验收。

阶段 7 · swift build、swift test（8 项）通过。模拟管线验证三帧相同只 OCR/翻译一次、文字移动复用译文、跨选区缓存和停止后不再截图。

阶段 8 · 完整 Xcode 工具链下 SwiftPM Debug 与 Release 构建零编译警告、零错误。10 项测试全部通过，含设置持久化及阻塞截图期间的重入与停止。再次执行打包脚本并验证 Info.plist、Resources、可执行文件和 codesign --verify --deep --strict。两次打包均使用 ad-hoc 签名。本机产物为 arm64，Bundle ID 为 com.alec.transter。

阶段 1–3 使用当前 CLT，链接器提示 CLT 中的两个搜索目录缺失。阶段 4 起通过 DEVELOPER_DIR 选用完整 Xcode，继续使用 SwiftPM，无须修改系统 xcode-select。

## Manual Verification

以下项目待在图形桌面执行。

- [ ] 启动打包应用，查看菜单栏图标、中文菜单及 Dock 隐藏行为，验证正常退出。
- [ ] 首次选区时拒绝授权，确认出现设置入口。在系统设置允许屏幕录制后重启，确认可截取实际画面。
- [ ] 在主屏、不同缩放的外接屏和全屏 Space 框选。核对十字光标、尺寸、裁剪与浮层位置，测试 Esc 及小于 16 pt 的选区。
- [ ] 框选外文，确认系统下载语言包并显示译文；取消后重新框选；再次使用已安装语言包。分别验证 macOS 15 的 SwiftUI 会话和 26+ 的直接会话。
- [ ] 在其他应用前台按 ⌘⇧T 启动与停止。滚动文字，确认浮层更新、鼠标穿透、键盘焦点保留、Space 切换可见，静止时无自身译文反复被识别，停止后立即消失。
- [ ] 在翻译中切换覆盖/卡片，在屏幕底部验证卡片上移；修改目标语言、间隔、字号及不透明度，核对实时效果和重启后的设置。
