# Transter — macOS 实时屏幕翻译工具 实施计划（Codex CLI 执行版）

## 0. 目标与范围

做一个类似 Translix 的 macOS 菜单栏实时屏幕翻译应用。

- **当前执行范围（MVP，阶段 1–8）**：框选屏幕区域 → 定时截屏 → 画面/文本变化检测 → 本地 OCR → 本地翻译 → 半透明无干扰浮层显示译文 + 全局快捷键 + 设置面板 + 完整测试与打包脚本。
- **暂不执行（V2，仅在用户另行要求时实现）**：鼠标悬停翻译、系统音频实时字幕、LLM/Ollama 翻译引擎。
- **默认设定**：
  - Bundle ID：`com.alec.transter`
  - 界面语言：简体中文
  - 默认翻译目标语言：简体中文（`zh-Hans`）
  - SwiftPM 部署目标：`.macOS(.v15)`，在需要时使用 `if #available(macOS 26.0, *)` 调用新 API。

---

## 1. 目标拆分与目录结构

为保证 `swift test` 能稳定测试所有核心逻辑（不依赖启动 `NSApplication` 主事件循环），拆分为 **库目标 `TransterCore`** + **可执行目标 `Transter`** + **测试目标 `TransterTests`**：

```text
transter/
├── AGENTS.md
├── Package.swift
├── README.md
├── docs/
│   ├── PLAN.md
│   └── PROGRESS.md
├── Resources/
│   ├── Info.plist                  # LSUIElement=YES, bundle id, 权限文案
│   └── Transter.entitlements       # 不开沙盒（MVP）
├── scripts/
│   ├── build_app.sh                # swift build -c release → build/Transter.app → codesign
│   └── run.sh                      # 调用 build_app.sh 后 open build/Transter.app
├── Sources/
│   ├── TransterCore/
│   │   ├── Models/
│   │   │   ├── ScreenRegion.swift      # 选区模型 + AppKit/CG/Vision 坐标转换工具
│   │   │   ├── RecognizedLine.swift    # OCR 行与段落合并逻辑
│   │   │   ├── TranslatedBlock.swift   # 渲染给浮层的译文块
│   │   │   └── AppSettings.swift       # 设置模型与 UserDefaults 持久化
│   │   ├── Capture/
│   │   │   ├── ScreenCapturing.swift   # protocol ScreenCapturing
│   │   │   └── ScreenCapturer.swift    # ScreenCaptureKit 实现
│   │   ├── OCR/
│   │   │   ├── TextRecognizing.swift   # protocol TextRecognizing
│   │   │   ├── TextRecognizer.swift    # Vision VNRecognizeTextRequest 实现
│   │   │   └── LineMerger.swift        # 行合并为段落（纯逻辑，重点单测）
│   │   ├── Translation/
│   │   │   ├── Translator.swift        # protocol Translator + LanguageDetecting
│   │   │   ├── LanguageDetector.swift  # NLLanguageRecognizer 实现
│   │   │   ├── AppleTranslator.swift   # Apple Translation 框架实现
│   │   │   └── TranslationCache.swift  # LRU 缓存（容量 500）
│   │   └── Pipeline/
│   │       ├── ChangeDetector.swift    # 32x32 灰度 dHash + 文本归一化去重
│   │       └── LiveRegionPipeline.swift# actor：定时采集→去重→OCR→翻译→回调渲染
│   └── Transter/
│       ├── App/
│       │   ├── TransterApp.swift       # @main，NSApplication (.accessory)
│       │   ├── AppCoordinator.swift    # 串联菜单栏、选区、管线、浮层、快捷键、设置
│       │   └── StatusBarController.swift
│       ├── Permissions/
│       │   └── PermissionManager.swift # 屏幕录制权限检测与引导
│       ├── Capture/
│       │   └── RegionSelector.swift    # 多屏全屏透明选区窗口（Esc 取消）
│       ├── Overlay/
│       │   ├── OverlayPanel.swift      # 无边框、置顶、穿透、sharingType = .none
│       │   └── OverlayView.swift       # SwiftUI 渲染（覆盖模式 / 侧栏模式）
│       ├── Hotkey/
│       │   └── GlobalHotkeyManager.swift # Carbon RegisterEventHotKey (⌘⇧T)
│       ├── Translation/
│       │   └── LanguagePackDownloadWindow.swift # SwiftUI .translationTask 触发语言包下载
│       └── Settings/
│           └── SettingsView.swift
└── Tests/
    └── TransterTests/
        ├── CoordinateConversionTests.swift
        ├── LineMergerTests.swift
        ├── ChangeDetectorTests.swift
        ├── TranslationCacheTests.swift
        ├── TextRecognizerTests.swift       # CoreGraphics 动态绘制英文图片喂给 Vision
        └── LiveRegionPipelineTests.swift   # 使用 Mock 端到端验证去重/缓存/并发防重入
```

---

## 2. 核心协议与数据流

```text
定时器 (0.3s–2.0s，默认 0.5s)
  │
  ▼
ScreenCapturer.capture(region:, excludedWindowIDs:) -> SendableCGImage
  │
  ▼
ChangeDetector.hasImageChanged(image) ── 否 ──► 跳过
  │ 是
  ▼
TextRecognizer.recognize(image, in: region) -> [RecognizedLine]
  │
  ▼
LineMerger.merge(lines) -> [TextParagraph]
  │
  ▼
ChangeDetector.hasTextChanged(paragraphs) ── 否 ──► 跳过
  │ 是
  ▼
LanguageDetector.detect(text) ── 与目标语言相同 ──► 保留原文或跳过翻译
  │ 不同
  ▼
TranslationCache 查缓存 ── 命中 ──► 直接组装 TranslatedBlock
  │ 未命中
  ▼
Translator.translate(texts, from:, to:) ──► 写缓存 ──► OverlayPanel 渲染
```

关键类型签名（`TransterCore` 公共接口）：

```swift
public struct SendableCGImage: @unchecked Sendable {
    public let cgImage: CGImage
    public init(_ cgImage: CGImage) { self.cgImage = cgImage }
}

public struct ScreenRegion: Sendable, Equatable {
    /// AppKit 全局坐标（左下原点，单位 pt），方便直接给 NSPanel 定位
    public let appKitRect: CGRect
    /// 对应显示器的 CGDirectDisplayID
    public let displayID: CGDirectDisplayID
    /// 选区在该显示器局部 CG 坐标（左上原点，单位 pt），给 SCStreamConfiguration.sourceRect 用
    public let displayLocalCGRect: CGRect
    /// 该显示器的 backingScaleFactor
    public let scaleFactor: CGFloat
}

public struct RecognizedLine: Sendable, Equatable {
    public let text: String
    /// 相对于选区的坐标（左上原点，单位 pt，范围在 0...region.width / height）
    public let rectInRegion: CGRect
    public let confidence: Float
}

public struct TextParagraph: Sendable, Equatable {
    public let text: String
    public let rectInRegion: CGRect
}

public struct TranslatedBlock: Sendable, Equatable, Identifiable {
    public let id: String
    public let sourceText: String
    public let translatedText: String
    public let rectInRegion: CGRect
}

public protocol ScreenCapturing: Sendable {
    func capture(region: ScreenRegion, excludingWindowIDs: Set<CGWindowID>) async throws -> SendableCGImage
}

public protocol TextRecognizing: Sendable {
    func recognize(_ image: SendableCGImage, regionSize: CGSize) async throws -> [RecognizedLine]
}

public protocol LanguageDetecting: Sendable {
    func dominantLanguage(for text: String) -> Locale.Language?
}

public protocol Translator: Sendable {
    var id: String { get }
    func translate(
        _ texts: [String],
        from source: Locale.Language?,
        to target: Locale.Language
    ) async throws -> [String]
}
```

