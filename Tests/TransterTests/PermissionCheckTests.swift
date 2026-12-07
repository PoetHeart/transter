import Speech
import Testing
@testable import TransterCore
@testable import TransterPlatform

@Test func permissionBadgesReflectSystemStates() {
    for (speech, badge): (SFSpeechRecognizerAuthorizationStatus, String) in [
        (.notDetermined, "待申请"), (.denied, "未授权"), (.restricted, "未授权"), (.authorized, "已授权")
    ] {
        let snapshot = PermissionSnapshot(screen: false, accessibility: true, speechAuthorization: speech)
        #expect(snapshot[.screen].rawValue == "未授权")
        #expect(snapshot[.accessibility].rawValue == "已授权")
        #expect(snapshot[.speech].rawValue == badge)
    }
}

@Test func hoverPermissionMatchesCaptureMode() {
    for screen in [false, true] {
        for accessibility in [false, true] {
            #expect(HoverCaptureMode.hybrid.permitsHover(screen: screen, accessibility: accessibility) == (screen || accessibility))
            #expect(HoverCaptureMode.ocrOnly.permitsHover(screen: screen, accessibility: accessibility) == screen)
            #expect(HoverCaptureMode.accessibilityOnly.permitsHover(screen: screen, accessibility: accessibility) == accessibility)
        }
    }
}

@MainActor @Test func permissionChangesNotifyHoverAndMenuOncePerTransition() {
    @MainActor final class PermissionSource {
        var current = PermissionSnapshot(screen: false, accessibility: false, speech: .notDetermined)
    }
    let source = PermissionSource()
    var changes = 0
    let checker = PermissionTracker(readSnapshot: { source.current }, onChange: { changes += 1 })
    checker.refresh()
    #expect(changes == 0)
    source.current = PermissionSnapshot(screen: true, accessibility: true, speech: .authorized)
    checker.refresh()
    checker.refresh()
    #expect(checker.snapshot[.screen] == .authorized)
    #expect(changes == 1)
    source.current = PermissionSnapshot(screen: true, accessibility: false, speech: .authorized)
    checker.refresh()
    #expect(checker.snapshot[.accessibility] == .unauthorized)
    #expect(changes == 2)
}
