//
//  SpeechToTypeTests.swift
//  SpeechToTypeTests
//
//  Created on 18.01.26.
//

import Testing
import SwiftUI
import AVFoundation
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

    /// Right Option is the default hold key. While it is down, `keyState` for the
    /// right keycode stays false and the left keycode reads true. The old poll
    /// treated that as "key up" and ended the hold after two ticks, about a second
    /// in, before any transcript was produced.
    @Test func rightOptionHoldSurvivesTheKeyStateQuirk() {
        let flags = DeviceModifierBits.rightOption.rawValue | CGEventFlags.maskAlternate.rawValue
        let verdict = PhysicalHold.verdict(
            keyCode: Int(kVK_RightOption),
            isModifierOnly: true,
            flagsRaw: flags,
            keyIsDown: false
        )
        #expect(verdict == .held)

        var watch = HoldWatch()
        // Healthy tap: a released reading must not stop the hold.
        let whileHealthy = watch.observe(.released)
        #expect(!whileHealthy)

        watch.noteTapSuspended()
        let stillDown = watch.observe(verdict)
        let stillDownAgain = watch.observe(verdict)
        #expect(!stillDown)
        #expect(!stillDownAgain)
    }

    @Test func genericOptionFlagWithoutDeviceBitsDoesNotCountAsReleased() {
        let verdict = PhysicalHold.verdict(
            keyCode: Int(kVK_RightOption),
            isModifierOnly: true,
            flagsRaw: CGEventFlags.maskAlternate.rawValue,
            keyIsDown: false
        )
        #expect(verdict == .uncertain)

        var watch = HoldWatch()
        watch.noteTapSuspended()
        let first = watch.observe(verdict)
        let second = watch.observe(verdict)
        #expect(!first)
        #expect(!second)
    }

    @Test func suspendedTapEndsTheHoldOnlyWhenTheKeyIsDefinitelyUp() {
        var watch = HoldWatch()
        watch.noteTapSuspended()
        let first = watch.observe(.released)
        #expect(!first)
        let second = watch.observe(.released)
        #expect(second)

        var uncertain = HoldWatch()
        uncertain.noteTapSuspended()
        let held = uncertain.observe(.held)
        let unknown = uncertain.observe(.uncertain)
        #expect(!held)
        #expect(!unknown)

        // A real key event means the tap is delivering the release itself.
        var recovered = HoldWatch()
        recovered.noteTapSuspended()
        recovered.noteShortcutStillHeld()
        let afterEvent = recovered.observe(.released)
        #expect(!afterEvent)
    }

    @Test func everySupportedHotkeyStaysHeldWhileItsKeyIsDown() {
        let option = CGEventFlags.maskAlternate.rawValue
        let control = CGEventFlags.maskControl.rawValue
        let shift = CGEventFlags.maskShift.rawValue
        let command = CGEventFlags.maskCommand.rawValue
        let cases: [(Int, Bool, UInt64, Bool)] = [
            (Int(kVK_RightOption), true, DeviceModifierBits.rightOption.rawValue | option, false),
            (Int(kVK_Option), true, DeviceModifierBits.leftOption.rawValue | option, false),
            (Int(kVK_RightControl), true, DeviceModifierBits.rightControl.rawValue | control, false),
            (Int(kVK_Control), true, DeviceModifierBits.leftControl.rawValue | control, false),
            (Int(kVK_RightShift), true, DeviceModifierBits.rightShift.rawValue | shift, false),
            (Int(kVK_Shift), true, DeviceModifierBits.leftShift.rawValue | shift, false),
            (Int(kVK_RightCommand), true, DeviceModifierBits.rightCommand.rawValue | command, false),
            (Int(kVK_Command), true, DeviceModifierBits.leftCommand.rawValue | command, false),
            (Int(kVK_F5), false, 0, true),
            (Int(kVK_Space), false, option, true)
        ]
        for item in cases {
            let verdict = PhysicalHold.verdict(
                keyCode: item.0,
                isModifierOnly: item.1,
                flagsRaw: item.2,
                keyIsDown: item.3
            )
            #expect(verdict == .held)
        }
    }

    @Test func releasedModifierIsRecognizedFromTheDeviceBit() {
        let rightReleased = PhysicalHold.verdict(
            keyCode: Int(kVK_RightOption),
            isModifierOnly: true,
            flagsRaw: 0,
            keyIsDown: true
        )
        #expect(rightReleased == .released)

        // The other side's bit must not keep this side's hold alive.
        let onlyLeft = PhysicalHold.verdict(
            keyCode: Int(kVK_RightOption),
            isModifierOnly: true,
            flagsRaw: DeviceModifierBits.leftOption.rawValue | CGEventFlags.maskAlternate.rawValue,
            keyIsDown: false
        )
        #expect(onlyLeft == .released)
    }

    @Test func holdWallClockStillTranscribesWhenTheFileClockIsShort() {
        let heldForASecond = BatchRecordingDecision.decide(
            fileAvailable: true,
            fileDuration: 0.2,
            holdDuration: 1.0
        )
        #expect(heldForASecond == .transcribe)

        let accidentalTap = BatchRecordingDecision.decide(
            fileAvailable: true,
            fileDuration: 0.1,
            holdDuration: 0.2
        )
        #expect(accidentalTap == .tooShort)

        let missingFile = BatchRecordingDecision.decide(
            fileAvailable: false,
            fileDuration: 0,
            holdDuration: 1.0
        )
        #expect(missingFile == .noFile)
    }
}