> 坐标系说明：把 `RecognizedLine` 和 `TranslatedBlock` 的坐标统一成**相对于选区左上角的 pt 坐标 (`rectInRegion`)**，这样：
> 1. Vision 归一化坐标 `(x, y, w, h)`（左下原点）转 `rectInRegion`（左上原点）只需：`CGRect(x: box.minX * regionSize.width, y: (1 - box.maxY) * regionSize.height, width: box.width * regionSize.width, height: box.height * regionSize.height)`。
> 2. SwiftUI `OverlayView` 原点也是左上角，直接按 `rectInRegion` 布局即可，不需要反复翻 Y 轴！

---

## 3. 分阶段任务与验收标准

### 阶段 1：项目骨架 + 菜单栏 + 打包脚本
- 创建 `Package.swift`（`swift-tools-version: 6.0`，`.macOS(.v15)`，targets：`TransterCore`、`Transter`、`TransterTests`，均开启 Swift 6 语言模式）。
- 创建 `Resources/Info.plist`：`CFBundleIdentifier = com.alec.transter`，`LSUIElement = true`，`NSScreenCaptureUsageDescription` 等说明。
- 创建 `Resources/Transter.entitlements`（空 dict，不开 App Sandbox）。
- 实现 `TransterApp.swift`（`NSApplication.shared.setActivationPolicy(.accessory)`，通过 `AppDelegate` 启动 `AppCoordinator`）。
- 实现 `StatusBarController.swift`：SF Symbol `character.bubble`，菜单项：
  - `选择区域翻译`（快捷键提示 `⌘⇧T`）
  - `停止翻译`（空闲时禁用）
  - 分隔线
  - `设置…`
  - `退出 Transter`
- 实现 `scripts/build_app.sh` 与 `scripts/run.sh`（给 `chmod +x`）：
  - `build_app.sh`：执行 `swift build -c release`，组装 `build/Transter.app/Contents/{MacOS/Transter,Resources,Info.plist}`，检测钥匙串中是否存在 `Transter Dev` 签名身份，有则使用，没有则用 `codesign --force --deep --sign -` 并打印黄色警告提示如何创建固定签名证书。
- **自动验收（Codex 执行）**：
  - `swift build` 和 `swift test` 通过。
  - `./scripts/build_app.sh` 成功产出 `build/Transter.app`，`plutil -lint build/Transter.app/Contents/Info.plist` 通过，`codesign --verify --deep --strict build/Transter.app` 通过。
- **人工验收**：运行 `./scripts/run.sh`，菜单栏出现图标，Dock 无图标，可正常退出。

### 阶段 2：权限管理与引导
- 实现 `PermissionManager.swift`：
  - `hasScreenRecordingPermission() -> Bool`（调用 `CGPreflightScreenCaptureAccess()`）
  - `requestScreenRecordingPermission() -> Bool`（调用 `CGRequestScreenCaptureAccess()`）
  - `openScreenRecordingSettings()`（打开 `x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture`）
  - 权限未授予时弹出简洁的 `NSAlert`，说明需要在「系统设置 → 隐私与安全性 → 屏幕录制」中勾选 Transter 并重启应用，提供「打开系统设置」按钮。
- 启动「选择区域翻译」前先检查权限；未授权则引导并中止选区。
- **自动验收**：`swift build` & `swift test` 通过。
- **人工验收**：首次点击选区弹出权限引导，授权并重启后不再提示。

### 阶段 3：多屏区域选择与坐标转换
- 在 `TransterCore/Models/ScreenRegion.swift` 实现纯函数坐标转换器 `CoordinateConverter`：
  - 给定主屏高度（AppKit 全局坐标基准）、目标屏的 AppKit `frame`、用户拖出的 AppKit `selectionRect` 和 `scaleFactor`，计算出 `displayLocalCGRect`（供 ScreenCaptureKit 使用）并裁剪到目标屏幕边界内。
- 实现 `RegionSelector.swift`：
  - 为 `NSScreen.screens` 的每块屏幕创建一个覆盖全屏的透明无边框 `NSWindow`（`level = .screenSaver`，半透明暗色遮罩，十字光标）。
  - 拖动时高亮选区矩形并显示宽高尺寸标签；松开鼠标返回 `ScreenRegion`；按 `Esc` 或选区过小（< 16×16 pt）则取消。
- **自动验收**：编写 `CoordinateConversionTests.swift` 覆盖主屏、左侧/右侧/上方外接屏、Retina 2x、边界裁剪场景，`swift test` 全部通过。
- **人工验收**：在主屏与外接屏上框选，选框视觉对齐准确，按 Esc 可取消。

### 阶段 4：ScreenCaptureKit 截屏 + Vision OCR + 段落合并
- 实现 `ScreenCapturer.swift`：
  - 用 `SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)` 找到 `region.displayID` 对应的 `SCDisplay`。
  - 过滤掉 `excludingWindowIDs`（排除本应用浮层窗口）构造 `SCContentFilter(display:excludingWindows:)`。
  - 配置 `SCStreamConfiguration`：`sourceRect = region.displayLocalCGRect`，`width = Int(region.displayLocalCGRect.width * region.scaleFactor)`，`height = Int(region.displayLocalCGRect.height * region.scaleFactor)`，`showsCursor = false`。
  - 调用 `SCScreenshotManager.captureImage(contentFilter:configuration:)` 返回 `SendableCGImage`。
- 实现 `TextRecognizer.swift`：
  - 使用 `VNRecognizeTextRequest`：`recognitionLevel = .accurate`，`usesLanguageCorrection = true`，`automaticallyDetectsLanguage = true`。
  - 过滤低置信度噪声（`< 0.25`）和纯空白文本，将 Vision 归一化坐标转换为 `rectInRegion`。
- 实现 `LineMerger.swift`：
  - 将视觉上属于同一段落的 `RecognizedLine` 按从上到下排序并合并：纵向间距 `< 1.5 * min(lineA.height, lineB.height)` 且水平有重叠或左对齐接近时合并为一个 `TextParagraph`，求联合外接矩形，英文单词间自动补空格，中日韩字符间不插多余空格。
- **自动验收**：
  - `LineMergerTests.swift`：覆盖多行英文合并、中日韩合并、分栏/远距不误合并。
  - `TextRecognizerTests.swift`：用 CoreGraphics 在内存里绘制一张包含 `"Hello World\nScreen Translation"` 的白底黑字 `CGImage`，调用 `TextRecognizer.recognize(...)`，断言识别出期望文字且坐标在合理范围内。
  - `swift test` 全部通过。

