public enum PowerPolicy {
    public static func effectiveInterval(base: Double, lowPower: Bool) -> Double {
        lowPower ? min(2.5, max(1, base * 1.5)) : base
    }
}

/// Display sleep, system sleep and session inactivity can overlap. Only the
/// first notification captures intent, and only the last matching wake restores it.
public struct SleepSuspendState {
    public enum Reason: Hashable { case display, system, session, lock }
    public struct Activity {
        public let region: ScreenRegion?
        public let subtitles: Bool
        public init(region: ScreenRegion?, subtitles: Bool) {
            self.region = region
            self.subtitles = subtitles
        }
    }
    private var reasons: Set<Reason> = []
    private var saved: Activity?
    public var isSuspended: Bool { !reasons.isEmpty }
    public init() {}
    public mutating func suspend(_ reason: Reason, activity: Activity) -> Bool {
        let first = reasons.isEmpty
        reasons.insert(reason)
        if first { saved = activity }
        return first
    }
    public mutating func resume(_ reason: Reason) -> Activity? {
        guard reasons.remove(reason) != nil, reasons.isEmpty else { return nil }
        defer { saved = nil }
        return saved
    }
}
