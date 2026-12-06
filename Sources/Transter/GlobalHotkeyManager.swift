import Carbon
import Foundation

@MainActor
final class GlobalHotkeyManager {
    private var hotkey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private static var action: (() -> Void)?
    func register(action: @escaping () -> Void) -> Bool {
        let id = EventHotKeyID(signature: 0x54525354, id: 1)
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var received = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &received) == noErr,
                  received.signature == 0x54525354, received.id == 1 else { return OSStatus(eventNotHandledErr) }
            Task { @MainActor in GlobalHotkeyManager.action?() }
            return noErr
        }, 1, &event, nil, &handler)
        guard status == noErr else { return false }
        Self.action = action
        return RegisterEventHotKey(UInt32(kVK_ANSI_T), UInt32(cmdKey | shiftKey), id,
                                   GetApplicationEventTarget(), 0, &hotkey) == noErr
    }
}