### 阶段 5：语言检测 + Apple Translation + LRU 缓存
- 实现 `LanguageDetector.swift`（`NLLanguageRecognizer`），并实现语言匹配判断（例如源语言和目标语言主语言码相同时跳过翻译，注意 `zh-Hans` / `zh-Hant` 区分）。
- 实现 `TranslationCache.swift`（actor 或并发安全结构）：
  - Key：`(sourceText归一化结果, targetLanguageIdentifier)`
  - 容量上限 500，LRU 淘汰策略，支持 `get` / `set` / `clear` / `count`。
- 实现 `AppleTranslator.swift`：
  - 先用 `LanguageDetector` 确定 `source`（如果调用方没传）。
  - 用 `LanguageAvailability().status(from: source, to: target)` 检查状态：
    - `.installed`：在 `#available(macOS 26.0, *)` 下直接创建 `TranslationSession(installedSource: source, target: target)`，调用 `translations(from:)` 批量翻译（保留顺序，映射回 `[String]`）。
    - `.supported`：抛出自定义错误 `TranslationFailure.languagePackNotInstalled(source:target:)`，由 `AppCoordinator` 唤起 `LanguagePackDownloadWindow`（SwiftUI `.translationTask` 调用 `prepareTranslation()` 触发系统语言包下载）。
    - `.unsupported`：抛出 `TranslationFailure.unsupportedLanguagePair`。
- **自动验收**：
  - `TranslationCacheTests.swift`：验证命中、更新访问顺序、超过容量 500 时淘汰最久未使用项。
  - `swift test` 覆盖 `LanguageDetector` 对中/英/日文的判断。

### 阶段 6：无干扰浮层渲染（OverlayPanel + OverlayView）
- 实现 `OverlayPanel.swift`（`@MainActor`）：
  - 子类或配置 `NSPanel`，`styleMask: [.borderless, .nonactivatingPanel]`
  - `level = .statusBar`（或 `.floating` 之上确保可见）
  - `ignoresMouseEvents = true`
  - `isOpaque = false`，`backgroundColor = .clear`，`hasShadow = false`
  - `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]`
  - `sharingType = .none`（系统级防录屏自捕获）
  - 提供 `windowID: CGWindowID` 供 `ScreenCapturer` 再次显式排除。
- 实现 `OverlayView.swift`（SwiftUI）：
  - **覆盖模式（`.overlay`）**：在 `region.appKitRect` 位置展示透明容器，每个 `TranslatedBlock` 按 `rectInRegion` 精确定位，深色半透明圆角背景 + 清晰白字，字号按设置与框高自适应。
  - **侧栏/底部卡片模式（`.panel`）**：紧贴选区下方（若超出屏幕底部则放选区上方）展示半透明深色卡片，逐段列出译文，自动调整高度。
  - 两种模式都加淡淡的 1pt 细虚线框（仅覆盖模式可选显示），方便用户知道当前监控范围；停止翻译时立刻隐藏并销毁/清空内容。
- **自动验收**：`swift build` & `swift test` 通过。
- **人工验收**：浮层不抢焦点、鼠标可穿透点击下方内容、切 Space 仍可见、不会自我翻译循环。

### 阶段 7：实时管线 + 变化检测 + 全局快捷键
- 实现 `ChangeDetector.swift`：
  - 图像去重：将 `CGImage` 缩放到 9×8 灰度图计算 64-bit 差异哈希（dHash），计算汉明距离；距离 `<= threshold`（默认 `4`）视为画面未变。
  - 文本去重：将 `[TextParagraph]` 归一化（折叠多余空白、trim）拼接比较，完全相同则跳过翻译。
  - 提供 `reset()` 在重新框选区域时清空状态。
- 实现 `LiveRegionPipeline.swift`（actor）：
  - 按 `refreshInterval`（0.3s–2.0s，默认 0.5s）循环执行。
  - **严格防重入**：上一帧未完成时跳过本次触发，避免请求堆积。
  - 串联 `ScreenCapturer → ChangeDetector(image) → TextRecognizer → LineMerger → ChangeDetector(text) → TranslationCache / Translator → onUpdate(@MainActor)`。
  - 捕获并上报可恢复错误（如语言包未安装、权限丢失），不会导致崩溃或死循环刷屏（对同类错误做退避）。
- 实现 `GlobalHotkeyManager.swift`：
  - 用 Carbon `RegisterEventHotKey` 注册全局快捷键 `⌘⇧T`：空闲时触发选区，正在翻译时停止翻译（或重新选区，菜单同步更新）。
- **自动验收**：
  - `ChangeDetectorTests.swift`：相同图片距离为 0、轻微像素变化判断、大幅变化触发、文本归一化去重。
  - `LiveRegionPipelineTests.swift`：使用 Mock `ScreenCapturing`、`TextRecognizing`、`Translator` 验证：
    1. 相同画面连续 3 帧只触发 1 次 OCR 与 1 次翻译；
    2. 画面变但文本相同不重复调用 Translator；
    3. 缓存命中时不调用 Translator；
    4. `stop()` 后立即停止后续任务。
  - `swift test` 全部通过。

### 阶段 8：设置界面 + README + 完整交付验收
- 实现 `AppSettings.swift`（UserDefaults 持久化）与 `SettingsView.swift`（独立 `NSWindow` 承载）：
  - 目标语言（简体中文 / 繁体中文 / English / 日本語 / 한국어）
  - 刷新间隔滑块（0.3s – 2.0s，步长 0.1s）
  - 显示模式（覆盖原文 / 选区旁卡片）
  - 字体大小（11 – 28 pt）
  - 背景透明度（0.3 – 0.95）
  - 设置变更实时生效到运行中的管线与浮层。
- 编写完整的 `README.md`：
  - 功能简介
  - 环境要求与构建运行命令（`./scripts/run.sh`）
  - 创建固定本地签名证书 `Transter Dev` 的图文/命令步骤（解决重编后屏幕录制权限失效问题）
  - 权限配置说明（屏幕录制、Apple 离线翻译语言包下载）
  - 已知限制与后续 V2 规划
- **最终自动验收（Codex 必须全部通过才算完成）**：
  1. `swift build` 零警告/零错误（或仅记录无法消除的系统 SDK 警告）
  2. `swift build -c release` 成功
  3. `swift test` 全部通过
  4. `./scripts/build_app.sh` 成功且 `codesign --verify --deep --strict build/Transter.app` 通过
  5. `docs/PROGRESS.md` 阶段 1–8 全部勾选并附验证结果摘要

