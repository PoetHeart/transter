import Speech
import TransterCore

extension SpeechPermissionState {
    package init(_ status: SFSpeechRecognizerAuthorizationStatus) {
        switch status {
        case .authorized: self = .authorized
        case .notDetermined: self = .notDetermined
        case .denied: self = .denied
        case .restricted: self = .restricted
        @unknown default: self = .denied
        }
    }
}

extension PermissionSnapshot {
    package init(screen: Bool, accessibility: Bool, speechAuthorization status: SFSpeechRecognizerAuthorizationStatus) {
        self.init(screen: screen, accessibility: accessibility, speech: SpeechPermissionState(status))
    }
}
