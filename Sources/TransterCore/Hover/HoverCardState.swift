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
