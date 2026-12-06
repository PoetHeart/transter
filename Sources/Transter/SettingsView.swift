import SwiftUI
import TransterCore

struct SettingsView: View {
    @ObservedObject var coordinator: AppCoordinator
    private var values: Binding<AppSettings> { Binding(get: { coordinator.preferences }, set: coordinator.apply) }
    @State private var bundleID = ""
    @StateObject private var login = LaunchAtLoginManager()
    var body: some View {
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
