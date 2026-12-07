import ScreenCaptureKit

public struct SendableCGImage: @unchecked Sendable {
    public let cgImage: CGImage
    let frameSequence: UInt64?
    public init(_ image: CGImage) { self.init(image, frameSequence: nil) }
    init(_ image: CGImage, frameSequence: UInt64?) {
        cgImage = image
        self.frameSequence = frameSequence
    }
}

public protocol ScreenCapturing: Sendable {
    func capture(region: ScreenRegion, excludingWindowIDs: Set<CGWindowID>) async throws -> SendableCGImage
}

public actor ScreenCapturer: ScreenCapturing {
    private struct FilterKey: Hashable {
        let display: CGDirectDisplayID
        let excluded: Set<CGWindowID>
    }
    private var filters: [FilterKey: (filter: SCContentFilter, expires: ContinuousClock.Instant)] = [:]

    public init() {}
    public func capture(region: ScreenRegion, excludingWindowIDs: Set<CGWindowID>) async throws -> SendableCGImage {
        let key = FilterKey(display: region.displayID, excluded: excludingWindowIDs)
        func screenshot() async throws -> SendableCGImage {
            try Task.checkCancellation()
            do {
                let filter = try await filter(display: region.displayID, excluding: excludingWindowIDs)
                let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: Self.configuration(region))
                return SendableCGImage(image)
            } catch {
                filters.removeValue(forKey: key)
                throw error
            }
        }
        do { return try await screenshot() }
        catch { return try await screenshot() }
    }

    private var streams: [UUID: SCStream] = [:]

    func startStream(region: ScreenRegion, excluding ids: Set<CGWindowID>, interval: Double, output: RegionFrames) async throws -> UUID {
        let filter = try await filter(display: region.displayID, excluding: ids)
        let config = Self.configuration(region)
        config.queueDepth = 1
        config.minimumFrameInterval = CMTime(seconds: interval, preferredTimescale: 600)
        try Task.checkCancellation()
        let stream = SCStream(filter: filter, configuration: config, delegate: output)
        try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: DispatchQueue(label: "Transter.region.frames"))
        try await stream.startCapture()
        let token = UUID()
        streams[token] = stream
        return token
    }

    func stopStream(_ token: UUID) async {
        let stream = streams.removeValue(forKey: token)
        try? await stream?.stopCapture()
    }

    private func filter(display id: CGDirectDisplayID, excluding ids: Set<CGWindowID>) async throws -> SCContentFilter {
        let key = FilterKey(display: id, excluded: ids)
        if let entry = filters[key], entry.expires > .now { return entry.filter }
        filters = filters.filter { $0.value.expires > .now }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let display = content.displays.first(where: { $0.displayID == id }) else {
            throw NSError(domain: "Transter.Capture", code: 1, userInfo: [NSLocalizedDescriptionKey: "显示器已断开，请重新选择区域。"])
        }
        let pid = ProcessInfo.processInfo.processIdentifier
        let requested = content.windows.filter { ids.contains($0.windowID) }
        let filter: SCContentFilter
        if let app = content.applications.first(where: { $0.processID == pid }),
           requested.allSatisfy({ $0.owningApplication?.processID == pid }) {
            // A persistent stream must also exclude our tooltip when it first becomes visible.
            filter = SCContentFilter(display: display, excludingApplications: [app], exceptingWindows: [])
        } else {
            let excluded = content.windows.filter { ids.contains($0.windowID) || $0.owningApplication?.processID == pid }
            filter = SCContentFilter(display: display, excludingWindows: excluded)
        }
        filters[key] = (filter, .now.advanced(by: .seconds(8)))
        return filter
    }

    static func configuration(_ region: ScreenRegion) -> SCStreamConfiguration {
        let config = SCStreamConfiguration()
        config.sourceRect = region.displayLocalCGRect
        config.width = Int(region.pixelSize.width)
        config.height = Int(region.pixelSize.height)
        config.showsCursor = false
        return config
    }
}