### 阶段 9：全局鼠标悬停英文单词一行自动翻译（高优先级核心功能）
- **目标**：鼠标在**任何界面**（浏览器、PDF、图片、终端、视频、游戏、原生 App）移到英文单词上并短暂静止（默认 `0.22s`，无需按键），自动在单词上方（顶部空间不足时放下方）跳出**一行简洁译文浮层**（例如 `example  示例`）；光标移开、点击或滚动时立刻隐藏。
- **核心模块（`TransterCore`）**：
  - `RecognizedWord`（`text: String`, `rectInRegion: CGRect`, `confidence: Float`）与 `protocol WordRecognizing: Sendable`。
  - `EnglishWordExtractor`：从 OCR 行文本中提取英文单词范围（`[A-Za-z]+(?:['’-][A-Za-z]+)*`，长度 `>= 2`，过滤标点、纯数字与非英文）。
  - 扩展 `TextRecognizer: WordRecognizing`：对光标附近小区域执行 `VNRecognizeTextRequest`（`recognitionLanguages = ["en-US"]`，`.accurate`，`usesLanguageCorrection = true`），通过 `VNRecognizedText.boundingBox(for: range)` 获取**每个英文单词的精确边界框**并转换为 `rectInRegion`。
  - `CoordinateConverter.hoverRegion(cursor:screen:displayID:scale:boxSize:)`：以光标为中心截取约 `320 × 84 pt` 的区域并裁剪到屏幕内，同时返回精确的 `cursorInRegion`（支持屏幕四边裁剪后的精确偏移）。
  - `HoverWordHitTester`：判断 `cursorInRegion` 命中的英文单词（约 `4 pt` 容差；多命中时选中心最近者；空白处返回 `nil`，绝不误弹）。
  - `HoverWordEngine`（actor）：串联 `ScreenCapturer → WordRecognizing → HoverWordHitTester → TranslationCache → Translator`，**显式传入 `from: Locale.Language(identifier: "en")`**（避免 `NLLanguageRecognizer` 对单个英文单词识别失败），将译文归一化为单行，缓存命中直接返回，并将命中的 `rectInRegion` 转回全局 AppKit `wordScreenRect`。目标语言为英文时直接返回 `nil`。
- **界面与监听（`Transter`）**：
  - `HoverTooltipPanel`（`@MainActor`）：无边框、不抢焦点、鼠标穿透（`ignoresMouseEvents = true`）、`level = .statusBar`、`sharingType = .none`、`collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]`；展示紧凑单行深色半透明胶囊（英文原词 + 单行译文，`lineLimit(1)`），紧贴 `wordScreenRect` 上方 `6 pt`（顶边不够时放下方），水平裁剪在 `screen.visibleFrame` 内；对外暴露 `windowID`。
  - `HoverMonitor`（`@MainActor`）：用 `NSEvent.addGlobalMonitorForEvents` 和 `addLocalMonitorForEvents` 监听 `.mouseMoved`、`.leftMouseDown`、`.rightMouseDown`、`.scrollWheel`（无需辅助功能权限）；光标静止达到 `hoverDelay` 后触发查词；若当前已显示浮层且光标仍在 `wordScreenRect.insetBy(dx: -8, dy: -8)` 内则保持稳定不重扫；移出或点击/滚轮时立刻隐藏。区域框选拖动期间暂停悬停触发。
  - `AppSettings`（向后兼容旧 `UserDefaults` JSON，用 `decodeIfPresent`）：新增 `hoverEnabled`（默认 `true`）、`hoverRequireOptionKey`（默认 `false`，默认直接悬停，设置中可切换为按住 `⌥` 触发）、`hoverDelay`（默认 `0.22`，范围 `0.1...0.6`）。
  - `StatusBarController` / `AppCoordinator` / `SettingsView`：
    - 菜单栏顶部新增「悬停翻译英文单词」开关项（勾选状态与 `hoverEnabled` 同步）；应用启动时若已开启且已有屏幕录制权限则自动启动监听，若未授权则在菜单显示提示并在用户点击开关或首次需要时引导授权。
    - 悬停翻译遇到语言包未安装时调用 `LanguagePackDownloadWindow`（加冷却避免取消后反复弹窗）。
    - 截屏时同时排除 `overlay.windowID` 与 `hoverTooltip.windowID`。
- **自动验收（Codex 执行，必须全部通过）**：
  - `HoverWordLookupTests.swift` 覆盖：
    1. `EnglishWordExtractor` 标点剥离、连字符/撇号、过滤中文与数字；
    2. `CoordinateConverter.hoverRegion` 居中与屏幕边缘裁剪时的 `cursorInRegion` 精度；
    3. `HoverWordHitTester` 精确命中与空白返回 `nil`；
    4. 真实 Vision 词级 OCR 测试：内存中渲染 `"Hello Architecture World"`，验证在 `"Architecture"` 位置命中返回 `"Architecture"`；
    5. Mock `HoverWordEngine` 测试：验证显式传 `en` 源语言、单行化、二次悬停命中缓存不重调引擎、以及 `wordScreenRect` 反算准确；
    6. 旧版 `AppSettings` JSON 反序列化向后兼容测试。
  - `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test` 全部通过，`./scripts/build_app.sh` 与 `codesign --verify --deep --strict build/Transter.app` 通过。
  - 更新 `docs/PROGRESS.md` 与 `README.md`，提交 git commit（`feat(phase-9): global hover English word single-line translation`）。

### 阶段 10：低占用与高流畅度性能优化（全部 6 项）
- **目标**：在不增加新系统权限、不破坏任何已有功能的前提下，全面降低 CPU/GPU/内存占用并显著缩短悬停查词与区域翻译延迟。
- **优化项 1：`AppleTranslator` 会话与可用性缓存**
  - 将 `AppleTranslator` 改为 `public actor AppleTranslator: Translator`（兼容已有 `id` 和 `init`）。
  - 按 `(sourceIdentifier, targetIdentifier)` 缓存已确认 `.installed` 的状态，并在 `#available(macOS 26, *)` 下缓存复用 `TranslationSession(installedSource:target:)`（避免每次查词都重建 XPC/翻译会话）。
  - 翻译抛错时自动清除对应语言对的缓存会话和状态，保证异常后可自愈；非 `.installed` 状态不缓存，确保用户下载完语言包后立刻可用。
  - 在 `AppCoordinator` 中复用水热实例，避免每次切换选区重建丢弃会话缓存。
- **优化项 2：`ScreenCapturer` 缓存 `SCContentFilter` + 区域模式持久 `SCStream`**
  - 在 `ScreenCapturer` actor 中按 `(displayID, excludingWindowIDs)` 缓存 `SCContentFilter`（TTL 约 8 秒；截屏报错时自动清缓存刷新重试一次），避免每次悬停或每帧都调用 `SCShareableContent.excludingDesktopWindows(...)` 枚举全系统窗口。
  - 为持续区域监控模式增加轻量持久流捕获会话（或 `SCStream` 帧缓冲，配置 `minimumFrameInterval` 与 `queueDepth = 1`，停止时彻底 `stopCapture()` 释放；若流启动失败自动回退到单帧 `SCScreenshotManager`），减少周期性启停截图管线的 GPU/WindowServer 开销。
- **优化项 3：悬停 OCR 提速三件套（空白快筛 + 先 `.fast` 后 `.accurate` + 同行邻词空间缓存）**
  - **空白/纯色预检（`HoverImagePrecheck`）**：纯函数检查光标周围小区域（约 `48 × 28 pt` 对应像素）的灰度亮度跨度（`max - min < 14` 视为纯色留白），直接跳过 Vision OCR（耗时 `< 0.5ms`）。
  - **两阶段 OCR**：默认悬停截屏尺寸收紧至 `280 × 68 pt`；`WordRecognizing` 支持 `fast: Bool`（或 `recognizeWordsFast` + `recognizeWords`），`HoverWordEngine` 先跑 `.fast` 并做命中测试，命中则立即返回，未命中再回退 `.accurate`（兼顾极速与小字准确率）。
  - **同行邻词空间缓存**：`HoverWordEngine` 缓存最近一次 OCR 识别出的所有 `[RecognizedWord]` 全局屏幕坐标（短 TTL `1.5s`），提供 `invalidateSpatialCache()`。鼠标在同一行移到相邻单词时直接命中内存词表，**0 截屏、0 OCR**；滚动、点击、切换前台应用或超时立即失效。
