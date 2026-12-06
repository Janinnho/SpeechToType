//
//  HotkeyManager.swift
//  SpeechToType
//
//  Created on 18.01.26.
//

import Foundation
import Carbon.HIToolbox
import Cocoa
import Combine
import SwiftUI

/// What started a recording — decides where its text goes
nonisolated enum RecordingSource {
    /// Keyboard shortcut or the menu bar
    case shortcut
    /// Record button on the start page (see `AppSettings.buttonDictationTarget`)
    case button
}

class HotkeyManager: ObservableObject {
    static let shared = HotkeyManager()

    @Published var isListening = false
    @Published var isRecording = false
    @Published var isContinuousMode = false  // Double-tap toggle mode - stays recording until double-tap again
    @Published var statusMessage = String(localized: "ready")
    @Published var lastError: String?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    // State tracking for direct dictation (hold key)
    private var isDirectDictationKeyDown = false

    // State tracking for continuous recording (double-tap)
    private var lastContinuousTapTime: Date?
    private var continuousTapCount = 0
    private let doubleTapInterval: TimeInterval = 0.3  // 300ms for double-tap detection

    // State tracking for modifier keys
    private var isRightOptionDown = false
    private var isRightControlDown = false

    /// Hold-to-talk edge detection, shared by the tap and the key-state poll.
    private var pushToTalk = PushToTalkTracker()
    /// Orders a press and its release so a release handled first cannot be undone
    /// by the press block that was already queued.
    private var holdSession = HoldSession()
    /// Polls the physical key only after the event tap was suspended. A reading
    /// taken while the tap is healthy never ends a hold.
    private var holdWatch = HoldWatch()
    private var keyStateWatchdog: Timer?
    /// Wall-clock length of the hold that just ended. The audio file's own clock
    /// starts later, after `record()` returns.
    private(set) var lastHoldDuration: TimeInterval = 0

    /// What started the current (or last) recording
    private(set) var recordingSource: RecordingSource = .shortcut
    /// Start of the current recording (nil while idle). Elapsed-time displays use this because
    /// `AudioRecorder` does not run in live mode.
    @Published private(set) var recordingStartedAt: Date?

    var onRecordingStarted: (() -> Void)?
    var onRecordingStopped: (() -> Void)?
    var onRewriteTriggered: (() -> Void)?

    private init() {}
    
    func startListening() {
        guard !isListening else { return }
        
        // Request accessibility permission
        let options = [kAXTrustedCheckOptionPrompt.takeRetainedValue() as String: true] as CFDictionary
        let accessEnabled = AXIsProcessTrustedWithOptions(options)
        
        if !accessEnabled {
            statusMessage = String(localized: "accessibilityRequired")
            return
        }
        
        setupEventTap()
    }
    
