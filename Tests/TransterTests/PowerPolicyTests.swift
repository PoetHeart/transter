import CoreGraphics
import Testing
import TransterCore

@Test func lowPowerIntervalClampsWithoutChangingBase() {
    for (base, expected) in [(0.3, 1.0), (1.2, 1.8), (2.0, 2.5)] {
        #expect(abs(PowerPolicy.effectiveInterval(base: base, lowPower: true) - expected) < 0.00001)
        #expect(PowerPolicy.effectiveInterval(base: base, lowPower: false) == base)
    }
}

@Test func overlappingSleepReasonsRestoreOriginalActivityOnce() throws {
    let rect = CGRect(x: 0, y: 0, width: 80, height: 60)
    let region = try #require(CoordinateConverter.region(selection: rect, screen: rect, displayID: 1, scale: 1))
    let idle = SleepSuspendState.Activity(region: nil, subtitles: false)
    var state = SleepSuspendState()
    let first = state.suspend(.display, activity: .init(region: region, subtitles: true))
    #expect(first)
    for reason: SleepSuspendState.Reason in [.display, .lock, .system, .session] {
        let repeatSuspend = state.suspend(reason, activity: idle)
        #expect(!repeatSuspend)
    }
    for reason: SleepSuspendState.Reason in [.system, .display, .display, .session] {
        let early = state.resume(reason)
        #expect(early == nil && state.isSuspended)
    }
    let restoredActivity = state.resume(.lock)
    let restored = try #require(restoredActivity)
    #expect(restored.region == region && restored.subtitles && !state.isSuspended)
    let duplicate = state.resume(.lock)
    #expect(duplicate == nil)
    _ = state.suspend(.system, activity: idle)
    let nextActivity = state.resume(.system)
    let next = try #require(nextActivity)
    #expect(next.region == nil && !next.subtitles)
}
