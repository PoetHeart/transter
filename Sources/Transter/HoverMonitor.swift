import AppKit
import TransterCore

@MainActor
final class HoverMonitor {
    let tooltip = HoverTooltipPanel()
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var pending: Task<Void, Never>?
    private var optionWatcher: Task<Void, Never>?
    private var displayedWord: CGRect?

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        optionWatcher?.cancel()
        optionWatcher = nil
        dismiss()
    }

    private func dismiss() {
        pending?.cancel()
        pending = nil
        if displayedWord != nil {
            displayedWord = nil
            tooltip.hide()
        }
    }

    typealias Lookup = @MainActor (ScreenRegion, CGPoint) async throws -> HoverWordResult?

    func start(settings: AppSettings, lookup: @escaping Lookup, failure: @escaping @MainActor (Error) -> Void) {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        let handle: @MainActor (NSEvent) -> Void = { [weak self] event in
            if event.type == .mouseMoved {
                self?.schedule(settings: settings, lookup: lookup, failure: failure)
            } else {
                self?.dismiss()
            }
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: handle)
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { event in
            handle(event)
            return event
        }
        if settings.hoverRequireOptionKey {
            // Observe modifier transitions even with a stationary pointer, without monitoring keyboard events.
            optionWatcher = Task { [weak self] in
                var previous = NSEvent.modifierFlags.contains(.option)
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
                    let pressed = NSEvent.modifierFlags.contains(.option)
                    if pressed != previous {
                        previous = pressed
                        self?.schedule(settings: settings, lookup: lookup, failure: failure)
                    }
                }
            }
        }
    }

    private func schedule(settings: AppSettings, lookup: @escaping Lookup, failure: @escaping @MainActor (Error) -> Void) {
        let cursor = NSEvent.mouseLocation
        guard !settings.hoverRequireOptionKey || NSEvent.modifierFlags.contains(.option) else {
            dismiss()
            return
        }
        if displayedWord?.insetBy(dx: -8, dy: -8).contains(cursor) == true { return }
        dismiss()
        pending = Task {
            do {
                try await Task.sleep(for: .seconds(settings.hoverDelay))
                guard NSEvent.mouseLocation == cursor, NSEvent.pressedMouseButtons == 0,
                      let screen = NSScreen.screens.first(where: { $0.frame.contains(cursor) }),
                      let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                      let area = CoordinateConverter.hoverRegion(cursor: cursor, screen: screen.frame,
                                                                displayID: id, scale: screen.backingScaleFactor),
                      let hit = try await lookup(area.region, area.cursorInRegion) else { return }
                try Task.checkCancellation()
                guard NSEvent.mouseLocation == cursor,
                      !settings.hoverRequireOptionKey || NSEvent.modifierFlags.contains(.option) else { return }
                displayedWord = hit.wordScreenRect
                tooltip.show(hit, in: screen.visibleFrame)
            } catch {
                if !Task.isCancelled { failure(error) }
            }
        }
    }
}
