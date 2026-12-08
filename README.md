<p align="center"><strong>简体中文</strong> · <a href="README.en.md">English</a></p>

<h1 align="center">
  <img src="docs/assets/transter-header.svg" width="100%" alt="Transter — macOS 菜单栏实时屏幕与系统音频翻译工具" />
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
  <strong><a href="https://github.com/PoetHeart/transter/releases/latest">⬇️ 下载 Mac 安装包 (.dmg)</a></strong>
  &nbsp;·&nbsp; <a href="https://github.com/PoetHeart/transter/releases">版本记录</a>
  &nbsp;·&nbsp; <a href="#-核心特性">核心特性</a>
  &nbsp;·&nbsp; <a href="#-快捷键一览">快捷键</a>
  &nbsp;·&nbsp; <a href="#️-引擎与权限设置">引擎与权限</a>
  &nbsp;·&nbsp; <a href="#️-系统架构">系统架构</a>
  &nbsp;·&nbsp; <a href="https://github.com/PoetHeart/transter/issues">反馈问题</a>
  &nbsp;·&nbsp; <a href="https://poetheart.github.io/#transter">作者主站</a>
</p>

</div>

---

## ✨ 核心特性

| 模块 | 能力详情 |
| :--- | :--- |
| **🖱️ 全局悬停即指即译** | 鼠标在浏览器、编辑器、PDF、图片或任意应用英文单词上停顿约 **0.22 秒**，自动弹出半透明淡入浮层，移开/点击/滚动即刻隐藏。<br>• **零录屏混合取词**：优先使用 `AXUIElement` 毫秒级直接读取控件文本（不亮录屏指示点），图片/视频/Canvas 自动回退高精度双语 Vision OCR。<br>• **程序员友好**：自动拆分 `camelCase` / `snake_case` 标识符（如 `HTTPRequestURL` → `HTTP request URL`）。<br>• **词典 + 整行双模式**：简体中文目标支持优先读取 macOS 内置英汉词典（展示音标与最多 3 条核心释义，自动过滤汉语拼音碰撞）；按住 **`⌘`** 即可就地翻译光标所在**整行英文**。 |
| **📐 屏幕区域实时翻译** | 按 **`⌘⇧T`** 在任意显示器框选区域，支持 **原位覆盖原文** 与 **选区旁自适应卡片** 两种布局（自动选择四周剩余空间最大的一侧并防碰撞换行）。<br>• 持久 `SCStream` 帧序号去重 + `9×8` 差异哈希（dHash）+ 相邻行智能合并段落，静态画面接近 **0 CPU 占用**。 |
| **🎧 系统音频双语字幕** | 直接采集 Mac 扬声器/耳机输出音频（自动排除本应用声音），通过 `SpeechAnalyzer`（macOS 26+）或本地设备端 `SFSpeechRecognizer` 实时流式转写，在屏幕底部悬浮展示最近 **3 条双语字幕**（灰色临时识别 + 高亮定稿译文）。 |
| **🤖 本地离线 & 大模型双引擎** | • **Apple 本地离线翻译**：开箱即用，macOS 26+ 直接复用热 `TranslationSession` 会话。<br>• **OpenAI 兼容 / 本地 Ollama**：内置 **Ollama / OpenAI / DeepSeek** 一键预设与连接测速；API Key 独立保存在系统**钥匙串（Keychain）**，请求超时（12s）或异常时自动无缝回退至 Apple 本地翻译。 |
| **⚡ 极致省电与防自捕获** | • **O(1) 双向链表缓存**：本地持久化最近 **5,000 条**译文（普通词忽略大小写共享缓存，全大写缩写如 `API` 独立保留）。<br>• **智能电源策略**：息屏、锁屏、合盖休眠或切离会话时自动挂起全部采集任务，唤醒后自动恢复；开启 macOS 低电量模式时自适应放宽采样间隔。<br>• **零自我翻译死循环**：所有浮层窗口均配置不抢焦点、鼠标点击穿透、`sharingType = .none` 并在 `SCContentFilter` 中显式排除本进程窗口。 |

