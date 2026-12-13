import Foundation

public enum HoverCardStage: Sendable {
    case compact, expanded, pinned
}

/// A Shift chord used for typing or an existing shortcut must never pin a card.
/// Only compare aggregate key-down counts. No keyboard contents are observed.
package struct ShiftTap {
    private var began: (time: TimeInterval, keyDowns: UInt32)?
    package init() {}

    package mutating func update(pressed: Bool, eligible: Bool, time: TimeInterval, keyDowns: UInt32) -> Bool {
        guard eligible else { began = nil; return false }
        if pressed {
            began = (time, keyDowns)
            return false
        }
        defer { began = nil }
        guard let began, time >= began.time else { return false }
        return time - began.time <= 0.35 && began.keyDowns == keyDowns
    }
}

/// One waiter follows the latest meaningful movement throughout a mouse burst.
package struct HoverDwell {
    package enum Action { case ignore, extend, start }
    private var anchor: CGPoint?
    package private(set) var deadline: ContinuousClock.Instant?
    package init() {}

    package mutating func move(to point: CGPoint, now: ContinuousClock.Instant, delay: Duration, force: Bool) -> Action {
        if !force, let anchor, hypot(point.x - anchor.x, point.y - anchor.y) < 3 { return .ignore }
        let action: Action = deadline == nil ? .start : .extend
        anchor = point
        deadline = now.advanced(by: delay)
        return action
    }
}
