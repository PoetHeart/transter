import Carbon
import Foundation

@MainActor
final class GlobalHotkeyManager {
    private var registrations: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private static var actions: [UInt32: () -> Void] = [:]
    func register(region: @escaping () -> Void, hover: @escaping () -> Void, copy: @escaping () -> Void) -> Bool {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var received = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &received) == noErr,
                  received.signature == 0x54525354, [1, 2, 3].contains(received.id) else { return OSStatus(eventNotHandledErr) }
            let id = received.id
            Task { @MainActor in GlobalHotkeyManager.actions[id]?() }
            return noErr
        }, 1, &event, nil, &handler)
        guard status == noErr else { return false }
        Self.actions = [1: region, 2: hover, 3: copy]
        for (id, key) in [(1, kVK_ANSI_T), (2, kVK_ANSI_H), (3, kVK_ANSI_C)] {
            var ref: EventHotKeyRef?
            if RegisterEventHotKey(UInt32(key), UInt32(cmdKey | shiftKey), EventHotKeyID(signature: 0x54525354, id: UInt32(id)),
                                   GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                registrations.append(ref)
            }
        }
        return registrations.count == 3
    }
}