---

## ⌨️ 快捷键一览

| 快捷键 | 功能说明 |
| :---: | :--- |
| **`⌘ ⇧ T`** | 开始框选屏幕翻译区域 / 停止当前区域翻译 |
| **`⌘ ⇧ H`** | 一键开启 / 关闭全局鼠标悬停查词 |
| **`⌘ ⇧ C`** | 一键复制最近一次显示的译文（悬停 / 区域 / 定稿字幕通用） |
| **按住 `⌘` 悬停** | 将悬停查词临时切换为翻译光标所在的**整行英文**（光标静止时按下也可即时切换） |
| **按住 `⌥` 悬停** | 在设置中开启「仅按住 ⌥ 时悬停翻译」后的触发修饰键（同时按住 `⌥⌘` 翻整行） |
| **`Esc`** | 取消正在进行的屏幕区域框选 |

---

## 🚀 安装与快速开始

### 系统要求
- **系统**：macOS 15.0+（推荐 macOS 26+ 以获得直接 `TranslationSession` 与 `SpeechAnalyzer` 最佳体验）
- **芯片**：Apple Silicon (`arm64`)

### 方式一：下载 DMG 直接安装（推荐）
1. 前往 [最新发行版（Releases）](https://github.com/PoetHeart/transter/releases/latest) 下载 `Transter-v*-macos-arm64.dmg`（或 `.zip` 压缩包）。
2. 双击打开 DMG，将 **Transter.app** 拖入 **Applications（应用程序）** 并启动，菜单栏右上角会出现 **「A / 文」** 双语叠卡图标。
3. 点击菜单栏图标 → **「权限检测…」→「一键申请权限」**，按系统提示确认即可开始使用。

> [!NOTE]
> Release 安装包使用固定自签名证书打包，未经过 Apple Developer ID 公证。首次打开若被 macOS Gatekeeper 拦截，可在「系统设置 → 隐私与安全性」底部点击**「仍要打开」**，或在终端执行一次 `xattr -cr /Applications/Transter.app`。每个发行版均附带 `SHA256SUMS.txt` 供完整性校验。

### 方式二：从源码一键编译启动（开发者）
需安装 Xcode（含 Swift 6 工具链，项目采用纯 **Swift Package Manager** 构建，零第三方依赖）。双击仓库根目录的 **`启动 Transter.command`**，或在终端执行：

```bash
git clone https://github.com/PoetHeart/transter.git
cd transter
./"启动 Transter.command"
```
> 首次运行或源码有更新时会自动完成 Release 编译打包并启动；若已有旧进程在运行，检测到新包会自动平滑重启。

<details>
<summary><b>🛠️ 常用开发、测试与打包命令</b></summary>

```bash
# 使用完整 Xcode 工具链编译与运行全部单元测试（56 项）
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift build
swift test

# 仅构建打包 build/Transter.app（自动生成图标并按 Git 提交数递增 CFBundleVersion）
./scripts/build_app.sh

# 打包可分发的 Release 产物（.dmg / .zip / SHA256SUMS.txt，输出至 build/release/）
./scripts/package_release.sh

# 构建并安装到 /Applications/Transter.app（支持 Spotlight 聚焦启动与更稳定的开机自启）
./scripts/install_app.sh
```

</details>

---

## ⚙️ 引擎与权限设置

### 1. 权限引导与实时检测
点击菜单栏右上角的**「A / 文」双语叠卡图标 →「权限检测…」**，点击**「一键申请权限」**即可依次申请缺少的权限。按 macOS 提示分别确认，已授权项会自动跳过。也可使用每项右侧的按钮单独配置。

| 权限项 | 适用功能 | 说明 |
| :--- | :--- | :--- |
| **辅助功能** | 悬停无录屏极速取词 | 仅使用「辅助功能」即可在绝大多数原生应用、浏览器与编辑器中悬停查词，不触发系统录屏指示图标。 |
| **屏幕录制** | 区域翻译 / 图片 OCR 兜底 / 系统音频采集 | 首次开启后需按提示重启一次应用生效。 |
| **语音识别** | 系统音频实时双语字幕 | 搭配本地语音模型将系统声音实时转写为文字。 |

> **Apple 离线语言包**：首次使用某组语言翻译时，系统会自动弹出离线语言包下载确认；下载完成后全程本机离线运行。

### 2. 配置本地 Ollama 或云端大模型
打开**「设置… → 引擎与字幕」**：
1. 点击「服务预设」可快速填入 **Ollama 本地**（默认 `http://localhost:11434/v1` · `qwen2.5:7b`）、**OpenAI** 或 **DeepSeek**；
2. 填写可选的 API Key（按服务地址加密存储在 macOS 钥匙串中，不写入配置文件）；
3. 点击 **「测试连接」** 验证返回译文与往返毫秒耗时，确认无误后保存并将引擎切换为「OpenAI 兼容 / Ollama」。

<details>
<summary><b>🔐 可选：创建本地固定签名证书（避免重编后重复授权屏幕录制）</b></summary>

macOS 的屏幕录制与辅助功能授权绑定应用代码签名。默认临时签名（ad-hoc）在每次重新编译后哈希会变化；如需反复本地开发构建，建议创建一次固定证书：

1. 打开 **钥匙串访问（Keychain Access）** → 选中「登录」钥匙串 → 菜单栏选择 **证书助理 → 创建证书…**。
2. 名称填写 **`Transter Dev`**，身份类型选「自签名根证书」，证书类型选「**代码签名**」并创建（如提示未受信任，双击证书在「信任」中将代码签名设为「始终信任」）。
3. 运行 `security find-identity -v -p codesigning`，复制这张证书的 40 位指纹，在项目目录执行以下命令（替换引号中的占位文字）：
   ```bash
   git config --local transter.signingIdentity "证书指纹"
   ./scripts/build_app.sh
   codesign --verify --deep --strict build/Transter.app
   ```
   日常构建和 Release 打包都会使用固定的指纹。证书失效或私钥不可用时构建会报错。首次从临时签名切换过来，需要为新版重新授权一次。保留证书、私钥和应用标识，以便后续版本沿用同一身份。

</details>

---

## 🏗️ 系统架构

项目采用严格的 Swift 6 并发模型与三层目标隔离设计，核心领域层不依赖任何系统 UI 或硬件采集框架，便于在无 GUI 环境下高速运行全量单元测试：

```mermaid
flowchart TB
    subgraph App["Transter（Executable · 菜单栏与浮层 UI）"]
        Coordinator["AppCoordinator"] --> HC["HoverController"]
        Coordinator --> RC["RegionController"]
        Coordinator --> SC["SubtitleController"]
    end

    subgraph Platform["TransterPlatform（macOS 系统框架适配层）"]
        AX["AccessibilityWordReader<br/>(AXUIElement)"]
        SCK["ScreenCapturer / RegionStreamCapture<br/>SystemAudioCapture (ScreenCaptureKit)"]
        OCR["TextRecognizer<br/>(Vision 中英双语)"]
        Trans["AppleTranslator / LLMTranslator<br/>SystemDictionaryLookup / KeychainStore"]
        Speech["AppleSpeechTranscriber<br/>(SpeechAnalyzer / SFSpeechRecognizer)"]
    end

    subgraph Core["TransterCore（纯逻辑 · 协议 · 布局数学 · O(1) 缓存 · 管线）"]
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

- 详细分层与目录说明：[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- 阶段验收记录与桌面核验清单：[docs/PROGRESS.md](docs/PROGRESS.md)
- 历史阶段演进归档：[docs/history/PLAN_PHASES_1_18.md](docs/history/PLAN_PHASES_1_18.md)

---

<div align="center">

制作者：**[Evan Wei](https://poetheart.github.io)**（[GitHub @PoetHeart](https://github.com/PoetHeart)） · 基于 [MIT License](LICENSE) 开源

</div>
