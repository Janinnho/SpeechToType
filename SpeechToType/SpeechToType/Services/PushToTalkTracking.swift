//
//  PushToTalkTracking.swift
//  SpeechToType
//
//  Pure hold-to-talk decisions. The event tap and a key-state poll both use these
//  types, so a key-up that never arrives (the tap was disabled, or flagsChanged was
//  dropped) still ends the hold, and a release that is processed before the queued
//  press cannot leave recording running.
//

import CoreGraphics
import Carbon.HIToolbox

/// Why macOS suspended the session event tap. The callback is then invoked with
/// this type instead of a key event, and the tap stays dead until it is re-enabled.
nonisolated enum EventTapSuspension: Equatable {
    case timeout
    case userInput

    static func from(eventType: CGEventType) -> EventTapSuspension? {
        switch eventType {
        case .tapDisabledByTimeout:
            return .timeout
        case .tapDisabledByUserInput:
            return .userInput
        default:
            return nil
        }
    }
}

/// Modifier bits that matter for shortcut matching. Side-independent: right and
/// left share one flag, which is why a physical key poll is the fallback.
nonisolated struct ShortcutModifiers: Equatable {
    var command = false
    var control = false
    var option = false
    var shift = false

    var hasAny: Bool { command || control || option || shift }

    func matches(_ other: ShortcutModifiers) -> Bool {
        command == other.command && control == other.control && option == other.option && shift == other.shift
    }
}

/// Press / release state for one hold-to-talk shortcut.
nonisolated struct PushToTalkTracker: Equatable {
    enum EventKind: Equatable {
        case keyDown
        case keyUp
        case flagsChanged
    }

    enum Change: Equatable {
        case none
        case began
        case ended
    }

    private(set) var isDown = false
    private var armed = false

    mutating func reset() {
        isDown = false
        armed = false
    }

    mutating func handle(
        kind: EventKind,
        keyCode: Int,
        flags: ShortcutModifiers,
        shortcutKeyCode: Int,
        shortcutIsModifierOnly: Bool,
        modifiersMatch: Bool
    ) -> Change {
        if shortcutIsModifierOnly {
            guard kind == .flagsChanged else { return .none }
            return handleModifier(keyCode: keyCode, flags: flags, shortcutKeyCode: shortcutKeyCode)
        }

        if kind == .keyDown && keyCode == shortcutKeyCode && modifiersMatch && !isDown {
            isDown = true
            armed = true
            return .began
        }
        if kind == .keyUp && keyCode == shortcutKeyCode && isDown && armed {
            isDown = false
            armed = false
            return .ended
        }
        return .none
    }

    private mutating func handleModifier(keyCode: Int, flags: ShortcutModifiers, shortcutKeyCode: Int) -> Change {
        let rightOption = shortcutKeyCode == Int(kVK_RightOption)
        let leftOption = shortcutKeyCode == Int(kVK_Option)
        if rightOption || leftOption {
            let pressed = keyCode == shortcutKeyCode && flags.option && !flags.command && !flags.control && !flags.shift
            if pressed && !isDown {
                isDown = true
                armed = true
                return .began
            }
            // Option's flag clears when the last option key goes up. The keyCode on that
            // event is not always Right Option (it can be 0, or Left Option), so the
            // release does not require a matching keyCode.
            if !flags.option && isDown && armed {
                isDown = false
                armed = false
                return .ended
            }
            return .none
        }

        guard let active = modifierFlag(for: shortcutKeyCode, flags: flags) else { return .none }
        let rightSide = shortcutKeyCode == Int(kVK_RightControl) || shortcutKeyCode == Int(kVK_RightShift) || shortcutKeyCode == Int(kVK_RightCommand)
        let pressed = rightSide ? (keyCode == shortcutKeyCode && active) : active
        if pressed && !isDown {
            isDown = true
            armed = true
            return .began
        }
        if !active && isDown && armed {
            isDown = false
            armed = false
            return .ended
        }
        return .none
    }

    private func modifierFlag(for keyCode: Int, flags: ShortcutModifiers) -> Bool? {
        switch keyCode {
        case Int(kVK_RightControl), Int(kVK_Control):
            return flags.control
        case Int(kVK_RightShift), Int(kVK_Shift):
            return flags.shift
        case Int(kVK_RightCommand), Int(kVK_Command):
            return flags.command
        default:
            return nil
        }
    }
}

/// Pairs a queued press with its release. `end` may run before `confirmBegin`
/// when the key-up was handled before the press block reached the main queue;
/// `confirmBegin` then refuses to start, so recording cannot stick on.
nonisolated struct HoldSession: Equatable {
    private(set) var latestID = 0
    private var endedID = 0
    private(set) var recording = false

    mutating func begin() -> Int {
        latestID += 1
        return latestID
    }

    /// `true` when this press should start a recording.
    mutating func confirmBegin(_ id: Int) -> Bool {
        guard id > endedID, !recording else { return false }
        recording = true
        return true
    }

    /// `true` when a recording started by this hold needs to be stopped.
    @discardableResult
    mutating func end(_ id: Int) -> Bool {
        endedID = max(endedID, id)
        guard recording else { return false }
        recording = false
        return true
    }
}

/// While a hold is active, the actual key is polled. One empty reading is not
/// enough (the HID state can lag the event); the second one ends the hold.
nonisolated struct HoldReleaseWatch: Equatable {
    static let pollsRequired = 2
    private(set) var missedPolls = 0

    mutating func reset() {
        missedPolls = 0
    }

    mutating func observe(holdActive: Bool, continuous: Bool, physicallyHeld: Bool) -> Bool {
        guard holdActive, !continuous else {
            missedPolls = 0
            return false
        }
        if physicallyHeld {
            missedPolls = 0
            return false
        }
        missedPolls += 1
        if missedPolls >= Self.pollsRequired {
            missedPolls = 0
            return true
        }
        return false
    }
}
