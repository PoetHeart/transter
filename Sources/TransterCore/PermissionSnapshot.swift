import Speech

package enum CheckedPermission: String, CaseIterable {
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

package enum PermissionState: String {
    case authorized = "已授权"
    case unauthorized = "未授权"
    case pending = "待申请"
}

package struct PermissionSnapshot: Equatable {
    let screen: Bool
    let accessibility: Bool
    let speech: SFSpeechRecognizerAuthorizationStatus

    package init(screen: Bool, accessibility: Bool, speech: SFSpeechRecognizerAuthorizationStatus) {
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
            default: .unauthorized
            }
        }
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
