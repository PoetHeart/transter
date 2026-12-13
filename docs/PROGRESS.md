# Transter Implementation Progress

- [x] **Phase 1**: Project skeleton (`Package.swift`, `TransterCore`, `Transter`, `TransterTests`), menu bar app, `build_app.sh` & `run.sh`
- [x] **Phase 2**: Screen Recording permission detection & guided prompt (`PermissionManager`)
- [x] **Phase 3**: Multi-display region selection (`RegionSelector`) & coordinate conversion + unit tests
- [x] **Phase 4**: ScreenCaptureKit capture (`ScreenCapturer`), Vision OCR (`TextRecognizer`), paragraph merging (`LineMerger`) + unit tests
- [x] **Phase 5**: Language detection (`LanguageDetector`), Apple Translation (`AppleTranslator`), LRU cache (`TranslationCache`) + unit tests
- [x] **Phase 6**: Non-activating click-through overlay (`OverlayPanel`, `OverlayView` in overlay & panel modes)
- [x] **Phase 7**: `ChangeDetector`, `LiveRegionPipeline` actor, global hotkey (`⌘⇧T`) + pipeline & detector unit tests
- [x] **Phase 8**: `SettingsView` + `AppSettings`, `README.md`, full release build & test verification
- [x] **Phase 9**: Global hover English word single-line translation (`HoverWordLookup`, `HoverTooltipPanel`, `HoverMonitor`, settings & unit tests)
- [x] **Phase 10**: Performance & responsiveness optimizations (session/filter/stream caching, blank precheck, fast-then-accurate OCR, spatial word cache, reusable overlay/AppKit tooltip, event-driven hover monitor, case-normalized word cache)
- [x] **Phase 11**: Identifier camelCase/snake_case splitting, macOS offline `DictionaryServices` phonetics & multi-sense glosses, and 5000-entry persistent disk `TranslationCache`
- [x] **Phase 12**: Global hover toggle hotkey (`⌘⇧H`), frontmost-app exclusion blacklist, and `SMAppService` Launch at Login
- [x] **Phase 13**: Accessibility (`AXUIElement`) zero-screen-recording hover word lookup + Hybrid / AX-only / OCR-only mode switching
- [x] **Phase 14**: V2 — OpenAI-compatible / Ollama `LLMTranslator` (Keychain API key + Apple fallback) & live system audio bilingual subtitles (`SCStream` + `SpeechAnalyzer`/`SFSpeechRecognizer`)
- [x] **Phase 15**: Polish & bugfixes (styled hover tooltip, auto permission recheck, subtitle icon state, improved dictionary & cache isolation, grouped settings + LLM connection test, custom `AppIcon.icns`, smart-restart launcher & install script)
- [x] **Phase 16**: Recognition accuracy fixes (accurate bilingual OCR with language correction, 2x upscaling for low-DPI crops, confidence & noise filtering, strict-then-edge hit-testing, AX tolerance & space-change cache invalidation)
- [x] **Phase 17**: Refined macOS HIG `AppIcon.icns`, menu bar「权限检测…」window next to Settings, and「制作者：evan wei」footer credit
- [x] **Phase 18**: Power saving (sleep suspend, frame-sequence skip, low-fps audio stream, Low Power Mode), fluidity (`O(1)` LRU cache + clear UI, off-main-thread AX, 90ms fade-in), and convenience (`⌘⇧C` quick copy, `⌘`-hover full-line translation)
- [x] **Phase 19**: Architecture refactor (`TransterCore` / `TransterPlatform` / `Transter` 3-layer split, library-only `TransterTests`, feature subfolders, `HoverController`/`RegionController`/`SubtitleController` decomposition, updated `AGENTS.md` + `docs/ARCHITECTURE.md`, CI workflow, git-count build versioning, single launcher script)

- [x] **Phase 20** · 1.1.0 offline dictionary, local phrase matching and sense ranking, expandable and pinnable word cards, pronunciation and saved words.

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

