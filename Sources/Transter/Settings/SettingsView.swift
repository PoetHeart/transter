import SwiftUI
import TransterCore
import TransterPlatform

struct SettingsView: View {
    @ObservedObject var coordinator: AppCoordinator
    private var values: Binding<AppSettings> { Binding(get: { coordinator.preferences }, set: { coordinator.apply($0) }) }
    @State private var cacheCount = 0
    @State private var bundleID = ""
    @StateObject private var login = LaunchAtLoginManager()
    var body: some View {
        TabView {
            general.tabItem { Text("翻译与悬停") }
            EngineSettings(coordinator: coordinator).tabItem { Text("引擎与字幕") }
        }
        .safeAreaInset(edge: .bottom) {
            Text("制作者：evan wei").font(.caption).foregroundStyle(.secondary).padding(.bottom, 8)
        }
        .frame(minWidth: 520, idealWidth: 600, minHeight: 530, idealHeight: 620)
    }
    private var general: some View {
        Form {
            Section("悬停查词") {
                Toggle("悬停翻译英文单词", isOn: values.hoverEnabled)
                Picker("悬停取词方式", selection: values.hoverCaptureMode) {
                    Text("辅助功能优先，OCR 回退").tag(HoverCaptureMode.hybrid)
                    Text("仅辅助功能").tag(HoverCaptureMode.accessibilityOnly)
                    Text("仅屏幕 OCR").tag(HoverCaptureMode.ocrOnly)
                }
                ForEach(coordinator.preferences.hoverExcludedBundleIDs, id: \.self) { id in
                    HStack { Text(id); Spacer(); Button("移除") { values.hoverExcludedBundleIDs.wrappedValue.removeAll { $0 == id } } }
                }
                HStack {
                    TextField("忽略应用的 Bundle ID", text: $bundleID)
                    Button("添加") {
                        let id = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !id.isEmpty && !coordinator.preferences.excludes(id) { values.hoverExcludedBundleIDs.wrappedValue.append(id) }
                        bundleID = ""
                    }
                }
                Toggle("优先使用离线英汉词典（简体中文）", isOn: values.hoverUseDictionary)
                LabeledContent("单词发音") { AccentPicker() }
                HStack {
                    Button("我的单词本…") { coordinator.showWordBook() }
                    Text("悬停 0.8 秒展开，轻按 ⇧ 固定后可朗读、收藏。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle("仅按住 ⌥ 时悬停翻译", isOn: values.hoverRequireOptionKey)
                Slider(value: values.hoverDelay, in: 0.1...0.6, step: 0.01) {
                    Text("悬停延迟 \(coordinator.preferences.hoverDelay, specifier: "%.2f") 秒")
                }
            }
            Section("区域翻译") {
                Picker("目标语言", selection: values.target) {
                    Text("简体中文").tag("zh-Hans")
                    Text("繁體中文").tag("zh-Hant")
                    Text("English").tag("en")
                    Text("日本語").tag("ja")
                    Text("한국어").tag("ko")
                }
                Slider(value: values.interval, in: 0.3...2, step: 0.1) {
                    Text("刷新间隔 \(coordinator.preferences.interval, specifier: "%.1f") 秒")
                }
                Picker("显示模式", selection: values.mode) {
                    Text("覆盖原文").tag(DisplayMode.overlay)
                    Text("选区旁卡片").tag(DisplayMode.panel)
                }
            }
            Section("外观") {
                Slider(value: values.fontSize, in: 11...28, step: 1) { Text("字号 \(Int(coordinator.preferences.fontSize)) pt") }
                Slider(value: values.opacity, in: 0.3...0.95, step: 0.01) { Text("背景不透明度 \(Int((coordinator.preferences.opacity * 100).rounded()))%") }
            }
            Section("翻译缓存") {
                HStack {
                    Text("已缓存 \(cacheCount) 条")
                    Spacer()
                    Button("清空缓存") { Task { await coordinator.cache.clear() } }
                        .disabled(cacheCount == 0)
                }.task {
                    for await count in await coordinator.cache.counts() { cacheCount = count }
                }
            }
            Section("通用与权限") {
                Button("辅助功能授权…") {
                    if !PermissionManager.requestAccessibilityPermission() { PermissionManager.openAccessibilitySettings() }
                }
                Toggle("登录时自动启动", isOn: Binding(get: { login.enabled }, set: { login.set($0) }))
                    .onAppear { login.refresh() }
                if let message = login.message { Text(message) }
            }
        }
        .formStyle(.grouped)
    }
}

private struct EngineSettings: View {
    @ObservedObject var coordinator: AppCoordinator
    @State private var endpoint = ""
    @State private var model = ""
    @State private var key = ""
    @State private var testing = false
    @State private var message = ""
    private var values: Binding<AppSettings> { Binding(get: { coordinator.preferences }, set: { coordinator.apply($0) }) }
    var body: some View {
        Form {
            Picker("翻译引擎", selection: values.useLLM) {
                Text("Apple 本地翻译").tag(false)
                Text("OpenAI 兼容 / Ollama").tag(true)
            }
            LabeledContent("服务预设") {
                Menu("选择预设") {
                    Button("Ollama 本地") { preset("http://localhost:11434/v1", "qwen2.5:7b") }
                    Button("OpenAI") { preset("https://api.openai.com/v1", "gpt-4o-mini") }
                    Button("DeepSeek") { preset("https://api.deepseek.com", "deepseek-flash") }
                }
            }
            TextField("Base URL", text: $endpoint)
            TextField("模型", text: $model)
            SecureField("API Key（留空保留已存密钥）", text: $key)
            HStack {
                Button("保存服务配置") {
                    guard let url = URL(string: endpoint), ["https","http"].contains(url.scheme),
                          url.host != nil, !model.isEmpty else { message = "请输入有效的服务地址与模型名称。"; return }
                    do {
                        if !key.isEmpty { try KeychainStore().save(key, account: endpoint) }
                        var settings = coordinator.preferences
                        settings.llmBaseURL = endpoint
                        settings.llmModel = model
                        coordinator.apply(settings)
                        key = ""
                        message = "服务配置已保存。"
                    } catch { message = error.localizedDescription }
                }
                Button("移除此地址的密钥") {
                    do { try KeychainStore().save("", account: endpoint); key = ""; message = "密钥已移除。" }
                    catch { message = error.localizedDescription }
                }
            }
            Button(testing ? "正在测试…" : "测试连接") {
                testing = true
                let client = LLMTranslator(baseURL: endpoint, model: model, apiKey: key.isEmpty ? nil : key)
                Task {
                    let start = ContinuousClock.now
                    defer { testing = false }
                    do {
                        let result = try await client.translate(["hello"], from: .init(identifier: "en"), to: .init(identifier: "zh-Hans"))
                        let elapsed = start.duration(to: .now).components
                        let ms = elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000
                        message = "连接成功 · \(result[0]) · \(ms) ms"
                    } catch { message = "连接失败 · " + error.localizedDescription }
                }
            }.disabled(testing || model.isEmpty || endpoint.isEmpty)
            if !message.isEmpty { Text(message) }
            Picker("字幕音频源语言", selection: values.audioLanguage) {
                Text("英语").tag("en-US")
                Text("日语").tag("ja-JP")
                Text("韩语").tag("ko-KR")
                Text("简体中文").tag("zh-Hans")
            }
        }.formStyle(.grouped).disabled(testing).onAppear {
            endpoint = coordinator.preferences.llmBaseURL
            model = coordinator.preferences.llmModel
        }
    }

    private func preset(_ address: String, _ name: String) {
        endpoint = address
        model = name
        key = ""
        message = ""
    }
}
