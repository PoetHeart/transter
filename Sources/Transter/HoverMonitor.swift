import AppKit
import TransterCore

@MainActor
final class HoverMonitor {
    let tooltip = HoverTooltipPanel()
    private var globalMonitor: Any?
    private var localMonitor: Any?
    var isMonitoring: Bool { globalMonitor != nil || localMonitor != nil }
    private var pending: DispatchWorkItem?
    private var scheduledAt: CGPoint?
    private var lookupTask: Task<Void, Never>?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var invalidate: (() -> Void)?
    private var displayedWord: CGRect?

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        for (center, token) in observers { center.removeObserver(token) }
        observers.removeAll()
        invalidate?()
        invalidate = nil
        dismiss()
    }

    private func dismiss() {
        pending?.cancel()
        pending = nil
        scheduledAt = nil
        lookupTask?.cancel()
        lookupTask = nil
        if displayedWord != nil {
            displayedWord = nil
            tooltip.hide()
        }
    }

    typealias Lookup = @MainActor (ScreenRegion, CGPoint) async throws -> HoverWordResult?

    func start(settings: AppSettings, invalidate: @escaping @MainActor () -> Void, lookup: @escaping Lookup, failure: @escaping @MainActor (Error) -> Void) {
        self.invalidate = invalidate
        let workspace = NSWorkspace.shared.notificationCenter
        for (center, name) in [(workspace, NSWorkspace.didActivateApplicationNotification),
                               (workspace, NSWorkspace.activeSpaceDidChangeNotification),
                               (NotificationCenter.default, NSApplication.didResignActiveNotification)] {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.dismiss()
                    self?.invalidate?()
                }
            }
            observers.append((center, token))
        }
        var optionPressed = NSEvent.modifierFlags.contains(.option)
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .leftMouseDragged, .rightMouseDown, .otherMouseDown, .scrollWheel, .flagsChanged]
        let handle: @MainActor (NSEvent) -> Void = { [weak self] event in
            if event.type == .flagsChanged {
                let pressed = event.modifierFlags.contains(.option)
                guard settings.hoverRequireOptionKey, pressed != optionPressed else { return }
                optionPressed = pressed
                self?.schedule(settings: settings, lookup: lookup, failure: failure)
            } else if event.type == .mouseMoved {
                self?.schedule(settings: settings, lookup: lookup, failure: failure)
            } else {
                self?.dismiss()
                invalidate()
            }
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: handle)
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { event in
            handle(event)
            return event
        }
    }

    private func schedule(settings: AppSettings, lookup: @escaping Lookup, failure: @escaping @MainActor (Error) -> Void) {
        let cursor = NSEvent.mouseLocation
        guard !settings.hoverRequireOptionKey || NSEvent.modifierFlags.contains(.option) else {
            dismiss()
            return
        }
        if displayedWord?.contains(cursor) == true { return }
        if let scheduledAt, hypot(cursor.x - scheduledAt.x, cursor.y - scheduledAt.y) < 3 { return }
        dismiss()
        scheduledAt = cursor
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.scheduledAt = nil
            self.pending = nil
            let cursor = NSEvent.mouseLocation
            self.lookupTask = Task { @MainActor in
                do {
                    guard !settings.excludes(NSWorkspace.shared.frontmostApplication?.bundleIdentifier), NSEvent.mouseLocation == cursor, NSEvent.pressedMouseButtons == 0,
                          let screen = NSScreen.screens.first(where: { $0.frame.contains(cursor) }),
                          let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                          let area = CoordinateConverter.hoverRegion(cursor: cursor, screen: screen.frame,
                                                                    displayID: id, scale: screen.backingScaleFactor),
                          let hit = try await lookup(area.region, area.cursorInRegion) else { return }
                    try Task.checkCancellation()
                    guard !settings.excludes(NSWorkspace.shared.frontmostApplication?.bundleIdentifier), NSEvent.mouseLocation == cursor,
                          !settings.hoverRequireOptionKey || NSEvent.modifierFlags.contains(.option) else { return }
                    self.displayedWord = hit.wordScreenRect
                    self.tooltip.show(hit, in: screen.visibleFrame)
                } catch {
                    if !Task.isCancelled { failure(error) }
                }
            }
        }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + settings.hoverDelay, execute: item)
    }
}
