import SwiftUI
import TransterCore

struct SettingsView: View {
    @State var values: AppSettings
    let apply: (AppSettings) -> Void
    var body: some View {
        Form {
            Picker("目标语言", selection: $values.target) {
                Text("简体中文").tag("zh-Hans")
                Text("繁體中文").tag("zh-Hant")
                Text("English").tag("en")
                Text("日本語").tag("ja")
                Text("한국어").tag("ko")
            }
            Slider(value: $values.interval, in: 0.3...2, step: 0.1) {
                Text("刷新间隔 \(values.interval, specifier: "%.1f") 秒")
            }
            Picker("显示模式", selection: $values.mode) {
                Text("覆盖原文").tag(DisplayMode.overlay)
                Text("选区旁卡片").tag(DisplayMode.panel)
            }
            Slider(value: $values.fontSize, in: 11...28, step: 1) { Text("字号 \(Int(values.fontSize)) pt") }
            Slider(value: $values.opacity, in: 0.3...0.95, step: 0.01) { Text("背景不透明度 \(Int((values.opacity * 100).rounded()))%") }
        }
        .padding(20).frame(width: 380)
        .onChange(of: values) { _, new in apply(new) }
    }
}
