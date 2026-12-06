import ScreenCaptureKit

public struct SendableCGImage: @unchecked Sendable {
    public let cgImage: CGImage
    public init(_ image: CGImage) { cgImage = image }
}

public protocol ScreenCapturing: Sendable {
    func capture(region: ScreenRegion, excludingWindowIDs: Set<CGWindowID>) async throws -> SendableCGImage
}

public actor ScreenCapturer: ScreenCapturing {
    public init() {}
    public func capture(region: ScreenRegion, excludingWindowIDs: Set<CGWindowID>) async throws -> SendableCGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == region.displayID }) else {
            throw NSError(domain: "Transter.Capture", code: 1, userInfo: [NSLocalizedDescriptionKey: "显示器已断开，请重新选择区域。"])
        }
        let excluded = content.windows.filter {
            excludingWindowIDs.contains($0.windowID) || $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier
        }
        let filter = SCContentFilter(display: display, excludingWindows: excluded)
        let config = SCStreamConfiguration()
        config.sourceRect = region.displayLocalCGRect
        config.width = Int(region.pixelSize.width)
        config.height = Int(region.pixelSize.height)
        config.showsCursor = false
        return SendableCGImage(try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config))
    }
}
