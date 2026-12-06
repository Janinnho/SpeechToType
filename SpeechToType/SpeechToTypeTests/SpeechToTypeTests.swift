//
//  SpeechToTypeTests.swift
//  SpeechToTypeTests
//
//  Created on 18.01.26.
//

import Testing
import CoreGraphics
import Carbon.HIToolbox
@testable import SpeechToType

struct SpeechToTypeTests {

    @Test func pickersOfferOnlyTheNewestModelOfEachFamily() {
        #expect(GPTModel.allCases.map(\.rawValue) == [
            "gpt-6.2-astra",
            "gpt-6.2-sol",
            "gpt-6.1-terra",
            "gpt-6-luna"
        ])
        #expect(AnthropicModel.allCases.map(\.rawValue) == [
            "claude-opus-5-5",
            "claude-sonnet-5-5",
            "claude-haiku-5-5"
        ])
        #expect(!AnthropicModel.allCases.map(\.rawValue).contains { $0.contains("fable") })
        #expect(GeminiModel.allCases.map(\.rawValue) == [
            "gemini-4-carbon",
            "gemini-4-neon",
            "gemini-4-hydrogen",
            "gemini-3.5-flash-lite"
        ])
        #expect(GPTModel.allCases.allSatisfy { $0.supportsReasoningEffort })
        #expect(GPTModel.allCases.allSatisfy { $0.usesMaxCompletionTokens })
        #expect(GPTModel.allCases.allSatisfy { !$0.supportsCustomTemperature })
        #expect(AnthropicModel.allCases.allSatisfy { $0.supportsEffort })
    }

    @Test func removedModelsMigrateToTheNewestOfTheSameFamily() {
        #expect(GPTModel(storedValue: "gpt-6.2-astra") == .gpt62Astra)
        #expect(GPTModel(storedValue: "gpt-6.2-sol") == .gpt62Sol)
        #expect(GPTModel(storedValue: "gpt-6.1-terra") == .gpt61Terra)
        #expect(GPTModel(storedValue: "gpt-6-luna") == .gpt6Luna)

        #expect(GPTModel(storedValue: "gpt-6-astra") == .gpt62Astra)
        #expect(GPTModel(storedValue: "gpt-6.1-sol") == .gpt62Sol)
        #expect(GPTModel(storedValue: "gpt-6-sol") == .gpt62Sol)
        #expect(GPTModel(storedValue: "gpt-5.6-sol") == .gpt62Sol)
        #expect(GPTModel(storedValue: "gpt-5.6-terra") == .gpt61Terra)
        #expect(GPTModel(storedValue: "gpt-5.6-luna") == .gpt6Luna)
        #expect(GPTModel(storedValue: "gpt-5.5") == .gpt62Astra)
        #expect(GPTModel(storedValue: "gpt-5.4") == .gpt62Astra)
        #expect(GPTModel(storedValue: "gpt-5.2") == .gpt62Astra)
        #expect(GPTModel(storedValue: "gpt-5") == .gpt62Astra)
        #expect(GPTModel(storedValue: "o3") == .gpt62Astra)
        #expect(GPTModel(storedValue: "gpt-5.4-mini") == .gpt6Luna)
        #expect(GPTModel(storedValue: "gpt-5-mini") == .gpt6Luna)
        #expect(GPTModel(storedValue: "gpt-5-nano") == .gpt6Luna)
        #expect(GPTModel(storedValue: "gpt-4.1") == .gpt62Sol)
        #expect(GPTModel(storedValue: "gpt-4.1-mini") == .gpt6Luna)
        #expect(GPTModel(storedValue: "gpt-4o") == .gpt62Sol)
        #expect(GPTModel(storedValue: "gpt-4o-mini") == .gpt6Luna)
        #expect(GPTModel(storedValue: "retired-model") == nil)

        #expect(AnthropicModel(storedValue: "claude-opus-5-5") == .claudeOpus55)
        #expect(AnthropicModel(storedValue: "claude-sonnet-5-5") == .claudeSonnet55)
        #expect(AnthropicModel(storedValue: "claude-haiku-5-5") == .claudeHaiku55)

        #expect(AnthropicModel(storedValue: "claude-fable-5-2") == .claudeSonnet55)
        #expect(AnthropicModel(storedValue: "claude-fable-5-1") == .claudeSonnet55)
        #expect(AnthropicModel(storedValue: "claude-fable-5") == .claudeSonnet55)
        #expect(AnthropicModel(storedValue: "claude-opus-5") == .claudeOpus55)
        #expect(AnthropicModel(storedValue: "claude-opus-4-8") == .claudeOpus55)
        #expect(AnthropicModel(storedValue: "claude-opus-4-7") == .claudeOpus55)
        #expect(AnthropicModel(storedValue: "claude-opus-4-6") == .claudeOpus55)
        #expect(AnthropicModel(storedValue: "claude-opus-4-5") == .claudeOpus55)
        #expect(AnthropicModel(storedValue: "claude-opus-4-5-20251101") == .claudeOpus55)
        #expect(AnthropicModel(storedValue: "claude-sonnet-5") == .claudeSonnet55)
        #expect(AnthropicModel(storedValue: "claude-sonnet-4-6") == .claudeSonnet55)
        #expect(AnthropicModel(storedValue: "claude-haiku-4-5") == .claudeHaiku55)
        #expect(AnthropicModel(storedValue: "claude-haiku-4-5-20251001") == .claudeHaiku55)
        #expect(AnthropicModel(storedValue: "retired-model") == nil)

        #expect(GeminiModel(storedValue: "gemini-4-carbon") == .gemini4Carbon)
        #expect(GeminiModel(storedValue: "gemini-4-neon") == .gemini4Neon)
        #expect(GeminiModel(storedValue: "gemini-4-hydrogen") == .gemini4Hydrogen)
        #expect(GeminiModel(storedValue: "gemini-3.5-flash-lite") == .gemini35FlashLite)
        #expect(GeminiModel(storedValue: "gemini-4-argon") == .gemini4Carbon)
        #expect(GeminiModel(storedValue: "gemini-3.1-pro-preview") == .gemini4Neon)
        #expect(GeminiModel(storedValue: "gemini-3.1-pro") == .gemini4Neon)
        #expect(GeminiModel(storedValue: "gemini-3.8-flash") == .gemini4Hydrogen)
        #expect(GeminiModel(storedValue: "gemini-3.7-flash") == .gemini4Hydrogen)
        #expect(GeminiModel(storedValue: "gemini-3.6-flash") == .gemini4Hydrogen)
        #expect(GeminiModel(storedValue: "gemini-2.5-flash-lite") == .gemini35FlashLite)
        #expect(GeminiModel(storedValue: "retired-model") == nil)

        #expect(GeminiModel.gemini4Carbon.rewriteMaxOutputTokens == 32_768)
        #expect(GeminiModel.gemini4Carbon.rewriteThinkingLevel == "LOW")
        #expect(GeminiModel.gemini4Carbon.chatMaxOutputTokens == 65_536)
        #expect(GeminiModel.gemini4Carbon.chatThinkingLevel == "MEDIUM")
        #expect(GeminiModel.gemini4Carbon.needsLongRequestTimeout)
        #expect(GeminiModel.gemini4Neon.rewriteThinkingLevel == "LOW")
        #expect(GeminiModel.gemini4Hydrogen.chatThinkingLevel == "MEDIUM")
        #expect(GeminiModel.gemini35FlashLite.rewriteMaxOutputTokens == 8_192)
        #expect(GeminiModel.gemini35FlashLite.rewriteThinkingLevel == nil)
        #expect(GeminiModel.gemini35FlashLite.chatMaxOutputTokens == nil)
        #expect(!GeminiModel.gemini35FlashLite.needsLongRequestTimeout)

        let terraChat = ChatModelSelection(provider: .openAI, modelID: "gpt-5.6-terra")
        #expect(terraChat.upgraded.modelID == GPTModel.gpt61Terra.rawValue)
        let astraChat = ChatModelSelection(provider: .openAI, modelID: "gpt-6-astra")
        #expect(astraChat.upgraded.modelID == GPTModel.gpt62Astra.rawValue)
        let flashChat = ChatModelSelection(provider: .gemini, modelID: "gemini-3.8-flash")
        #expect(flashChat.upgraded.modelID == GeminiModel.gemini4Hydrogen.rawValue)
        let argonChat = ChatModelSelection(provider: .gemini, modelID: "gemini-4-argon")
        #expect(argonChat.upgraded.modelID == GeminiModel.gemini4Carbon.rawValue)
        let fableChat = ChatModelSelection(provider: .anthropic, modelID: "claude-fable-5-2")
        #expect(fableChat.upgraded.modelID == AnthropicModel.claudeSonnet55.rawValue)
    }

    @Test func suspendedEventTapIsRecognized() {
        #expect(EventTapSuspension.from(eventType: .tapDisabledByTimeout) == .timeout)
        #expect(EventTapSuspension.from(eventType: .tapDisabledByUserInput) == .userInput)
        #expect(EventTapSuspension.from(eventType: .keyUp) == nil)
        #expect(EventTapSuspension.from(eventType: .flagsChanged) == nil)
    }

    @Test func rightOptionHoldEndsWhenTheOptionFlagClears() {
        let shortcutKeyCode = Int(kVK_RightOption)
        var tracker = PushToTalkTracker()

        let began = tracker.handle(
            kind: .flagsChanged,
            keyCode: shortcutKeyCode,
            flags: ShortcutModifiers(option: true),
            shortcutKeyCode: shortcutKeyCode,
            shortcutIsModifierOnly: true,
            modifiersMatch: true
        )
        #expect(began == .began)
        #expect(tracker.isDown)

        // Extra modifier while held does not release.
        let stillHeld = tracker.handle(
            kind: .flagsChanged,
            keyCode: Int(kVK_Shift),
            flags: ShortcutModifiers(option: true, shift: true),
            shortcutKeyCode: shortcutKeyCode,
            shortcutIsModifierOnly: true,
            modifiersMatch: true
        )
        #expect(stillHeld == .none)
        #expect(tracker.isDown)

        // The key-up often arrives with keyCode 0 once the tap has been stalled.
        let ended = tracker.handle(
            kind: .flagsChanged,
            keyCode: 0,
            flags: ShortcutModifiers(),
            shortcutKeyCode: shortcutKeyCode,
            shortcutIsModifierOnly: true,
            modifiersMatch: true
        )
        #expect(ended == .ended)
        #expect(!tracker.isDown)
    }

    @Test func rightOptionDoesNotStartWhileAnotherModifierIsDown() {
        var tracker = PushToTalkTracker()
        let change = tracker.handle(
            kind: .flagsChanged,
            keyCode: Int(kVK_RightOption),
            flags: ShortcutModifiers(command: true, option: true),
            shortcutKeyCode: Int(kVK_RightOption),
            shortcutIsModifierOnly: true,
            modifiersMatch: false
        )
        #expect(change == .none)
        #expect(!tracker.isDown)
    }

    @Test func regularKeyHoldTracksKeyUp() {
        var tracker = PushToTalkTracker()
        let flags = ShortcutModifiers(option: true)
        let space = Int(kVK_Space)
        #expect(tracker.handle(kind: .keyDown, keyCode: space, flags: flags, shortcutKeyCode: space, shortcutIsModifierOnly: false, modifiersMatch: true) == .began)
        #expect(tracker.handle(kind: .keyUp, keyCode: space, flags: flags, shortcutKeyCode: space, shortcutIsModifierOnly: false, modifiersMatch: true) == .ended)
        #expect(!tracker.isDown)
    }

    @Test func releaseProcessedBeforePressDoesNotStart() {
        var session = HoldSession()
        let id = session.begin()
        // #expect cannot call a mutating method; the macro captures the value as immutable.
        let endedBeforeConfirm = session.end(id)
        let startedAfterEnd = session.confirmBegin(id)
        #expect(!endedBeforeConfirm)
        #expect(!startedAfterEnd)
        #expect(!session.recording)
    }

    @Test func pressThenReleaseStopsOnce() {
        var session = HoldSession()
        let id = session.begin()
        let started = session.confirmBegin(id)
        let stopped = session.end(id)
        let stoppedAgain = session.end(id)
        #expect(started)
        #expect(stopped)
        #expect(!stoppedAgain)
        #expect(!session.recording)
    }

    @Test func keyPollRequiresTwoMissesAndIgnoresContinuousMode() {
        var watch = HoldReleaseWatch()
        let firstMiss = watch.observe(holdActive: true, continuous: false, physicallyHeld: false)
        let secondMiss = watch.observe(holdActive: true, continuous: false, physicallyHeld: false)
        let continuous = watch.observe(holdActive: true, continuous: true, physicallyHeld: false)
        let idle = watch.observe(holdActive: false, continuous: false, physicallyHeld: false)
        #expect(!firstMiss)
        #expect(secondMiss)
        #expect(!continuous)
        #expect(!idle)

        var recovered = HoldReleaseWatch()
        let miss = recovered.observe(holdActive: true, continuous: false, physicallyHeld: false)
        let heldAgain = recovered.observe(holdActive: true, continuous: false, physicallyHeld: true)
        let missAfterHold = recovered.observe(holdActive: true, continuous: false, physicallyHeld: false)
        #expect(!miss)
        #expect(!heldAgain)
        #expect(!missAfterHold)
    }
}
