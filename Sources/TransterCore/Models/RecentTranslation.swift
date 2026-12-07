import Foundation

package struct RecentTranslation: Sendable, Equatable {
    package private(set) var text: String?

    package init() {}

    package mutating func record(_ result: String) {
        if !result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { text = result }
    }

    package func copy(write: (String) -> Bool) -> String {
        guard let text else { return "暂无译文" }
        return write(text) ? "已复制译文" : "复制失败"
    }
}