@MainActor
struct MeetingTests {
    @Test func mainSidebarIncludesMeeting() {
        #expect(ContentTab.allCases.contains(.meeting))
        #expect(ContentTab.meeting.rawValue == "meeting")
        let defaults = UserDefaults.standard
        let key = "hasCompletedOnboarding"
        let old = defaults.object(forKey: key)
        let previous = AppNavigation.shared.selectedTab
        defer {
            defaults.set(old, forKey: key)
            AppNavigation.shared.selectedTab = previous
        }
        defaults.set(true, forKey: key)
        AppNavigation.shared.selectedTab = .meeting
        let host = NSHostingView(rootView: ContentView())
        host.frame = NSRect(x: 0, y: 0, width: 1040, height: 700)
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width >= 860)
    }

    @Test func exportWAVInTwoSegments() async throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let wav = base.appendingPathExtension("wav")
        let part = base.appendingPathExtension("m4a")
        defer {
            try? FileManager.default.removeItem(at: wav)
            try? FileManager.default.removeItem(at: part)
        }
        do {
            let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1))
            let audio = try AVAudioFile(forWriting: wav, settings: format.settings)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 24000))
            buffer.frameLength = 24000
            buffer.floatChannelData?[0].update(repeating: 0, count: 24000)
            try audio.write(from: buffer)
            audio.close()
        }
        for offset in 0...1 {
            let last = try await MeetingProcessing.export(wav, to: part, offset: offset, seconds: 1)
            #expect(last == (offset == 1))
            let exported = try AVAudioFile(forReading: part)
            #expect(exported.length > 0)
            try FileManager.default.removeItem(at: part)
        }
    }

    @Test func splitPreservesUnicodeAndOrder() {
        let input = "Äpfel 🍏\nZweite Zeile und einlangesWort"
        let chunks = MeetingProcessing.parts(input, limit: 6)
        #expect(chunks.joined() == input)
        #expect(chunks.allSatisfy { !$0.isEmpty && $0.count <= 6 })
    }

    @Test func longQuestionIncludesLastExcerpt() async throws {
        var seen = [String]()
        let answer = try await MeetingProcessing.analyze("abcdefghijklmno", prompt: "Who?", limit: 8) { text, prompt in
            seen.append(text)
            #expect(prompt.contains("Who?"))
            return String(text.suffix(1))
        }
        #expect(seen == ["abcdefgh", "ijklmno", "h\no"])
        #expect(answer == "o")
    }
}

