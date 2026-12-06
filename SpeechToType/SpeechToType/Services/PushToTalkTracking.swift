//
//  PushToTalkTracking.swift
//  SpeechToType
//
//  Pure hold-to-talk decisions. A key-up lost while the event tap is suspended can
//  still end the hold, but only after the tap was actually disabled and only when
//  the hardware flags say the key is up. A release processed before the queued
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

/// Device-dependent modifier bits (`NX_DEVICE*KEYMASK` in IOLLEvent.h). They sit in
/// the low 16 bits of `CGEventFlags`. `CGEventSource.keyState` for a modifier keycode
/// is not usable here: the right-hand key often reads as up, and the left-hand keycode
/// can read as down while only the right key is held. These bits name the actual side.
nonisolated struct DeviceModifierBits: OptionSet {
    var rawValue: UInt64

    static let leftControl = DeviceModifierBits(rawValue: 0x0000_0001)
    static let leftShift = DeviceModifierBits(rawValue: 0x0000_0002)
    static let rightShift = DeviceModifierBits(rawValue: 0x0000_0004)
    static let leftCommand = DeviceModifierBits(rawValue: 0x0000_0008)
    static let rightCommand = DeviceModifierBits(rawValue: 0x0000_0010)
    static let leftOption = DeviceModifierBits(rawValue: 0x0000_0020)
    static let rightOption = DeviceModifierBits(rawValue: 0x0000_0040)
    static let rightControl = DeviceModifierBits(rawValue: 0x0000_2000)
}

/// What a physical-key snapshot says. `.uncertain` must be treated as still held:
/// a watchdog that ends on it cuts off a key the user has not released.
nonisolated enum HoldKeyVerdict: Equatable {
    case held
    case released
    case uncertain
}

/// Interprets one snapshot of the hardware modifier flags and, for a normal key,
/// `CGEventSource.keyState`. Modifier-only shortcuts ignore `keyIsDown`.
nonisolated enum PhysicalHold {
    static func verdict(
        keyCode: Int,
        isModifierOnly: Bool,
        flagsRaw: UInt64,
        keyIsDown: Bool?
    ) -> HoldKeyVerdict {
        if isModifierOnly {
            return modifierVerdict(keyCode: keyCode, flagsRaw: flagsRaw)
        }
        guard let keyIsDown else { return .uncertain }
        return keyIsDown ? .held : .released
    }

    private static func modifierVerdict(keyCode: Int, flagsRaw: UInt64) -> HoldKeyVerdict {
        let device = DeviceModifierBits(rawValue: flagsRaw)
        switch keyCode {
        case Int(kVK_RightOption):
            return side(
                deviceOn: device.contains(.rightOption),
                otherSideOn: device.contains(.leftOption),
                genericOn: flagsRaw & CGEventFlags.maskAlternate.rawValue != 0
            )
        case Int(kVK_Option):
            return side(
                deviceOn: device.contains(.leftOption),
                otherSideOn: device.contains(.rightOption),
                genericOn: flagsRaw & CGEventFlags.maskAlternate.rawValue != 0
            )
        case Int(kVK_RightControl):
            return side(
                deviceOn: device.contains(.rightControl),
                otherSideOn: device.contains(.leftControl),
                genericOn: flagsRaw & CGEventFlags.maskControl.rawValue != 0
            )
        case Int(kVK_Control):
            return side(
                deviceOn: device.contains(.leftControl),
                otherSideOn: device.contains(.rightControl),
                genericOn: flagsRaw & CGEventFlags.maskControl.rawValue != 0
            )
        case Int(kVK_RightShift):
            return side(
                deviceOn: device.contains(.rightShift),
                otherSideOn: device.contains(.leftShift),
                genericOn: flagsRaw & CGEventFlags.maskShift.rawValue != 0
            )
        case Int(kVK_Shift):
            return side(
                deviceOn: device.contains(.leftShift),
                otherSideOn: device.contains(.rightShift),
                genericOn: flagsRaw & CGEventFlags.maskShift.rawValue != 0
            )
        case Int(kVK_RightCommand):
            return side(
                deviceOn: device.contains(.rightCommand),
                otherSideOn: device.contains(.leftCommand),
                genericOn: flagsRaw & CGEventFlags.maskCommand.rawValue != 0
            )
        case Int(kVK_Command):
            return side(
                deviceOn: device.contains(.leftCommand),
                otherSideOn: device.contains(.rightCommand),
                genericOn: flagsRaw & CGEventFlags.maskCommand.rawValue != 0
            )
        default:
            return .uncertain
        }
    }

    /// The side bit wins. The opposite side's bit means this side is up. A generic
    /// flag with no device bits at all is not proof either way (some flag sources
    /// drop the device bits), so the hold stays up.
    private static func side(deviceOn: Bool, otherSideOn: Bool, genericOn: Bool) -> HoldKeyVerdict {
        if deviceOn { return .held }
        if otherSideOn { return .released }
        if genericOn { return .uncertain }
        return .released
    }
}

/// Ends a hold only after the event tap was suspended and two snapshots in a row
/// say the key is definitely up. A poll during normal operation never ends a hold,
/// and `.uncertain` never counts as a release. That is what kept a held Right Option
/// from being cut off when `keyState` reported it up.
nonisolated struct HoldWatch: Equatable {
    static let pollsRequired = 2
    private(set) var isRecoveringTap = false
    private var releasedPolls = 0

    mutating func reset() {
        isRecoveringTap = false
        releasedPolls = 0
    }

    mutating func noteTapSuspended() {
        isRecoveringTap = true
    }

    /// A real key event arrived, so the tap is delivering again and will report the release.
    mutating func noteShortcutStillHeld() {
        isRecoveringTap = false
        releasedPolls = 0
    }

    mutating func observe(_ reading: HoldKeyVerdict) -> Bool {
        guard isRecoveringTap else {
            releasedPolls = 0
            return false
        }
        switch reading {
        case .held, .uncertain:
            releasedPolls = 0
            return false
        case .released:
            releasedPolls += 1
            if releasedPolls >= Self.pollsRequired {
                releasedPolls = 0
                return true
            }
            return false
        }
    }
}

/// Whether a finished hold is worth sending to the transcription API.
/// `fileDuration` starts only once `AVAudioRecorder.record()` returns, so a hold
/// the user kept for a second can still produce a short file when the device was slow.
nonisolated enum BatchRecordingDecision: Equatable {
    case transcribe
    case tooShort
    case noFile

    static let minimumDuration: TimeInterval = 0.5

    static func decide(fileAvailable: Bool, fileDuration: TimeInterval, holdDuration: TimeInterval) -> BatchRecordingDecision {
        guard fileAvailable else { return .noFile }
        if max(fileDuration, holdDuration) >= minimumDuration { return .transcribe }
        return .tooShort
    }
}
