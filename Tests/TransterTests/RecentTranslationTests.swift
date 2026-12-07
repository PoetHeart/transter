import AppKit
import Testing
@testable import TransterCore
@testable import TransterPlatform

@MainActor @Test func quickCopyKeepsLastNonemptyResultAndPreservesParagraphs() {
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    pasteboard.setString("原有内容", forType: .string)
    var recent = RecentTranslation()
    #expect(recent.copy(to: pasteboard) == "暂无译文")
    #expect(pasteboard.string(forType: .string) == "原有内容")
    recent.record("悬停释义")
    recent.record("第一段\n第二段")
    recent.record("  ")
    #expect(recent.copy(to: pasteboard) == "已复制译文")
    #expect(pasteboard.string(forType: .string) == "第一段\n第二段")
}
