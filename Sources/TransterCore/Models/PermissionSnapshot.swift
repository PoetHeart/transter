import Foundation

package enum CheckedPermission: String, CaseIterable, Sendable {
    case screen = "屏幕录制"
    case accessibility = "辅助功能"
    case speech = "语音识别"

    package var purpose: String {
        switch self {
        case .screen: "截取选区和光标附近的文字，采集字幕所需的系统音频。"
        case .accessibility: "直接读取光标处控件中的英文单词。"
        case .speech: "将系统音频转写为字幕。"
        }
    }
}

package enum PermissionState: String, Equatable, Sendable {
    case authorized = "已授权"
    case unauthorized = "未授权"
    case pending = "待申请"
}

package enum SpeechPermissionState: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

package struct PermissionSnapshot: Equatable, Sendable {
    package let screen: Bool
    package let accessibility: Bool
    package let speech: SpeechPermissionState

    package init(screen: Bool, accessibility: Bool, speech: SpeechPermissionState) {
        self.screen = screen
        self.accessibility = accessibility
        self.speech = speech
    }

    package subscript(permission: CheckedPermission) -> PermissionState {
        switch permission {
        case .screen: screen ? .authorized : .unauthorized
        case .accessibility: accessibility ? .authorized : .unauthorized
        case .speech:
            switch speech {
            case .authorized: .authorized
            case .notDetermined: .pending
            case .denied, .restricted: .unauthorized
            }
        }
    }
}

@MainActor
package final class PermissionTracker {
    package private(set) var snapshot: PermissionSnapshot
    private let readSnapshot: @MainActor () -> PermissionSnapshot
    private let onChange: @MainActor () -> Void

    package init(readSnapshot: @escaping @MainActor () -> PermissionSnapshot,
                 onChange: @escaping @MainActor () -> Void) {
        self.readSnapshot = readSnapshot
        self.snapshot = readSnapshot()
        self.onChange = onChange
    }

    @discardableResult
    package func refresh() -> Bool {
        let latest = readSnapshot()
        guard latest != snapshot else { return false }
        snapshot = latest
        onChange()
        return true
    }
}

extension HoverCaptureMode {
    package func permitsHover(screen: Bool, accessibility: Bool) -> Bool {
        switch self {
        case .hybrid: screen || accessibility
        case .ocrOnly: screen
        case .accessibilityOnly: accessibility
        }
    }
}
