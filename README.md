# Transter

Transter 是 macOS 菜单栏区域翻译工具。按 **⌘⇧T**，在一块显示器上拖出需要翻译的区域。译文可以覆盖原文，也可以放在选区旁的卡片里。再次按快捷键或选择「停止翻译」即可清除浮层。框选时按 Esc 取消。

## 构建和运行

部署目标为 macOS 15。开发机使用 Apple Silicon、Swift 6.4.2 和 macOS 27.2 SDK。构建需包含 macOS 26 翻译接口的 SDK。仓库采用 Swift Package Manager。

```sh
# 本机完整 Xcode 工具链带有 Swift Testing 宏插件，仅影响当前终端
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift build
swift test
./scripts/run.sh
```

仅打包可运行 `./scripts/build_app.sh`，产物为 `build/Transter.app`。也可以直接双击项目根目录的 `启动 Transter.command` 一键启动（首次运行或代码变更时会自动构建，否则直接打开已打包的应用）。

## 首次翻译

1. 从菜单栏选择「选择区域翻译」。按系统提示，在「系统设置 → 隐私与安全性 → 屏幕与系统音频录制」（部分版本称「屏幕录制」）中启用 Transter，退出并重新打开。
2. 框选文字。Vision 在本机识别文字，Apple Translation 使用系统语言包翻译。首次使用受支持的语言组合时，在系统窗口中确认下载。取消下载后，可以重新框选再试。录制权限和语言包是两个独立的步骤。
3. 在「设置…」中选择目标语言、刷新间隔、覆盖或卡片、字号和背景不透明度。修改立即作用于当前选区并保存。出现问题时查看菜单中的状态提示。

## 为本机构建使用固定签名

临时签名会随二进制内容变化，重编后系统可能再次要求授权。可按以下步骤建立稳定的本地签名身份。

1. 打开「钥匙串访问」，选择登录钥匙串。在应用菜单中选择「证书助理 → 创建证书…」。
2. 名称填 `Transter Dev`，身份类型选「自签名根证书」，证书类型选「代码签名」。创建后确认「我的证书」中包含该证书及其私钥。如身份未列为有效，在证书的「信任」中将代码签名用途设为始终信任。
3. 运行以下命令。第一行应列出有效的 `Transter Dev`，打包脚本随后会自动选用它。首次更换签名后可能需要重新授权。

```sh
security find-identity -v -p codesigning
./scripts/build_app.sh
codesign --display --verbose=4 build/Transter.app
codesign --verify --deep --strict build/Transter.app
```

## 运行边界

- 每次监控一块屏幕上的一个矩形。截图、OCR 与翻译串行执行，实际刷新时间包含处理耗时。9×8 差异哈希会忽略轻微变化，大选区中的小文字更新可能漏检，可缩小选区。
- 语言识别受短句、专名和混合语言影响。翻译支持范围取决于系统语言包。macOS 26 及以上直接使用已安装的翻译会话，macOS 15 使用 SwiftUI 会话。两条路径均需在对应系统上人工验收。
- 截图和识别结果在内存中处理。最多缓存 500 条译文，退出时释放。设置保存在 UserDefaults。浮层允许鼠标穿透，长译文在有限空间内可能显示不全。
- 后续 V2 规划包括鼠标悬停翻译、系统音频字幕及 LLM/Ollama 引擎。本次交付范围为区域翻译 MVP。

逐阶段结果和人工核验清单见 [实施记录](docs/PROGRESS.md)。