    func stopListening() {
        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            if let runLoopSource = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
            }
            self.eventTap = nil
            self.runLoopSource = nil
        }
        keyStateWatchdog?.invalidate()
        keyStateWatchdog = nil
        isListening = false
        statusMessage = String(localized: "stopped")
    }
    
    private func setupEventTap() {
        let eventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        
        let callback: CGEventTapCallBack = { proxy, type, event, refcon in
            guard let refcon = refcon else { return Unmanaged.passRetained(event) }
            let manager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
            return manager.handleEvent(proxy: proxy, type: type, event: event)
        }
        
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            statusMessage = String(localized: "eventTapFailed")
            return
        }
        
        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        startKeyStateWatchdog()

        isListening = true
        statusMessage = String(localized: "readyHoldToRecord")
    }

    /// macOS disables a session tap when the callback or the run loop stalls
    /// (`tapDisabledByTimeout`) and when secure input cancels it
    /// (`tapDisabledByUserInput`). The key-up that landed in that window is gone,
    /// so the tap has to be turned back on and the hold checked against the real key.
    private func reenableEventTap() {
        guard let eventTap else { return }
        CGEvent.tapEnable(tap: eventTap, enable: true)
    }

    private func startKeyStateWatchdog() {
        keyStateWatchdog?.invalidate()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.pollHeldKey()
        }
        RunLoop.main.add(timer, forMode: .common)
        keyStateWatchdog = timer
    }

    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // A suspension event carries no key. Reading it, or failing to re-enable,
        // is how a released hotkey used to leave recording running forever.
        if EventTapSuspension.from(eventType: type) != nil {
            reenableEventTap()
            reconcileHoldAfterTapSuspension()
            return nil
        }

        let settings = AppSettings.shared
        let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags

        // Handle text rewrite shortcut (key combination)
        if settings.textRewriteEnabled {
            let rewriteShortcut = settings.rewriteShortcut
            if let consumed = handleRewriteShortcut(type: type, keyCode: keyCode, flags: flags, shortcut: rewriteShortcut) {
                return consumed
            }
        }

        // Handle direct dictation shortcut (hold key)
        let directShortcut = settings.directDictationShortcut
        if let consumed = handleDirectDictationShortcut(type: type, keyCode: keyCode, flags: flags, shortcut: directShortcut) {
            return consumed
        }

        // Handle continuous recording shortcut (double-tap)
        let continuousShortcut = settings.continuousRecordingShortcut
        if let consumed = handleContinuousRecordingShortcut(type: type, keyCode: keyCode, flags: flags, shortcut: continuousShortcut) {
            return consumed
        }

        // Legacy support: Check if Control key is used as hotkey (backward compatibility)
        if settings.useControlKey && type == .flagsChanged {
            let controlPressed = flags.contains(.maskControl)

            if controlPressed && !isDirectDictationKeyDown {
                queueHoldBegin()
            } else if !controlPressed && isDirectDictationKeyDown {
                queueHoldEnd()
            }
        }

        return Unmanaged.passRetained(event)
    }

    // MARK: - Rewrite Shortcut Handler

    private func handleRewriteShortcut(type: CGEventType, keyCode: Int, flags: CGEventFlags, shortcut: ShortcutConfig) -> Unmanaged<CGEvent>? {
        guard type == .keyDown else { return nil }

        let expectedModifiers = CGEventFlags(rawValue: UInt64(shortcut.modifiers))

        // Check if the pressed key matches the rewrite shortcut
        if keyCode == shortcut.keyCode && matchesModifiers(flags, expected: expectedModifiers) {
            // Accessibility lookups and the clipboard fallback sleep. Doing that on the
            // main thread stalls the run loop long enough for macOS to disable the tap.
            DispatchQueue.global(qos: .userInitiated).async {
                self.triggerRewrite()
            }
            return nil // Consume the event
        }

        return nil
    }

    // MARK: - Direct Dictation Shortcut Handler (Hold Key)

    private func handleDirectDictationShortcut(type: CGEventType, keyCode: Int, flags: CGEventFlags, shortcut: ShortcutConfig) -> Unmanaged<CGEvent>? {
        let kind: PushToTalkTracker.EventKind
        switch type {
        case .keyDown: kind = .keyDown
        case .keyUp: kind = .keyUp
        case .flagsChanged: kind = .flagsChanged
        default: return nil
        }

        let actual = ShortcutModifiers(
            command: flags.contains(.maskCommand),
            control: flags.contains(.maskControl),
            option: flags.contains(.maskAlternate),
            shift: flags.contains(.maskShift)
        )
        let expectedFlags = CGEventFlags(rawValue: UInt64(shortcut.modifiers))
        let expected = ShortcutModifiers(
            command: expectedFlags.contains(.maskCommand),
            control: expectedFlags.contains(.maskControl),
            option: expectedFlags.contains(.maskAlternate),
            shift: expectedFlags.contains(.maskShift)
        )

        switch pushToTalk.handle(
            kind: kind,
            keyCode: keyCode,
            flags: actual,
            shortcutKeyCode: shortcut.keyCode,
            shortcutIsModifierOnly: shortcut.isModifierOnly,
            modifiersMatch: actual.matches(expected)
        ) {
        case .began:
            isRightOptionDown = shortcut.keyCode == kVK_RightOption || shortcut.keyCode == kVK_Option
            isRightControlDown = shortcut.keyCode == kVK_RightControl || shortcut.keyCode == kVK_Control
            // The tap delivered this press, so it will also deliver the release.
            holdWatch.noteShortcutStillHeld()
            queueHoldBegin()
        case .ended:
            queueHoldEnd()
        case .none:
            // Only an event that still shows this shortcut down proves the tap will
            // deliver the release. An unrelated key must not cancel recovery, or a
            // key-up lost while the tap was dead would leave recording running.
            if pushToTalk.isDown && Self.eventShowsShortcutHeld(shortcut, keyCode: keyCode, kind: kind, flags: actual) {
                holdWatch.noteShortcutStillHeld()
            }
        }
        return nil
    }

    // MARK: - Continuous Recording Shortcut Handler (Double-Tap)

    private func handleContinuousRecordingShortcut(type: CGEventType, keyCode: Int, flags: CGEventFlags, shortcut: ShortcutConfig) -> Unmanaged<CGEvent>? {
        // For modifier-only shortcuts (double-tap Right Option)
        if shortcut.isModifierOnly && type == .flagsChanged {
            let isRightOptionKey = shortcut.keyCode == kVK_RightOption
            let isOptionKey = shortcut.keyCode == kVK_Option

            if isRightOptionKey || isOptionKey {
                // Detect key release (transition from pressed to not pressed)
                if keyCode == kVK_RightOption && !flags.contains(.maskAlternate) {
                    checkDoubleTapForContinuous()
                }
            }
        }

        // For key combination shortcuts (like Cmd+D double-tap)
        if !shortcut.isModifierOnly && type == .keyUp {
            let expectedModifiers = CGEventFlags(rawValue: UInt64(shortcut.modifiers))
            if keyCode == shortcut.keyCode && matchesModifiers(flags, expected: expectedModifiers) {
                checkDoubleTapForContinuous()
            }
        }

        return nil
    }

    private func checkDoubleTapForContinuous() {
        let now = Date()

        if let lastTap = lastContinuousTapTime, now.timeIntervalSince(lastTap) < doubleTapInterval {
            // Double-tap detected!
            continuousTapCount = 0
            lastContinuousTapTime = nil

            DispatchQueue.main.async {
                if self.isContinuousMode && self.isRecording {
                    // Already in continuous mode - stop recording
                    self.isContinuousMode = false
                    self.stopRecording()
                } else if !self.isRecording {
                    // Start continuous recording mode
                    self.isContinuousMode = true
                    self.startRecording()
                }
            }
        } else {
            // First tap, wait for potential second tap
            lastContinuousTapTime = now
            continuousTapCount = 1
        }
    }

    private func matchesModifiers(_ actual: CGEventFlags, expected: CGEventFlags) -> Bool {
        // Check if the required modifiers are pressed
        let relevantMasks: [CGEventFlags] = [.maskCommand, .maskControl, .maskAlternate, .maskShift]

        for mask in relevantMasks {
            let expectedHas = expected.contains(mask)
            let actualHas = actual.contains(mask)
            if expectedHas != actualHas {
                return false
            }
        }
        return true
    }

    private func triggerRewrite() {
        // Runs off the main thread: the accessibility query and the clipboard fallback
        // both block, and a blocked main thread is what makes macOS disable the event tap.
        let selectedText = TextInputService.shared.getSelectedTextWithRetry(maxAttempts: 3, delayBetweenAttempts: 0.05)
        let trimmed = selectedText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        DispatchQueue.main.async {
            if !trimmed.isEmpty, let selectedText {
                TextRewriteWindowController.shared.show(with: selectedText)
                self.onRewriteTriggered?()
            } else {
                TextRewriteWindowController.shared.showNoTextSelectedAlert()
            }
        }
    }

    // MARK: - Direct Dictation Handlers (Hold to Record)

    private func queueHoldBegin() {
        holdWatch.reset()
        let id = holdSession.begin()
        isDirectDictationKeyDown = true
        DispatchQueue.main.async { [weak self] in
            self?.confirmHold(id)
        }
    }

    private func queueHoldEnd() {
        holdWatch.reset()
        isDirectDictationKeyDown = false
        isRightOptionDown = false
        isRightControlDown = false
        let id = holdSession.latestID
        DispatchQueue.main.async { [weak self] in
            self?.finishHold(id)
        }
    }

    private func confirmHold(_ id: Int) {
        // Continuous mode owns the recording; a hold press must not start a second one
        // and must not arm a release that would stop the continuous session.
        guard !isContinuousMode else { return }
        guard holdSession.confirmBegin(id) else { return }
        if !isRecording {
            startRecording()
        }
    }

    private func finishHold(_ id: Int) {
        guard holdSession.end(id) else { return }
        guard !isContinuousMode else { return }
        if isRecording {
            stopRecording()
        }
    }

    /// The tap was dead, so the key-up for this hold may never arrive. Do not end
    /// the hold from this callback: one `keyState` reading is what used to stop a
    /// Right Option hold that was still down. Recovery polling decides, and only
    /// when the hardware flags say the key is definitely up.
    private func reconcileHoldAfterTapSuspension() {
        holdWatch.noteTapSuspended()
        guard isDirectDictationKeyDown || holdSession.recording else { return }
        guard !isContinuousMode else { return }
        considerPhysicalRelease()
    }

    /// Fallback for a key-up the tap never saw. Idle unless the tap is in recovery,
    /// so a misread during a normal hold cannot stop recording.
    private func pollHeldKey() {
        let holdActive = isDirectDictationKeyDown || holdSession.recording
        guard holdActive, !isContinuousMode, holdWatch.isRecoveringTap else {
            if !holdActive || isContinuousMode {
                holdWatch.reset()
            }
            return
        }
        considerPhysicalRelease()
    }

    private func considerPhysicalRelease() {
        let reading = Self.physicalReading(AppSettings.shared.directDictationShortcut)
        guard holdWatch.observe(reading) else { return }
        pushToTalk.reset()
        queueHoldEnd()
    }

    /// `true` when this event itself shows the shortcut key is still down.
    static func eventShowsShortcutHeld(
        _ shortcut: ShortcutConfig,
        keyCode: Int,
        kind: PushToTalkTracker.EventKind,
        flags: ShortcutModifiers
    ) -> Bool {
        if shortcut.isModifierOnly {
            switch shortcut.keyCode {
            case kVK_RightOption, kVK_Option:
                return flags.option
            case kVK_RightControl, kVK_Control:
                return flags.control
            case kVK_RightShift, kVK_Shift:
                return flags.shift
            case kVK_RightCommand, kVK_Command:
                return flags.command
            default:
                return false
            }
        }
        return kind == .keyDown && keyCode == shortcut.keyCode
    }

    /// Hardware state, independent of the event tap. `hidSystemState` is the keyboard;
    /// `combinedSessionState` follows the tap and can miss a key the tap is swallowing.
    /// A freshly created event carries the same device-dependent modifier bits, and
    /// either source is enough to prove the key is still down.
    static func physicalReading(_ shortcut: ShortcutConfig) -> HoldKeyVerdict {
        var flags = CGEventSource.flagsState(.hidSystemState).rawValue
        if let event = CGEvent(source: nil) {
            flags |= event.flags.rawValue
        }
        let keyDown = CGEventSource.keyState(.hidSystemState, key: CGKeyCode(shortcut.keyCode))
        return PhysicalHold.verdict(
            keyCode: shortcut.keyCode,
            isModifierOnly: shortcut.isModifierOnly,
            flagsRaw: flags,
            keyIsDown: keyDown
        )
    }

    // Public method to start continuous recording from menu
    func startContinuousRecording() {
        guard !isRecording else { return }
        isContinuousMode = true
        startRecording()
    }

    // Public method to stop recording from menu
    func stopCurrentRecording() {
        guard isRecording else { return }
        isContinuousMode = false
        stopRecording()
    }

    /// Record button on the start page: recording starts as soon as the button is pressed,
    /// so holding it dictates like holding the shortcut
    func startButtonRecording() {
        guard !isRecording else { return }
        startRecording(source: .button)
    }

    /// A short click on the record button keeps the recording running until the next click
    func continueButtonRecording() {
        guard isRecording, recordingSource == .button else { return }
        isContinuousMode = true
        statusMessage = String(localized: "recordingContinuous")
    }

    private func startRecording(source: RecordingSource = .shortcut) {
        guard !isRecording else { return }
        recordingSource = source
        recordingStartedAt = Date()
        isRecording = true
        statusMessage = isContinuousMode ? String(localized: "recordingContinuous") : String(localized: "recording")

        // Show overlay window - must be done on MainActor
        Task { @MainActor in
            RecordingOverlayWindowController.shared.show()
        }

        onRecordingStarted?()
    }

    private func stopRecording() {
        guard isRecording else { return }
        lastHoldDuration = recordingStartedAt.map { Date().timeIntervalSince($0) } ?? 0
        isRecording = false
        isContinuousMode = false
        recordingStartedAt = nil
        statusMessage = String(localized: "processing")

        // The overlay stays up until the stop handler shows processing or hides it.
        // Hiding here races that update and left the window gone with no transcript.
        onRecordingStopped?()
    }
    
    static func checkAccessibilityPermission() -> Bool {
        return AXIsProcessTrusted()
    }
    
    static func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeRetainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }
}