阶段 9 · 使用 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` 运行 `swift build` 和 `swift test` 成功，16 项测试全部通过。新增 6 项覆盖英文词提取、屏幕边缘裁剪、命中容差与空白、真实 Vision 对 “Hello Architecture World” 三个词的分别定位、显式英文源语言与缓存复用、旧设置迁移。引擎测试同时核对单行译文、全局坐标反算、排除窗口 ID 和英文目标跳过。`./scripts/build_app.sh` 完成 Release 打包；未找到 Transter Dev，使用 ad-hoc 签名。`codesign --verify --deep --strict build/Transter.app` 成功。

### 阶段 10 · 2026-12-07

- 区域选择之间保留翻译器。已安装语言对复用状态和 macOS 26+ 会话，翻译失败时仅清除受影响的语言对。截屏过滤器按显示器与排除窗口集合缓存 8 秒，单帧截屏出错后刷新重试一次。持续选区按设置的间隔使用深度为 1 的流，支持单帧回退和停止释放。
- 悬停截屏缩至 280 × 68 pt，先检查光标周围 48 × 28 pt 的亮度跨度，再按需执行快速及精确 OCR。空间缓存保留全局词框 1.5 秒。普通词大小写共享译文，全大写缩写独立。
- 悬停提示复用 AppKit 标签，区域浮层复用托管视图。鼠标微移使用 3 pt 防抖，⌥ 由事件监听。点击、滚动和前台应用切换会隐藏提示并使空间缓存失效。
- 使用完整 Xcode 工具链运行 `swift build`、`swift test` 和 `./scripts/build_app.sh`。Debug、Release 零编译警告、零错误，原有 16 项与新增 7 项测试全部通过。测试覆盖语言包状态变化、按语言对恢复、捕获流回退与幂等停止、空白快筛、两阶段 OCR、邻词命中与缓存失效、大小写共享与缩写区分。模拟同行两词连续查找共调用 1 次截图、1 次快速 OCR，主动失效后两者计数均增至 2。
- 本机微基准使用优化构建、560 × 136 px 纯色 RGB 图、居中光标。预热 10 次后计时 1,000 次，预检耗时中位数 0.049 ms，P95 为 0.089 ms。该测量仅覆盖预检函数。整机占用和端到端延迟待桌面实测。
- 打包生成 `build/Transter.app`。已核验可执行文件、Resources 目录与 Info.plist，`codesign --verify --deep --strict build/Transter.app` 通过。因本机无 Transter Dev 身份，脚本使用 ad-hoc 签名。

### 菜单栏图标 · 2026-12-07

方案 A「双语叠卡」已接入为 18 × 18 pt 的矢量模板图标。完整 Xcode 工具链下 23 项测试通过，Release 打包成功，ad-hoc 签名通过严格验证。

### 阶段 11

完整 Xcode 下 swift build、swift test 零警告零错误，25 项通过。实机确认 run 返回「瞤 rún」，解析器拒绝该词头。测试覆盖拆词、三义释义、LRU 5000 条淘汰和缓存重载。

### 阶段 12

完整 Xcode 下 swift build、swift test 零警告零错误，26 项通过。已覆盖旧设置迁移、Bundle ID 精确匹配与持久化。

### 阶段 13

完整 Xcode 下 swift build、swift test 零警告零错误，28 项通过。测试验证 AX 命中或仅 AX 模式不截图、混合模式未命中回退截图，以及 UTF-16 词框和跨屏坐标转换。

### 阶段 14

完整 Xcode 下 swift build、swift test 零警告零错误，31 项通过。模拟 HTTP 测试验证请求地址、Bearer、12 秒超时配置、超时回退、数组解析与条数校验。字幕测试覆盖临时原文、定稿翻译、最近三条与缓存命中。Release 打包成功；plutil -lint、codesign --verify --deep --strict、可执行文件和 Resources 目录核验通过。本机未找到 Transter Dev，使用 ad-hoc 签名。

### 译文显示范围修复 · 2026-12-07

- 卡片同步测量本次译文，按四周可用空间摆放。覆盖块按换行高度排布，必要时扩大窗口并贴合屏幕可见边界。
- 悬停释义支持最多四行，宽度上限 520 pt。OCR 捕获范围扩大至 420 × 104 pt，中心对比度预检范围为 48 × 28 pt。字幕宽度上限提高至 920 pt，按实际标签宽度测高并增加 8 pt 余量。
- 完整 Xcode 工具链下 Debug 构建和 35 项测试通过。新增测试覆盖同一托管视图同步切换长短译文、四向摆放、覆盖块换行避让、悬停提示行数及屏幕边缘。Release 打包成功，已核验 Info.plist、可执行文件、Resources 目录及严格深度签名。本机使用 ad-hoc 签名。

### 阶段 15 · 2026-12-07

- 悬停浮层按外观设置渲染背景、原词、音标和译文，使用实际富文本测量换行。菜单打开、应用激活和等待辅助功能授权期间的两秒轮询均可恢复监听。授权后停止轮询，字幕单独运行时菜单图标也保持全亮。
- 词典保留单义项内部中文标点，单项上限 36 字符。词典开关变更后重置悬停结果，机翻缓存独立复用。设置页采用原生分组，提供三个引擎预设和使用当前表单配置的连接测试。
- 完整 Xcode 工具链下 Debug 与 Release 零编译警告、零错误。全量 40 项测试通过，新增 5 项覆盖富文本分层与字号测量、图标活跃状态组合、词典标点与限长、重复切换词典后的缓存隔离、连接测试的表单密钥与 HTTP 错误。
- 打包脚本从缺失图标的状态生成双语叠卡图标。包内 AppIcon.icns 非空（834,288 字节）且与源文件一致，Info.plist 的 CFBundleIconFile 为 AppIcon。可执行文件、plutil -lint、codesign --verify --deep --strict 全部通过。本机缺少 Transter Dev，脚本按约定输出提示并使用 ad-hoc 签名。
- 全部 Shell 脚本和双击启动器通过 bash -n。模拟进程验证了预先构建新版后重启旧进程、复用较新进程两种情况。安装脚本仅做语法检查，未执行安装。

### 阶段 16 · 2026-12-07

- 悬停词级 OCR 使用精确识别、语言纠错和中英自动检测。低于 1.8 像素/点的截图高质量重采样至 2 像素/点，词框仍以原选区的点为单位。最低置信度为 0.45，双字母词要求 0.65，并排除重复字母噪音。
- 本机 Vision 在 14 pt、1× 混排样本上以英文优先识别时曾将“翻译”读成 `liF`。当主请求返回相互冲突的候选时，以中文优先复核，仅对位置充分重合且识别出汉字的行采用复核结果。真实 Vision 测试按 Core Text 排版位置独立核验三个英文词和两个中文位置。
- 当前截图与缓存共用命中逻辑。优先选择包含光标的最小词框，空隙处在 3 pt 容差内按边界距离选择。悬停提示移出词框即重新判定。AX 字符范围允许 2 pt 容差。空间缓存有效期缩至 0.9 秒，切换 Space、应用失活和左键拖拽均取消悬停并使缓存失效。
- 使用完整 Xcode 工具链完成 Debug 构建和全量 44 项测试，零编译警告、零错误。覆盖相邻长短词及空隙命中、置信度边界、低分辨率混排、缓存到期与主动失效，原有空白预检及大小写缓存测试通过。
- Release 构建无编译警告。`./scripts/build_app.sh` 成功，包内可执行文件与图标已核验，`plutil -lint` 和 `codesign --verify --deep --strict` 通过。本机缺少 Transter Dev 证书，打包脚本按项目约定输出临时签名警告并使用 ad-hoc 签名。

### 阶段 17 · 2026-12-07

- 在 1024 × 1024 透明画布上绘制居中的 824 × 824 圆角底板，半径 185 px，叠加底部投影、蓝紫渐变、顶部高光与双色「A / 文」卡片。已用 iconutil 生成 ICNS 并反向解包核对十个尺寸条目。打包脚本签名后更新应用包时间戳。
- 菜单「设置…」旁新增独立的「权限检测…」窗口。打开窗口、切回应用、点击「重新检测」时读取三项系统状态，开窗期间每两秒复检，关闭后停止。状态变化触发悬停和菜单复检。「退出 Transter」下方及设置两页共用的底部均展示制作者署名。
- 完整 Xcode 下 SwiftPM Debug 和 Release 构建无编译警告、无错误。47 项测试全部通过，新增 3 项覆盖三种权限的徽章、各悬停模式的授权组合，以及授权和撤权时的刷新回调。
- 打包成功，包内图标与源文件逐字节一致，可执行文件、Info.plist 及严格深度签名验证通过。本机缺少 Transter Dev 证书，打包脚本按项目约定输出临时签名警告并使用 ad-hoc 签名。

### 阶段 18 · 2026-12-07

- 区域捕获流为每个完整帧附加序号。未收到新帧时跳过 dHash 和 OCR，处理失败后可在同一帧重试。低电量模式同时调整流与管线间隔。字幕流的视频配置为 0.1 fps、队列深度 1。
- 息屏、系统休眠、会话失活和锁屏共用挂起状态机。首次挂起保存选区和字幕状态，撤销所有挂起原因后恢复，并按原设置与当前授权重启悬停监听。
- 5000 条 LRU 通过字典和双向链表完成常数时间的命中提升与淘汰。保留旧 JSON 顺序和结构，设置页可观察条数并清空。AX 跨进程查询在独立并发队列上执行。悬停面板从隐藏态出现时使用 90 ms 淡入。
- 按住 ⌘ 可在静止光标下切换整行与单词。整行路径支持 AX 视觉行和换行符定位、Vision 行框命中与引擎缓存。⌘⇧C 和菜单操作复制最近显示的悬停、区域或字幕译文。
- 使用完整 Xcode 执行 Debug 构建和全量测试，56 项通过，零编译警告、零错误。新增 9 项涵盖电量策略、交错挂起与恢复、帧序号及同帧跳过、旧缓存重载和清空、UTF-16 行范围、AX 模拟与真实 Vision 整行翻译、长译文布局和独立剪贴板。
- Release 打包成功，包内可执行文件与图标、Info.plist 语法和严格深度签名均通过检查。Release 编译无警告。本机缺少 Transter Dev 证书，打包脚本输出项目约定的临时签名警告并使用 ad-hoc 签名。

### 阶段 19 · 2026-12-07

- 重构为三层目标结构：`TransterCore`（纯逻辑、协议与模型，零系统 UI/IO 框架导入）→ `TransterPlatform`（ScreenCaptureKit、Vision、Translation、AX、Dictionary、Keychain、Speech 及可测布局视图）→ `Transter`（轻量菜单栏应用壳）；`TransterTests` 不再依赖可执行目标 `Transter`。
- 按功能领域建立子目录（`Capture/`、`OCR/`、`Hover/`、`Translation/`、`Pipeline/`、`Layout/`、`Controllers/` 等），并将 `AppCoordinator` 拆出 `HoverController`、`RegionController`、`SubtitleController`。
- 更新 `AGENTS.md`，将历史计划归档至 `docs/history/PLAN_PHASES_1_18.md` 并新增简洁的 `docs/ARCHITECTURE.md`；新增 `.github/workflows/ci.yml`；`scripts/build_app.sh` 自动按 Git 提交数写入 `CFBundleVersion`；移除重复的 `scripts/run.sh`，统一保留 `启动 Transter.command`。
- 完整 Xcode 工具链下 Debug / Release 构建零警告零错误，全部 56 项单元测试通过，打包、`plutil -lint` 与 `codesign --verify --deep --strict` 均通过。
- 新增 `scripts/package_release.sh`，一键执行全量单测、Release 打包签名与校验，并在 `build/release/` 下生成带 `/Applications` 拖拽软链的 `.dmg`、保留签名的 `.zip` 及 `SHA256SUMS.txt`（默认版本 `1.0.0`）。

### 阶段 20 · 2026-12-13 · 1.1.0 悬停查词

- 打包时校验 ECDICT 固定版本的 SHA-256，生成只读 SQLite 数据库和词形反查索引。源文件 770,611 条记录，含短语、变形和无中文释义的记录。应用包包含数据库及来源与许可说明，无需运行时下载。
- 辅助功能与 OCR 复用取词时的相邻文字。本机匹配 2–5 个词的连续短语，合并内置专业术语、词形原形及系统词典，按词性显示。仅将无语境的基础词条缓存在内存，查词未命中时沿用原引擎。增加单词本、本机英美发音、悬停展开和短按 ⇧ 固定。
- 使用完整 Xcode 工具链在全新 SwiftPM 构建目录验证 Debug 测试和 Release 编译，零警告、零错误。68 项测试通过，覆盖变形、词典格式、平台专名、语境切换、旧缓存隔离、OCR 复用、短按 ⇧ 和单词本持久化。内置数据库完整性检查通过，两个查询均使用主键。16 个预热键轮询 1,000 次，SQLite 单条读取 P95 约 0.012 ms，不含取词、语言分析和界面绘制。
- 安装初版核查悬浮窗时发现 `Xcode` 释义为“这是”。修订版过滤说明性文字中的残缺短语，补充开发工具和平台专名，保留 `Swift`、`Python` 等普通词义。也支持指向 `took into account` 的末词时识别动词原形。
- 使用独立测试程序检查浅色、深色和长词卡。离屏面板验证精简 → 展开 → 固定 → 关闭，固定时可交互、不抢键盘焦点，整行模式保持穿透。英美系统语音分别合成到音频缓冲区。桌面实际操作另列于下方。
- 最终 DMG 与 ZIP 的 SHA-256、解包后签名、Info.plist、数据库和可执行文件均通过核验。1.0.0 与 1.1.0 的签名要求相同。通过 `./scripts/install_app.sh --prebuilt` 安装到 `/Applications/Transter.app`，与构建产物逐文件比较一致。关闭旧目录进程后核实仅安装版运行。指向安装版词库重跑 68 项测试全部通过。修订后的 Release 查词实测 `Xcode` 返回“苹果平台集成开发环境”。最终桌面窗口读取超时，未据此确认各项系统授权。

### 阶段 21 · 2026-12-13 · 1.2.0 资源占用与耗电优化

- 悬停沿用原延迟、3 点移动阈值、精确双语识别和 0.8 秒展开。连续移动共用一个等待任务。取消时停止后续 AX 请求、截图重试和 Vision 识别。支持范围读取的编辑器优先读取光标前后各最多 256 个 UTF-16 单元，长标识符和上下文不足时扩大范围。
- 保留 0.9 秒空间缓存。过期或未命中后重新截图，比较范围、排除窗口、粒度、图像格式和完整像素的 SHA-256。仅复用最近一次相同画面的识别结果，不留存原始截图。滚动、点击、切换应用或桌面会使缓存失效。
- 复用词卡视图和最近一次非固定卡片的测量结果。离屏检查发现关闭所有 SwiftUI 尺寸选项会得到零高度，已开启固有尺寸测量并增加回归测试。词典和翻译缓存共用逐条淘汰的 LRU，容量分别维持 512 和 5,000。翻译缓存用单个低优先级任务合并写入，空闲两秒落盘，连续更新时最多延后约 15 秒，退出前保存。
- 区域采集通过只保留最新序号的事件流通知管线，稳定画面不再定时取帧。启动、采集流中断、无效帧和处理失败仍有截图或重试路径。相同字幕临时结果不重复排版，定稿仅在时间范围和文本均相同时去重。
- 内存警告时保留最近 128 个词条，释放可回收的数据库页、悬停识别、采集过滤器和已隐藏的词卡。严重压力下释放全部词条缓存、词库连接、词性分析器及空闲翻译会话。保留使用中的翻译、持久化译文和收藏。
- 完整 Xcode 下 SwiftPM 测试 81 项通过。独立构建目录串行测试也通过，使用 ZIP 内的 SQLite 再次核验。离屏检查在 11、16、28 号字间切换，验证同一宿主上的精简、展开、固定、整行、恢复短词及压力释放。Release 已构建，Info.plist、严格深度签名、DMG 完整性、两份 SHA-256 和两包解包后的逐文件比对通过。签名要求与原安装版 1.1.0 一致。打包工具 hdiutil 提示旧建盘命令将弃用。
- 正常退出旧版后，使用 `./scripts/install_app.sh --prebuilt` 覆盖安装至 `/Applications/Transter.app`。逐文件对比安装版与已签名构建一致，确认仅安装版 1.2.0（构建 44）运行，使用安装版词库重跑 81 项测试全部通过。
- 对照基线为 36fabff。同一工具链使用 -O 编译，生成重复英文段落，每个长度查询 60 个位置。103,400 个 UTF-16 单元的单词定位中位数由 2.1016 ms 降到 0.0252 ms，517,000 个单元由 9.6870 ms 降到 0.0244 ms。此项只测内存文本定位，不含跨进程通信。
- 以 640 × 168 像素的固定合成截图测试 Vision，连续 6 次间隔 950 ms 查 Architecture，两版均命中 6 次，OCR 调用从 6 次降至 1 次。另以未命中的合成截图验证空结果复用。上述结果不能用于推算实际屏幕使用中的节电比例。独立词典进程模拟压力，缓存计数下降且重开后结果一致，采样未显示物理内存立即下降。

## Manual Verification

以下项目待在图形桌面执行。

- [ ] 1.2.0 · 用相同显示器、亮度和电源模式对比新旧版本。分别记录空闲、长文阅读、连续移动鼠标、静止及滚动选区、实时字幕时的 CPU、唤醒、物理内存、能耗和响应延迟。确认悬停、固定、隐藏和翻译刷新没有可感知的变慢。
- [ ] 1.2.0 · 在支持和不支持局部读取的编辑器中检查中英混排、长标识符与跨行文本。重复悬停图片，原位换字、滚动和切换桌面后确认旧结果失效。对比视频字幕与静态文档，断开采集流后检查回退和停止。
- [ ] 1.2.0 · 朗读连续两次相同句子，检查字幕不吞句。固定长词卡后切换深浅色、字号与副屏。内存警告后检查已固定卡片、收藏、翻译会话和词库按需恢复。

- [ ] 1.1.0 · 从“应用程序”打开 Transter。在「权限检测…」核实现有授权状态。在编辑器和图片中分别对比 `train a model` 与 `take the train`，以及 `bank account` 与 `river bank`。在断网环境下查 `went`、`studies`、`covariance`、`tokenizer`，复核词形、术语和例句。
- [ ] 1.1.0 · 验证停留 0.8 秒展开，普通卡点击穿透，短按 ⇧ 固定后滚动、复制、切换美式/英式朗读、收藏和关闭。检查 Shift 输入大写、⌘⇧ 快捷键不会误固定，⌥ 模式与 ⌘ 整行翻译仍可切换。在副屏边缘、大字号、切换 Space 和锁屏恢复时复核。
- [ ] 1.1.0 · 在「我的单词本…」以中英文搜索，重启后确认收藏保留并能取消收藏。并行运行区域翻译、音频字幕时确认浮窗没有被自己采集。

- [ ] 在屏幕四边交替显示长短卡片与多块覆盖译文，核对换行末字及底部扩展。在大号标题上悬停查看长释义，再用连续双语长字幕核对末行。

- [ ] 启动打包应用，在浅色与深色菜单栏核对双语叠卡；有录屏权限时分别启用悬停和区域翻译，确认图标全亮，两者关闭或缺少权限时变淡。检查中文菜单、Dock 隐藏及正常退出。
- [ ] 首次选区时拒绝授权，确认出现设置入口。在系统设置允许屏幕录制后重启，确认可截取实际画面。
- [ ] 在主屏、不同缩放的外接屏和全屏 Space 框选。核对十字光标、尺寸、裁剪与浮层位置，测试 Esc 及小于 16 pt 的选区。
- [ ] 框选外文，确认系统下载语言包并显示译文；取消后重新框选；再次使用已安装语言包。分别验证 macOS 15 的 SwiftUI 会话和 26+ 的直接会话。
- [ ] 在其他应用前台按 ⌘⇧T 启动与停止。滚动文字，确认浮层更新、鼠标穿透、键盘焦点保留、Space 切换可见，静止时无自身译文反复被识别，停止后立即消失。
- [ ] 在翻译中切换覆盖/卡片，在屏幕底部验证卡片上移；修改目标语言、间隔、字号及不透明度，核对实时效果和重启后的设置。

- [ ] 验证首次启动时的悬停权限提示、授权并重启后自动启用，以及菜单与设置开关同步。切换 ⌥ 模式，检查静止时按下、松开和调整延迟的效果。
- [ ] 在浏览器、PDF、图片和全屏应用中查词，在多屏边缘确认单行和多行浮层位置、穿透和焦点。检查词内微移保持稳定，移出、点击、滚动立即隐藏，框选时暂停，区域翻译与悬停同时使用时不捕获浮层。
- [ ] 对未安装的语言包取消下载，再次悬停，确认 60 秒冷却期内不会重复提示；下载后再次悬停验证系统译文。

- [ ] 阶段 10：对同一静态选区和滚动页面分别测量 CPU、GPU、内存与查词延迟。切换应用、点击和滚动后在旧词位置重新查词，核验浮层内容。反复启停、切换选区和卡片模式，检查捕获流释放、卡片高度和浮层穿透。
- [ ] 阶段 12：验证 ⌘⇧H、菜单忽略前台应用和登录项审批、注销后启动。
- [ ] 阶段 13：仅授权辅助功能，在编辑器与按钮上悬停；再授权录屏，在图片与外接屏验证 OCR 回退。
- [ ] 阶段 14：使用实际 Ollama 或兼容端点验证钥匙串保存与翻译；在 macOS 26+ 与 macOS 15 分别授权、播放系统音频，验证语音模型下载、双语字幕、跨 Space、连续启停和其他应用焦点。

- [ ] 阶段 15：在系统设置勾选辅助功能后切回桌面，核对自动恢复悬停。调大字号并改变透明度，检查跨屏换行；仅开启字幕时检查菜单图标。使用实际服务测试预设与连接反馈，在 Finder 查看应用图标、双击启动器验证旧进程退出。

- [ ] 阶段 16：在 1× 外接屏上悬停中英混排小字及相邻长短词，核对词框边缘与 AX 取词；在同一光标位置切换 Space、切窗及拖拽，确认旧释义及时消失。

- [ ] 阶段 17：在 Finder 核对新图标，在菜单和设置两个标签页核对底部署名。在检测窗口逐项申请授权或打开系统设置，切回应用后检查徽章、悬停监听及菜单图标，关闭再打开窗口复核状态。

- [ ] 阶段 18：运行三种翻译后依次锁屏、合盖、唤醒、解锁，检查选区、悬停与字幕恢复。切换低电量模式，在静止与滚动选区测量 CPU 与能耗。跨应用验证 ⌘⇧C、菜单栏反馈、静止光标按放 ⌘ 和浮层淡入。

- [ ] 一键申请权限：部分已授权时确认仅请求缺少的权限。依次验证语音提示、设置页授权后自动继续、跳过当前项、关闭窗口中止，以及全部授权后按钮停用。