- **优化项 4：浮层视图复用（消除频繁重建 `NSHostingView`）**
  - `HoverTooltipPanel` 改为纯轻量 AppKit 视图（圆角暗色背景层 + 复用 `NSTextField(labelWithString:)`，零 SwiftUI 托管重建开销），每次 `show` 仅更新文字与 `setFrame`。
  - `OverlayPanel` 复用单一状态对象与单一 `NSHostingView`，每次 `show` 仅更新状态与 `setFrame`，不再反复销毁重建 `NSHostingView`。
- **优化项 5：降低 `HoverMonitor` 事件风暴与 0 空转唤醒**
  - `mouseMoved` 防抖改用单个可取消 `DispatchWorkItem`（移动距离 `< 3 pt` 且已有待触发计划时不重复取消重建），仅在停顿到期时创建异步查词 `Task`。
  - 移除 50ms `optionWatcher` 轮询，改用 `.flagsChanged` 全局 + 本地事件监听 `⌥` 键状态变化，空闲时 0 CPU 唤醒。
  - 监听点击、滚轮与前台应用切换（`NSWorkspace.didActivateApplicationNotification`），触发时立刻清空空间词缓存并隐藏悬停浮层。
- **优化项 6：词缓存键大小写归一化**
  - 新增 `HoverWordCacheKey.normalize(_ word: String) -> String`：全大写英文缩写（如 `API`、`HTTP`、`JSON`）保持原样，普通词与首字母大写词（如 `Example` / `example`）统一转小写作为缓存键，提高命中率。
