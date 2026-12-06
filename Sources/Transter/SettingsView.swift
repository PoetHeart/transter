import SwiftUI
import TransterCore

struct SettingsView: View {
    @ObservedObject var coordinator: AppCoordinator
    private var values: Binding<AppSettings> { Binding(get: { coordinator.preferences }, set: coordinator.apply) }
    @State private var bundleID = ""
    @StateObject private var login = LaunchAtLoginManager()
    var body: some View {
        TabView {
            ScrollView { general.padding() }.tabItem { Text("翻译与悬停") }
            EngineSettings(coordinator: coordinator).padding().tabItem { Text("引擎与字幕") }
        }.frame(width: 480, height: 500)
    }
    private var general: some View {
        Form {
            Toggle("悬停翻译英文单词", isOn: values.hoverEnabled)
            Picker("悬停取词方式", selection: values.hoverCaptureMode) {
                Text("辅助功能优先，OCR 回退").tag(HoverCaptureMode.hybrid)
                Text("仅辅助功能").tag(HoverCaptureMode.accessibilityOnly)
                Text("仅屏幕 OCR").tag(HoverCaptureMode.ocrOnly)
            }
            Button("辅助功能授权…") {
                if !PermissionManager.requestAccessibilityPermission() { PermissionManager.openAccessibilitySettings() }
            }
            Toggle("登录时自动启动", isOn: Binding(get: { login.enabled }, set: login.set))
                .onAppear { login.refresh() }
            if let message = login.message { Text(message) }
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
            Toggle("优先使用系统英汉词典", isOn: values.hoverUseDictionary)
            Toggle("仅按住 ⌥ 时悬停翻译", isOn: values.hoverRequireOptionKey)
            Slider(value: values.hoverDelay, in: 0.1...0.6, step: 0.01) {
                Text("悬停延迟 \(coordinator.preferences.hoverDelay, specifier: "%.2f") 秒")
            }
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
            Slider(value: values.fontSize, in: 11...28, step: 1) { Text("字号 \(Int(coordinator.preferences.fontSize)) pt") }
            Slider(value: values.opacity, in: 0.3...0.95, step: 0.01) { Text("背景不透明度 \(Int((coordinator.preferences.opacity * 100).rounded()))%") }
        }
        .padding(20).frame(width: 380)
    }
}

private struct EngineSettings: View {
    @ObservedObject var coordinator: AppCoordinator
    @State private var endpoint = ""
    @State private var model = ""
    @State private var key = ""
    @State private var message = ""
    private var values: Binding<AppSettings> { Binding(get: { coordinator.preferences }, set: coordinator.apply) }
    var body: some View {
        Form {
            Picker("翻译引擎", selection: values.useLLM) {
                Text("Apple 本地翻译").tag(false)
                Text("OpenAI 兼容 / Ollama").tag(true)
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
            Text(message)
            Picker("字幕音频源语言", selection: values.audioLanguage) {
                Text("英语").tag("en-US")
                Text("日语").tag("ja-JP")
                Text("韩语").tag("ko-KR")
                Text("简体中文").tag("zh-Hans")
            }
        }.onAppear {
            endpoint = coordinator.preferences.llmBaseURL
            model = coordinator.preferences.llmModel
        }
    }
}
