import AppKit
import TransterCore

@MainActor
final class HoverMonitor {
    var onTranslation: ((String) -> Void)?
    let tooltip: HoverTooltipPanel
    private var shiftTap = ShiftTap()
    private var globalMonitor: Any?
    private var localMonitor: Any?
    var isMonitoring: Bool { globalMonitor != nil || localMonitor != nil }
    private var dwell = HoverDwell()
    private var mayHaveRecognition = false
    private var lookupTask: Task<Void, Never>?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var invalidate: (() -> Void)?
    private var displayedWord: CGRect?

    init(book: WordBook) {
        tooltip = HoverTooltipPanel(book: book)
        tooltip.onClose = { [weak self] in self?.dismiss() }
    }

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        for (center, token) in observers { center.removeObserver(token) }
        observers.removeAll()
        invalidateOnce()
        invalidate = nil
        dismiss()
    }

    private func invalidateOnce() {
        guard mayHaveRecognition else { return }
        mayHaveRecognition = false
        invalidate?()
    }

    private func cancelLookup() {
        tooltip.cancelExpansion()
        shiftTap = ShiftTap()
        dwell = HoverDwell()
        lookupTask?.cancel()
        lookupTask = nil
    }

    private func dismiss() {
        cancelLookup()
        hideCard()
    }

    private func hideCard() {
        if displayedWord != nil {
            displayedWord = nil
            tooltip.hide()
        }
    }

    typealias Lookup = @MainActor (ScreenRegion, CGPoint, HoverLookupGranularity) async throws -> HoverWordResult?

    func start(settings: AppSettings, invalidate: @escaping @MainActor () -> Void, lookup: @escaping Lookup, failure: @escaping @MainActor (Error) -> Void) {
        self.invalidate = invalidate
        let workspace = NSWorkspace.shared.notificationCenter
        for (center, name) in [(workspace, NSWorkspace.didActivateApplicationNotification),
                               (workspace, NSWorkspace.activeSpaceDidChangeNotification),
                               (NotificationCenter.default, NSApplication.didResignActiveNotification)] {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.dismiss()
                    self?.invalidateOnce()
                }
            }
            observers.append((center, token))
        }
        var commandPressed = NSEvent.modifierFlags.contains(.command)
        var optionPressed = NSEvent.modifierFlags.contains(.option)
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .leftMouseDragged, .rightMouseDown, .otherMouseDown, .scrollWheel, .flagsChanged]
        let handle: @MainActor (NSEvent) -> Void = { [weak self] event in
            guard let self else { return }
            if event.type == .flagsChanged {
                let pressed = event.modifierFlags.contains(.option)
                let command = event.modifierFlags.contains(.command)
                let shiftKey = event.keyCode == 56 || event.keyCode == 60
                let allowed = shiftKey && tooltip.canPin && !command && !event.modifierFlags.contains(.control)
                    && (!pressed || settings.hoverRequireOptionKey)
                let toggle = shiftTap.update(pressed: event.modifierFlags.contains(.shift), eligible: allowed,
                                             time: event.timestamp,
                                             keyDowns: CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown))
                let changed = command != commandPressed || (settings.hoverRequireOptionKey && pressed != optionPressed)
                commandPressed = command
                optionPressed = pressed
                if toggle {
                    if tooltip.isPinned { dismiss() }
                    else { cancelLookup(); tooltip.pin() }
                } else if changed && !tooltip.isPinned {
                    schedule(settings: settings, lookup: lookup, failure: failure, force: true)
                }
            } else if tooltip.isPinned {
                if event.type != .mouseMoved { shiftTap = ShiftTap() }
                return
            } else if event.type == .mouseMoved {
                schedule(settings: settings, lookup: lookup, failure: failure)
            } else {
                dismiss()
                invalidateOnce()
            }
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: handle)
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { event in
            handle(event)
            return event
        }
    }

    private func schedule(settings: AppSettings, lookup: @escaping Lookup, failure: @escaping @MainActor (Error) -> Void, force: Bool = false) {
        let cursor = NSEvent.mouseLocation
        guard !settings.hoverRequireOptionKey || NSEvent.modifierFlags.contains(.option) else {
            dismiss()
            return
        }
        if !force, displayedWord?.contains(cursor) == true { return }
        let action = dwell.move(to: cursor, now: .now, delay: .seconds(settings.hoverDelay), force: force)
        guard action != .ignore else { return }
        if !force || displayedWord?.contains(cursor) != true { hideCard() }
        guard action == .start else { return }
        tooltip.cancelExpansion()
        shiftTap = ShiftTap()
        lookupTask?.cancel()
        lookupTask = Task { @MainActor [weak self] in
            while let deadline = self?.dwell.deadline, deadline > .now {
                do { try await Task.sleep(until: deadline, clock: .continuous) }
                catch { return }
            }
            guard let self, !Task.isCancelled else { return }
            dwell = HoverDwell()
            let cursor = NSEvent.mouseLocation
            let granularity: HoverLookupGranularity = NSEvent.modifierFlags.contains(.command) ? .line : .word
            var didShow = false
            defer {
                if !didShow && !Task.isCancelled { self.dismiss() }
            }
            do {
                mayHaveRecognition = true
                guard !NSApp.isActive || NSApp.keyWindow == nil,
                      !settings.excludes(NSWorkspace.shared.frontmostApplication?.bundleIdentifier), NSEvent.mouseLocation == cursor, NSEvent.pressedMouseButtons == 0,
                      let screen = NSScreen.screens.first(where: { $0.frame.contains(cursor) }),
                      let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                      let area = CoordinateConverter.hoverRegion(cursor: cursor, screen: screen.frame,
                                                                displayID: id, scale: screen.backingScaleFactor, granularity: granularity),
                      let hit = try await lookup(area.region, area.cursorInRegion, granularity) else { return }
                try Task.checkCancellation()
                guard !settings.excludes(NSWorkspace.shared.frontmostApplication?.bundleIdentifier), NSEvent.mouseLocation == cursor,
                      !settings.hoverRequireOptionKey || NSEvent.modifierFlags.contains(.option) else { return }
                didShow = true
                self.displayedWord = hit.wordScreenRect
                self.onTranslation?(hit.translation)
                self.tooltip.show(hit, in: screen.visibleFrame)
            } catch {
                if !Task.isCancelled { failure(error) }
            }
        }
    }
}