- **自动验收（Codex 执行，必须全部通过）**：
  - 新增 `HoverPerformanceTests.swift`（或扩展测试），覆盖：
    1. `HoverImagePrecheck` 对纯色图返回 `false`，对渲染文字图返回 `true`；
    2. 同行邻词空间缓存：先查 `"Hello"` 触发 1 次截屏 + 1 次 OCR，随后光标移到同行 `"World"` 直接命中空间缓存（截屏和 OCR 次数仍为 1），调用 `invalidateSpatialCache()` 后重新截屏；
    3. 先 `.fast` 后 `.accurate` 回退逻辑：`.fast` 命中不调用 `.accurate`，`.fast` 未命中时调用 `.accurate`；
    4. `HoverWordCacheKey.normalize`：`"Example"` 与 `"example"` 归一一致并共享缓存，`"API"` 与 `"api"` 保持区分；
    5. 原有 16 项测试全部保持通过。
  - 运行 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test` 全部通过，`./scripts/build_app.sh` 零警告零错误，并通过 `codesign --verify --deep --strict build/Transter.app`。
  - 更新 `docs/PROGRESS.md` 与 `README.md`，提交 git commit（`perf(phase-10): cache sessions/filters, optimize hover OCR and reuse overlay views`）。

### 阶段 11：代码拆词 + 离线词典音标多义 + 翻译缓存磁盘持久化
- **11.1 代码驼峰 / 蛇形拆词（`IdentifierWordSplitter`）**
  - 在 `TransterCore` 中实现纯函数拆词器，支持 `camelCase`（`fetchUserProfile` → `fetch user profile`）、连续大写缩写（`HTTPRequestURL` → `HTTP request URL`、`userID` → `user ID`）、`snake_case`（`max_retry_count` → `max retry count`）与连字符。
  - 扩展 `EnglishWordExtractor` 支持提取包含下划线的代码标识符（`[A-Za-z]+(?:[_\-'’][A-Za-z]+)*`），并在 `HoverWordEngine` 中对需要拆词的标识符：用拆开的自然语言短语送翻译（胶囊左侧仍显示原标识符，右侧显示精准中文译文）。
- **11.2 macOS 离线词典音标与多义补充（`SystemDictionaryLookup` + `DictionaryEntryParser`）**
  - 使用 `CoreServices.DictionaryServices`（`DCSCopyTextDefinition`）实现协议 `DictionaryLookingUp: Sendable`，仅在目标语言为 `zh-Hans`、且为普通单个英文词（非多词短语/非拆词标识符）、且设置 `hoverUseDictionary == true`（默认开启）时优先查询。
  - **已实测关键防坑**：本机 `DCSCopyTextDefinition(nil, "run", ...)` 会被汉语词典按拼音误匹配为 `瞤 rún （瞤）〈文〉...`！`DictionaryEntryParser` **必须严格校验**词条不能以 CJK 字符开头且词头与查询英文词一致（忽略大小写），否则视为误匹配返回 `nil` 回退到主翻译引擎。
  - 成功匹配英汉词典条目（如 `architecture | BrE ..., AmE ... | noun ① ... ② ...`）时，提取音标（优先 `AmE` / `BrE`）+ 最多 3 个简明中文释义（剥离英文括号释义、拼音、`▸` 例句与 `‹...›` 搭配），拼成单行（如 `/tʃɑrdʒ/ 收取；费用；充电`）。
- **11.3 翻译缓存持久化到磁盘（`TranslationCache` 容量 5000）**
  - `TranslationCache` 默认容量扩为 `5000`，支持可选 `storageURL: URL?`（生产默认 `~/Library/Application Support/Transter/translation_cache.json`，测试可传临时目录或 `nil`）。
  - 启动加载既有缓存；写入后采用防抖异步原子落盘（如 2 秒合并写盘），并提供 `flush()` 在应用退出前立即持久化。
- **自动验收**：单元测试覆盖驼峰/缩写/蛇形拆词、真实与模拟词典解析（含 `"run"` 拼音碰撞防误判）、磁盘缓存读写与 5000 条容量上限及重载恢复；`swift test` 全通并提交 `feat(phase-11): identifier splitting, offline dictionary glosses, and persistent cache`。

---

### 阶段 12：悬停快捷键（⌘⇧H）+ 前台应用黑名单 + 登录自启动
- **12.1 多全局快捷键（`GlobalHotkeyManager`）**
  - 重构 `GlobalHotkeyManager` 支持注册多组 Carbon 全局热键（按 `EventHotKeyID.id` 分发）：
    - `⌘⇧T`（id = 1）：区域翻译启停；
    - `⌘⇧H`（id = 2）：悬停翻译一键开关（菜单栏项同步展示 `⌘⇧H`）。
- **12.2 前台应用不打扰黑名单**
  - `AppSettings` 新增 `hoverExcludedBundleIDs: [String]`（默认空，向后兼容旧 JSON）。
  - `HoverMonitor` 在触发查词前检查 `NSWorkspace.shared.frontmostApplication?.bundleIdentifier`，命中黑名单直接静默跳过。
  - 菜单栏新增快捷操作「忽略当前应用（App名）」/「取消忽略当前应用」，一键增删并实时生效；设置页展示已忽略列表并支持移除/添加。
- **12.3 登录时自动启动（`LaunchAtLoginManager`）**
  - 使用 `ServiceManagement` 的 `SMAppService.mainApp` 封装开机自启状态读取与开关，正确处理 `.enabled` / `.requiresApproval` / 失败错误文案；设置页增加「登录时自动启动」Toggle。
- **自动验收**：单元测试覆盖 `AppSettings` 黑名单与新字段兼容编解码、黑名单匹配逻辑；`swift test` 全通并提交 `feat(phase-12): hover shortcut, app exclusion list, and launch at login`。

---

### 阶段 13：辅助功能（`AXUIElement`）无录屏优先取词 + 混合模式
- **13.1 辅助功能权限（`PermissionManager`）**
  - 新增 `hasAccessibilityPermission()`（`AXIsProcessTrusted()`）、`requestAccessibilityPermission()` 与打开 `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility`。
- **13.2 `AccessibilityWordReader`（协议 `AccessibilityWordReading`）**
  - 纯函数 `AXWordLocator`：给定一段文本与光标命中的字符偏移 `index`，向左右扩展定位完整的英文单词或代码标识符（复用 `EnglishWordExtractor`），同时返回其在原串中的 `NSRange`；对短文本标题（如单个英文按钮标签）支持直接命中。
  - 实机读取器 `AccessibilityWordReader`：将 AppKit 光标坐标转 CG 全局左上坐标，调用 `AXUIElementCopyElementAtPosition`，忽略本进程自身 PID；优先通过 `kAXRangeForPositionParameterizedAttribute` + `kAXValueAttribute`（或 `kAXStringForRangeParameterizedAttribute`）+ `kAXBoundsForRangeParameterizedAttribute` 取精准单词与屏幕框（转换回 AppKit 坐标）。
- **13.3 混合取词管线与设置（`HoverCaptureMode`）**
  - 新增 `public enum HoverCaptureMode: String, Codable, Sendable { case hybrid, accessibilityOnly, ocrOnly }`，默认 `.hybrid`。
  - `HoverWordEngine` 支持注入可选 `axReader` 与 `mode`：
    - `.hybrid`：优先尝试 AX 零录屏取词；若 AX 未授权或当前控件取不到英文词（图片/视频/Canvas/游戏），自动无缝回退至现有 ScreenCaptureKit + Vision OCR！
    - `.accessibilityOnly`：仅使用 AX，完全不调用 ScreenCaptureKit、不要求屏幕录制权限。
    - `.ocrOnly`：仅使用 ScreenCaptureKit + Vision OCR。
  - `AppCoordinator` 与 `StatusBarController` 按当前 `hoverCaptureMode` 检查对应权限；设置页新增「悬停取词方式」选择与辅助功能授权引导按钮。
- **自动验收**：单元测试覆盖 `AXWordLocator` 光标偏移边界取词与代码标识符定位、混合模式「AX 命中不调截屏 OCR」「AX 返回 nil 回退 OCR」「仅 AX 模式不调截屏」三种路径；`swift test` 全通并提交 `feat(phase-13): accessibility-first hybrid hover word lookup`。

---

### 阶段 14：V2 扩展 — OpenAI 兼容 / Ollama 大模型引擎 + 系统音频实时双语字幕
- **14.1 Keychain 密钥存储 + OpenAI 兼容 / Ollama 引擎**
  - `KeychainStore`：基于 `Security.framework` 安全存取 LLM API Key（绝不存 `UserDefaults`），提供可测试协议。
  - `LLMTranslator`（`actor`，遵循 `Translator` 协议）：支持配置 `baseURL`（默认 `http://localhost:11434/v1`）、`model`（默认 `qwen2.5:7b`）与可选 Bearer API Key；发往 `/chat/completions`，要求严格 JSON 字符串数组返回并按输入条数校验（支持剥离 markdown 代码块包裹），请求超时 12 秒。
  - `FallbackTranslator`（遵循 `Translator` 协议）：主引擎（`LLMTranslator`）超时或报错时自动回退至 `AppleTranslator`，保证翻译不中断。
  - `AppSettings` 与 `SettingsView` 新增引擎切换（Apple 本地翻译 / OpenAI 兼容 & Ollama）、Base URL、Model、API Key（存钥匙串）。
- **14.2 系统音频实时双语字幕**
  - `Resources/Info.plist` 补充 `NSSpeechRecognitionUsageDescription`。
  - `SystemAudioCapture`：基于 `SCStream`（`capturesAudio = true`、`excludesCurrentProcessAudio = true`）采集系统音频 PCM 缓冲并安全启停。
  - `SpeechTranscribing` 协议 + `AppleSpeechTranscriber`：在 `#available(macOS 26.0, *)` 优先使用 `SpeechAnalyzer` + `SpeechTranscriber`（可查 SDK `/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk/System/Library/Frameworks/Speech.framework/Modules/Speech.swiftmodule/arm64e-apple-macos.swiftinterface`），macOS 15 回退 `SFSpeechRecognizer`（`requiresOnDeviceRecognition = true`）。
  - `LiveAudioSubtitlePipeline`（actor）：接收流式 `TranscriptSegment(text, isFinal)`，实时展示灰色临时原文；句子定稿（或文本稳定防抖）后调用当前 `Translator` + `TranslationCache` 生成双语字幕，保留最近 3 条 `SubtitleEntry`。
  - `SubtitlePanel`（`@MainActor`）：屏幕底部居中、无边框、不抢焦点、鼠标穿透、`sharingType = .none`、`collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`，复用视图展示最近 2–3 条双语字幕（临时句灰字、定稿句原文 + 高亮译文）。
  - 菜单栏新增「开启系统音频字幕 / 停止系统音频字幕」及设置页音频源语言（默认 `en-US`，支持 `ja-JP`、`ko-KR`、`zh-Hans`）。
- **最终自动验收（阶段 14 完成后）**：
  - 单元测试覆盖 `LLMTranslator` JSON 解析/代码块剥离/长度校验/Mock HTTP 超时回退 `FallbackTranslator`、以及 `LiveAudioSubtitlePipeline` 临时结果与定稿双语翻译、3 条滚动窗口与缓存复用。
  - `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test` 全部通过（零警告零错误）。
  - `./scripts/build_app.sh`、`plutil -lint build/Transter.app/Contents/Info.plist` 与 `codesign --verify --deep --strict build/Transter.app` 全部通过。
  - 更新 `docs/PROGRESS.md` 与 `README.md`，提交 `feat(phase-14): LLM/Ollama translator and live system audio subtitles`。

### 阶段 15：体验打磨、暗坑修复、专属 App 图标与安装工具
- **15.1 悬停浮层应用设置 + 视觉层级优化**
  - `HoverTooltipPanel` 接收 `OverlayStyle`，实时应用用户设置的 `fontSize` 与 `opacity`（不再写死 `13 pt` / `0.84`）。
  - 用 `NSAttributedString` 拉开视觉层级：英文原词（柔和浅灰/淡蓝白、中等字重）+ 音标（`/…/` 淡灰）+ 中文译文（纯白清晰高亮）；同步更新 `TooltipLayout` 基于实际字体与富文本精确测量多行尺寸，确保不截字。
- **15.2 辅助功能权限自动复检 + 音频字幕图标高亮修复**
  - 修复 `StatusBarController.update(...)`：新增 `subtitlesActive: Bool`，使悬停、区域翻译或系统音频字幕任一活跃时图标均保持 `1.0` 全亮。
  - 当开启了依赖辅助功能的悬停模式但尚未授权时，在打开菜单、激活应用以及轻量轮询（如 2 秒间隔，授权后立刻停止）中自动复检 `PermissionManager.hasAccessibilityPermission()`，用户勾选权限切回桌面后立刻自动拉起悬停监听并点亮图标，无需手动重开关或重启。
- **15.3 离线词典解析增强 + 词典/机翻缓存隔离**
  - 优化 `DictionaryEntryParser`：支持保留中文释义内部的顿号/逗号/省略号连贯短语（单义项适度限长防冗长），并兼容无 `①②` 编号的单义项词条；保持对 `run → 瞤 rún` 拼音误匹配的严格拦截。
  - 隔离词典结果与机器翻译缓存（本地离线词典零延迟直接返回，不写入机器翻译 `TranslationCache`），确保在设置里开关「优先使用系统英汉词典」对已查过的词立刻生效、不串味。
- **15.4 设置页原生分组美化 + 大模型「测试连接 & 预设」**
  - 重构 `SettingsView` 为 `.formStyle(.grouped)`，按「悬停查词」「区域翻译」「外观」「通用与权限」分组，去掉多余硬编码窄宽度留白。
  - 在「引擎与字幕」页增加：常用预设一键填充（Ollama 本地 / OpenAI / DeepSeek），以及「测试连接」按钮（用当前表单地址/模型/密钥发送 `"hello"` 测试连通性并展示返回译文与耗时 ms，或明确错误提示）。
- **15.5 专属圆角 App 图标（`AppIcon.icns`）+ 智能重启启动器 + 安装脚本**
  - 新增 `scripts/generate_app_icon.swift`：基于方案 A（双语叠卡 `A / 文`），用 CoreGraphics 绘制 macOS 风格圆角深靛蓝渐变底 + 居中白色双语叠卡矢量图标，生成各尺寸 `.iconset` 并用系统 `iconutil -c icns` 产出 `Resources/AppIcon.icns`。
  - `Resources/Info.plist` 增加 `CFBundleIconFile = AppIcon`，`scripts/build_app.sh` 自动将 `Resources/AppIcon.icns` 打包进 `build/Transter.app/Contents/Resources/AppIcon.icns`（缺失时自动生成）。
  - 升级 `启动 Transter.command`：即使本次未重新编译，若检测到 `build/Transter.app/Contents/MacOS/Transter` 的修改时间晚于正在运行的 `Transter` 进程启动时间，自动重启旧进程以保证永远运行最新版。
  - 新增 `scripts/install_app.sh`（`chmod +x`）：一键构建并同步安装到 `/Applications/Transter.app`（验收时只做 `bash -n` 语法校验，不要在自动化流程里写入 `/Applications`）。
- **自动验收**：
  - 补充单元测试覆盖词典增强提取、词典/机翻切换不串缓存、`TooltipLayout` 随字号变化测量、字幕活跃状态图标高亮逻辑等。
  - `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test` 全部通过（零警告零错误）。
  - `./scripts/build_app.sh` 成功，核验 `build/Transter.app/Contents/Resources/AppIcon.icns` 存在且非空、`plutil -lint` 与 `codesign --verify --deep --strict build/Transter.app` 通过、`bash -n` 校验所有脚本通过。
  - 更新 `docs/PROGRESS.md` 与 `README.md`，提交 `feat(phase-15): polish hover UI, auto-recheck permissions, app icon, and launcher`。

### 阶段 16：悬停与 OCR 识别准确率专项修复
- **目标**：解决用户反馈的“有时识别错误”问题，重点消除 `.fast` 无纠错错字、中英混排/图标误识、长短词相邻抢命中、小字号/1x 屏失真以及切屏空间缓存滞后。
- **16.1 高精度中英双语 OCR + 置信度与噪音过滤（`TextRecognizer.swift`、`HoverWordLookup.swift`）**
  - 悬停词级 OCR 改用 `recognitionLevel = .accurate` + `usesLanguageCorrection = true`（彻底去掉会吞掉错字、不回退 `.accurate` 的无纠错 `.fast` 主路径；保持或调整 `WordRecognizing` 接口清晰简洁）。
  - `recognitionLanguages = ["en-US", "zh-Hans"]` 且 `automaticallyDetectsLanguage = true`，让中文字符按中文识别并被 `EnglishWordExtractor` 过滤，避免把汉字笔画强行硬解码为 `II` / `ll` / `rn` 等错误英文。
  - 词级识别最低置信度从 `0.25` 提高到 `0.45`；增加轻量噪音过滤（如 2 字母纯相同字母噪音 `ll`、`ii`、`II`、低置信度 2 字母短串要求更高置信度 `>= 0.65`）。
  - **低分辨率小图自动 2× 高质量放大**：当 `CGImage` 相对 `regionSize` 的实际像素缩放比 `< 1.8`（如 1x 外接屏或低 DPI 画面）时，使用 `CGContext.interpolationQuality = .high` 放大至 `2x` 再送 Vision 识别（输出坐标依然按 `regionSize` 归一化不变）。
- **16.2 修复 `HoverWordHitTester` 长词旁短词抢命中 Bug**
  - 第一轮：优先严格匹配 `rect.contains(cursor)`（不膨胀）；若多框重叠，选面积更小或离中心更近者。确保光标在 `to architecture` 的 `a` 字母上必中 `architecture`，绝不被旁边短词 `to` 抢走。
  - 第二轮：仅当无严格命中时，才用小容差 `rect.insetBy(dx: -3, dy: -3).contains(cursor)`，且按**点到矩形边界的最短欧氏距离**（而非到 `midX` 的中心距离）选最近词。
- **16.3 AX 容差与空间缓存及时失效**
  - `AccessibilityWordReader` 对 `kAXBoundsForRangeParameterizedAttribute` 的命中判断增加 `1.5–2 pt` 容差（`bounds.insetBy(dx: -2, dy: -2).contains(position)`），减少因亚像素取整导致有效 AX 词误回退。
  - 空间缓存 TTL 适当收紧至 `0.9s`，并在 `HoverMonitor` 中补充监听 `NSWorkspace.activeSpaceDidChangeNotification`、`NSApplication.didResignActiveNotification` 与鼠标拖拽事件（`.leftMouseDragged`），切换桌面/窗口/拖拽时立即清空空间缓存。
- **自动验收**：
  - 补充单元测试覆盖：
    1. `to architecture` 相邻长短词命中回归测试（光标在长词左侧边缘必中长词，空隙处按边框距离命中）；
    2. 真实 Vision 中英混排 + 小号 1x 图片识别测试（`"设置 Settings client modern 翻译"`：三个英文词准确无误，悬停在 `"设置"` / `"翻译"` 上返回 `nil`）；
    3. 噪音与低置信度过滤测试；
    4. 更新受影响的原测试（如不再依赖 `.fast` 吞错字路径，保留空白预检、空间缓存、大小写归一等性能测试全部通过）。
  - 运行 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test` 全部通过（零警告零错误），运行 `./scripts/build_app.sh`、`plutil -lint`、`codesign --verify --deep --strict build/Transter.app`，更新 `docs/PROGRESS.md`，提交 `fix(phase-16): improve hover OCR accuracy, bilingual filtering, and hit-testing`。

### 阶段 17：精制 macOS 应用图标 + 权限检测入口 + 制作者署名
- **17.1 精制 macOS HIG 应用图标（`scripts/generate_app_icon.swift` + `Resources/AppIcon.icns`）**
  - 按 Apple macOS App Icon HIG 比例重绘应用图标：1024×1024 画布内居中 `824×824` 圆角矩形（圆角约 185 px），带柔和底部投影、深海蓝至靛紫精致渐变、顶部细微高光描边，以及居中立体的双语叠卡 `A / 文` 矢量图形（后卡略淡、前卡微亮更有层次感）。
  - 使用系统 `iconutil -c icns` 重新生成完整多尺寸 `Resources/AppIcon.icns`；在 `scripts/build_app.sh` 打包末尾执行 `touch "$app"` 触发 Finder 刷新图标缓存。
- **17.2 菜单栏「设置…」旁新增「权限检测…」与独立检测窗口**
  - 在 `StatusBarController` 的菜单中紧邻「设置…」增加「权限检测…」，点击弹出独立的 `PermissionCheckWindow`（SwiftUI `PermissionCheckView`）。
  - 封装可测试的状态模型 `PermissionSnapshot`（含屏幕录制、辅助功能、语音识别 3 项状态与文案），窗口内实时展示每项的授权徽章（已授权 / 未授权 / 待申请）、用途说明及对应的一键「申请授权 / 打开系统设置」按钮（语音识别接入 `SFSpeechRecognizer.authorizationStatus()` / `requestAuthorization` 与 `x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition`）。
  - 提供「重新检测」按钮，并在窗口显示或切回应用时自动刷新，检测到新授权后自动触发 `AppCoordinator` 刷新悬停与菜单状态。
- **17.3 最下面增加「制作者：evan wei」**
  - 在菜单栏菜单最底部（「退出 Transter」下方，加分隔线）新增只读署名项 `制作者：evan wei`。
  - 在设置窗口最底部同样展示简洁浅色页脚 `制作者：evan wei`。
- **自动验收**：
  - 补充单元测试覆盖 `PermissionSnapshot` 状态与菜单/权限逻辑；
  - 运行 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test` 全部通过（零警告零错误）；
  - 重新生成 `Resources/AppIcon.icns`，运行 `./scripts/build_app.sh`、`plutil -lint`、`codesign --verify --deep --strict build/Transter.app` 全部通过；
  - 更新 `docs/PROGRESS.md` 与 `README.md`，提交 `feat(phase-17): refined macOS HIG app icon, permission checker, and author credit`。

### 阶段 18：极致流畅度、节能省电与日常便利性升级
- **18.1 节能省电（息屏挂起 + 静态帧跳过 + 音频流降帧 + 低电量自适应）**
  - **息屏/休眠/锁屏自动挂起与恢复**：监听 `NSWorkspace.screensDidSleepNotification`、`willSleepNotification`、`sessionDidResignActiveNotification` 与对应唤醒通知；离开/合盖时挂起运行中的区域监控、悬停监听与系统音频字幕（保留挂起前状态），唤醒后自动恢复；抽出纯状态机 `SleepSuspendState` 供单测。
  - **静态帧序号跳过**：`RegionFrames` 记录单调递增的 `frameSequence: UInt64`；`LiveRegionPipeline` 在流未产出新帧时直接跳过 dHash 与 OCR，静态画面接近 0 CPU 占用。
  - **系统音频流压低空视频帧率**：`SystemAudioCapture` 配置 `minimumFrameInterval = CMTime(value: 10, timescale: 1)`（0.1 fps）与 `queueDepth = 1`，消除 60fps 空视频帧唤醒。
  - **低电量模式自适应**：监听 `NSProcessInfoPowerStateDidChange` 与 `ProcessInfo.processInfo.isLowPowerModeEnabled`，实现纯函数 `PowerPolicy.effectiveInterval(base:lowPower:)`（低电量时放宽区域刷新间隔为 `min(2.5, max(1.0, base * 1.5))`）。
- **18.2 流畅度（`O(1)` 缓存 + 后台 AX + 90ms 淡入）**
  - **`O(1)` 双向链表 `TranslationCache`**：替换线性数组 `order.removeAll`，使 5000 条 LRU 读写达到 `O(1)` 微秒级，保持磁盘持久化格式兼容；在设置页展示「已缓存 N 条」与「清空缓存」按钮。
  - **后台队列执行 AX IPC**：将 `AccessibilityWordReader` 的跨进程 `AXUIElement` 调用放到独立并发队列（不阻塞 `@MainActor`，也不占用 Swift 协作线程池），消除慢响应窗口引起的界面卡顿。
  - **悬停浮层 90ms 轻柔淡入**：`HoverTooltipPanel` 从隐藏态出现时使用 `NSAnimationContext` 做 90ms `alphaValue` `0 → 1` 淡入；可见态切词直接平滑更新不闪烁。
- **18.3 日常高频便利性（`⌘⇧C` 一键复制译文 + 按住 `⌘` 悬停翻整行）**
  - **全局快捷键 `⌘⇧C` 复制最近译文**：扩展 `GlobalHotkeyManager` 注册 `⌘⇧C`（id = 3），菜单栏新增「复制最近译文（`⌘⇧C`）」；记录悬停/区域/字幕产出的最近译文，一键写入系统剪贴板并给出短暂「已复制译文」反馈。
  - **悬停按住 `⌘` 翻译光标所在整行英文**：新增 `HoverLookupGranularity`（`.word` / `.line`）；默认仍为单词，按住 `⌘` 悬停（或光标停留时按下 `⌘`）自动切换整行模式：AX 路径提取光标所在整行英文（`AXWordLocator.lineRange(in:at:)`），OCR 路径命中光标所在整行文本并调用当前翻译引擎 + 缓存，在悬停浮层完整展示整行译文。
- **自动验收**：
  - 补充单元测试覆盖：`O(1)` `TranslationCache` 淘汰与持久化、`PowerPolicy.effectiveInterval`、`SleepSuspendState` 挂起恢复、`RegionStreamCapture` 同帧跳过、`AXWordLocator.lineRange` 与 `HoverWordEngine` `.line` 整行模式（AX + OCR + 缓存）。
  - 运行 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test` 全部通过（零警告零错误）。
  - 运行 `./scripts/build_app.sh`、`plutil -lint build/Transter.app/Contents/Info.plist`、`codesign --verify --deep --strict build/Transter.app` 全部通过。
  - 更新 `docs/PROGRESS.md` 与 `README.md`，提交 `feat(phase-18): power saving, O(1) LRU cache, line hover mode, and quick copy`（本轮不执行 `git push`）。

---

## 4. 全部规划状态
阶段 1–18 已覆盖 MVP、全局悬停、性能优化、离线词典、AX 混合取词、V2（大模型引擎 + 系统音频字幕）、体验打磨、识别准确率修复、图标/权限检测/署名及节能流畅度便利性升级。
