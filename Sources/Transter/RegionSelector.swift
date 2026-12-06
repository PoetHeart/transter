import AppKit
import TransterCore

@MainActor
final class RegionSelector {
    private var windows: [NSWindow] = []
    private var previousApp: NSRunningApplication?
    func cancel() {
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        previousApp?.activate(options: [])
        previousApp = nil
    }
    func begin(completion: @escaping (ScreenRegion?) -> Void) {
        cancel()
        previousApp = NSWorkspace.shared.frontmostApplication
        NSApp.activate(ignoringOtherApps: true)
        for screen in NSScreen.screens {
            let panel = SelectionWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            panel.setFrame(screen.frame, display: false)
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.isOpaque = false
            panel.backgroundColor = .clear
            let view = SelectionView()
            view.finish = { [weak self] rect in
                let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32
                let region = rect.flatMap { r in id.flatMap {
                    CoordinateConverter.region(selection: r, screen: screen.frame, displayID: $0, scale: screen.backingScaleFactor)
                } }
                self?.cancel()
                completion(region)
            }
            panel.contentView = view
            panel.makeFirstResponder(view)
            panel.makeKeyAndOrderFront(nil)
            windows.append(panel)
        }
    }
}
private final class SelectionWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}
private final class SelectionView: NSView {
    var finish: ((CGRect?) -> Void)?
    private var start: CGPoint?
    private var rect = CGRect.zero
    override var acceptsFirstResponder: Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func mouseDown(with event: NSEvent) { start = convert(event.locationInWindow, from: nil) }
    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let end = convert(event.locationInWindow, from: nil)
        rect = CGRect(x: start.x, y: start.y, width: end.x - start.x, height: end.y - start.y).standardized.intersection(bounds)
        needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        mouseDragged(with: event)
        finish?(window?.convertToScreen(convert(rect, to: nil)))
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { finish?(nil) } else { super.keyDown(with: event) }
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.32).setFill()
        bounds.fill()
        guard !rect.isEmpty else { return }
        NSColor.selectedControlColor.withAlphaComponent(0.4).setFill()
        rect.fill()
        NSColor.white.setStroke()
        NSBezierPath(rect: rect).stroke()
        let label = "\(Int(rect.width)) × \(Int(rect.height)) pt"
        (label as NSString).draw(at: rect.origin, withAttributes: [.foregroundColor: NSColor.white])
    }
}
