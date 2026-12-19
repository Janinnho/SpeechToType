import AVFoundation
import ScreenCaptureKit

struct MeetingError: LocalizedError {
    let message: String
    init(_ key: String) { message = NSLocalizedString(key, comment: "") }
    var errorDescription: String? { message }
}

// Only audio outputs are attached. Both streams share the presentation clock.
// All writer mutations, including finalization, run on the sample queue.
nonisolated private final class MeetingSink: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "meeting.audio")
    private let writer: AVAssetWriter
    private let mic: AVAssetWriterInput
    private let system: AVAssetWriterInput
    private var started = false
    private var closed = false
    private var sources = Set<Int>()
    private let failed: @Sendable () -> Void

    init(url: URL, failed: @escaping @Sendable () -> Void) throws {
        self.failed = failed
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        func input(_ channels: Int) -> AVAssetWriterInput {
            let item = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000,
                AVNumberOfChannelsKey: channels, AVEncoderBitRateKey: 96000
            ])
            item.expectsMediaDataInRealTime = true
            return item
        }
        mic = input(1)
        system = input(2)
        super.init()
        for item in [mic, system] {
            guard writer.canAdd(item) else { throw CocoaError(.fileWriteUnknown) }
            writer.add(item)
        }
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard !closed, sample.isValid, sample.numSamples > 0 else { return }
        let input = type == .audio ? system : mic
        if !started {
            writer.startSession(atSourceTime: sample.presentationTimeStamp)
            started = true
        }
        guard input.isReadyForMoreMediaData, input.append(sample) else {
            closed = true
            failed()
            return
        }
        sources.insert(type == .audio ? 1 : 0)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) { failed() }

    func finish() async -> Bool {
        await withCheckedContinuation { result in
            queue.async { [self] in
                closed = true
                guard started, writer.status == .writing else {
                    writer.cancelWriting()
                    result.resume(returning: false)
                    return
                }
                mic.markAsFinished()
                system.markAsFinished()
                let both = sources.count == 2
                writer.finishWriting { [self] in
                    result.resume(returning: both && writer.status == .completed)
                }
            }
        }
    }
}

@MainActor
final class MeetingCapture: NSObject, AVAudioRecorderDelegate {
    private var recorder: AVAudioRecorder?
    private var stream: SCStream?
    private var sink: MeetingSink?
    var interrupted: (() -> Void)?

    func start(url: URL, system: Bool) async throws {
        guard await AVCaptureDevice.requestAccess(for: .audio) else { throw MeetingError("mtMicDenied") }
        try Task.checkCancellation()
        if system {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            try Task.checkCancellation()
            guard let display = content.displays.first else { throw MeetingError("mtSystemHelp") }
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let config = SCStreamConfiguration()
            config.capturesAudio = true
            config.captureMicrophone = true
            config.excludesCurrentProcessAudio = true
            config.sampleRate = 48000
            config.channelCount = 2
            let output = try MeetingSink(url: url) { [weak self] in
                Task { @MainActor in self?.interrupted?() }
            }
            let capture = SCStream(filter: filter, configuration: config, delegate: output)
            for type in [SCStreamOutputType.audio, .microphone] {
                try capture.addStreamOutput(output, type: type, sampleHandlerQueue: output.queue)
            }
            sink = output
            stream = capture
            try await capture.startCapture()
        } else {
            let audio = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96000
            ])
            audio.delegate = self
            guard audio.record() else { throw MeetingError("mtMicDenied") }
            recorder = audio
        }
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in self.interrupted?() }
    }

    func stop() async -> Bool {
        interrupted = nil
        if let recorder {
            let ok = recorder.isRecording
            recorder.stop()
            self.recorder = nil
            return ok
        }
        try? await stream?.stopCapture()
        stream = nil
        return await sink?.finish() ?? false
    }
}
