import AppKit

struct RecentTranslation {
    private var text: String?

    mutating func record(_ result: String) {
        if !result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { text = result }
    }

    @MainActor func copy(to pasteboard: NSPasteboard) -> String {
        guard let text else { return "暂无译文" }
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string) ? "已复制译文" : "复制失败"
    }
}