@MainActor
struct MeetingMediaTests {
    // Synthetic 1s black video and 440 Hz tone generated with ffmpeg.
    private func fixture(_ name: String) -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures").appendingPathComponent(name)
    }

    @Test(arguments: ["tone.mp4", "tone.mp3"])
    func onlyAudioReachesService(_ name: String) async throws {
        let original = fixture(name)
        var delivered = [URL]()
        let (text, last) = try await MeetingProcessing.processPart(original, offset: 0, seconds: 45) { part in
            delivered.append(part)
            #expect(part != original)
            #expect(part.pathExtension == "m4a")
            let tracks = try await AVURLAsset(url: part).load(.tracks)
            #expect(tracks.map(\.mediaType) == [.audio])
            let audio = try AVAudioFile(forReading: part)
            #expect(audio.length > 0)
            return "ok"
        }
        #expect(text == "ok" && last)
        #expect(delivered.count == 1)
        #expect(delivered.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
        #expect(FileManager.default.fileExists(atPath: original.path))
    }

    @Test func videoWithoutSoundNeverUploads() async throws {
        let video = fixture("silent.mp4")
        #expect(FileManager.default.fileExists(atPath: video.path))
        do {
            _ = try await MeetingProcessing.processPart(video, offset: 0, seconds: 45) { _ in
                Issue.record("Unexpected upload")
                return ""
            }
            Issue.record("Expected missing audio error")
        } catch OpenAIError.apiError(let message) {
            #expect(message.contains(String(localized: "mtNoAudio")))
        }
    }

    @Test func speakerSupportIsExplicit() throws {
        func supported(_ provider: SpeechModelProvider, _ model: String = "mai-transcribe-2",
                       _ version: String = "2025-10-15",
                       _ endpoint: String = "https://example.cognitiveservices.azure.com/") -> Bool {
            MeetingSpeakers(provider: provider, model: model, endpoint: endpoint, version: version) != nil
        }
        for provider in SpeechModelProvider.allCases {
            #expect(supported(provider) == (provider == .azureFoundry))
        }
        #expect(supported(.azureFoundry, "MAI-Transcribe-2.5"))
        #expect(!supported(.azureFoundry, "mai-transcribe-2-preview"))
        #expect(!supported(.azureFoundry, "mai-transcribe-2", "2024-11-15"))
        #expect(!supported(.azureFoundry, "mai-transcribe-2", "2025-10-15", "https://example.org"))
        var definition: [String: Any] = ["enhancedMode": ["modelOptions": ["transcribeStyle": "clean"]]]
        try MeetingSpeakers.enable(in: &definition)
        #expect((definition["diarization"] as? [String: Bool])?["enabled"] == true)
        let enhanced = try #require(definition["enhancedMode"] as? [String: Any])
        let options = try #require(enhanced["modelOptions"] as? [String: String])
        #expect(options == ["timestamps": "segment", "transcribeStyle": "clean"])
    }

    @Test func speakerTimesAreAbsoluteAndLabelsLocal() throws {
        let data = Data(#"{"phrases":[{"speaker":2,"offsetMilliseconds":1250,"durationMilliseconds":600,"text":"Hallo"}]}"#.utf8)
        let line = try MeetingSpeakers.render(data, offset: 45)
        #expect(line.contains("[00:00:46.250–00:00:46.850]"))
        #expect(line.contains("00:00:45.000 · "))
        #expect(line.hasSuffix("2: Hallo"))
        #expect(throws: OpenAIError.self) {
            try MeetingSpeakers.render(Data(#"{"combinedPhrases":[]}"#.utf8), offset: 0)
        }
    }
}

@MainActor
struct MeetingSelectionTests {
    @Test func configuredBatchOptions() throws {
        #expect(MeetingSpeech(provider: .openAI, configured: false) == nil)
        #expect(MeetingSpeech(provider: .gemini, configured: false) == nil)
        #expect(MeetingSpeech(provider: .local, configured: true, model: "custom", endpoint: "") == nil)
        #expect(MeetingSpeech(provider: .openAI, configured: true)?.model == TranscriptionModel.gptLiveTranscribe.batchFallback.rawValue)
        #expect(MeetingSpeech(provider: .gemini, configured: true)?.model == GeminiSpeechModel.transcribeLive.batchFallback.rawValue)
        let local = try #require(MeetingSpeech(provider: .local, configured: true, model: "custom",
                                               endpoint: "http://localhost:8000/transcribe"))
        #expect(local.title.contains("custom"))
        #expect(!local.title.contains("localhost"))
        #expect(local.speakers == nil)
        #expect(throws: MeetingError.self) { try local.validate(current: local, diarize: true) }
    }

    @Test func pinnedSelectionReachesAudioPipeline() async throws {
        let selected = try #require(MeetingSpeech(provider: .azureFoundry, configured: true, model: "mai-transcribe-2",
            endpoint: "https://first.cognitiveservices.azure.com", version: "2025-10-15"))
        let changed = MeetingSpeech(provider: .azureFoundry, configured: true, model: "mai-transcribe-2",
            endpoint: "https://second.cognitiveservices.azure.com", version: "2025-10-15")
        try selected.validate(current: selected, diarize: true)
        #expect(throws: MeetingError.self) { try selected.validate(current: changed, diarize: true) }
        let job = MeetingJob(speech: selected, diarize: true)
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/tone.mp3")
        let (text, _) = try await job.process(file, offset: 0) { part, route, speakers, offset in
            #expect(part.pathExtension == "m4a")
            #expect(route == selected)
            #expect(speakers && offset == 0)
            return "received"
        }
        #expect(text == "received")
    }

    @Test func meetingSelectionsAreIndependent() {
        let settings = AppSettings.shared
        let previous = settings.speechModelProvider
        let rewrite = settings.rewriteModelSelection
        let session = MeetingSession()
        #expect(session.textModel == rewrite)
        session.speechChoice = MeetingSpeech(provider: .gemini, configured: true)
        let selected = ChatModelSelection(provider: .ollama, modelID: "custom:local")
        session.textChoice = selected
        let route = MeetingText(selection: session.textModel, config: ChatProviderConfig(settings: settings))
        session.clear()
        #expect(route.request("transcript", instructions: "task").model == selected)
        #expect(session.textModel == rewrite)
        #expect(settings.speechModelProvider == previous)
        #expect(settings.rewriteModelSelection == rewrite)
    }
}
