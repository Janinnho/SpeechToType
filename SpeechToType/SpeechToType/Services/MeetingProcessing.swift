import AVFoundation

enum MeetingProcessing {
    static func processPart(_ source: URL, offset: Int, seconds: Int,
                            send: (URL) async throws -> String) async throws -> (String, Bool) {
        guard source.isFileURL, FileManager.default.isReadableFile(atPath: source.path) else {
            throw MeetingError("mtAccess")
        }
        let part = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        defer { try? FileManager.default.removeItem(at: part) }
        let last: Bool
        do {
            last = try await export(source, to: part, offset: offset, seconds: seconds)
        } catch {
            try Task.checkCancellation()
            throw OpenAIError.apiError(String(localized: "mtFormat") + " " + error.localizedDescription)
        }
        try Task.checkCancellation()
        do { return (try await send(part), last) }
        catch OpenAIError.noTranscription { return ("", last) }
    }

    static func export(_ url: URL, to destination: URL, offset: Int, seconds: Int) async throws -> Bool {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        // Copy audio track references only. Video, metadata and artwork never enter the export.
        let audio = AVMutableComposition()
        for track in tracks {
            let range = try await track.load(.timeRange)
            guard range.duration.seconds.isFinite, range.duration.seconds > 0,
                  let target = audio.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { throw MeetingError("mtNoAudio") }
            try target.insertTimeRange(range, of: track, at: range.start)
        }
        guard !tracks.isEmpty else { throw MeetingError("mtNoAudio") }
        let duration = audio.duration
        guard duration.seconds.isFinite, duration.seconds > Double(offset),
              let session = AVAssetExportSession(asset: audio, presetName: AVAssetExportPresetAppleM4A)
        else { throw MeetingError("mtFormat") }
        if tracks.count > 1 {
            let mix = AVMutableAudioMix()
            mix.inputParameters = audio.tracks(withMediaType: .audio).map { track in
                let params = AVMutableAudioMixInputParameters(track: track)
                params.setVolume(0.65, at: .zero)
                return params
            }
            session.audioMix = mix
        }
        let end = min(duration, CMTime(value: Int64(offset + seconds), timescale: 1))
        session.timeRange = CMTimeRange(start: CMTime(value: Int64(offset), timescale: 1), end: end)
        try await session.export(to: destination, as: .m4a)
        let size = try destination.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size < 20_000_000 else { throw MeetingError("mtFormat") }
        return end >= duration
    }

    static func parts(_ text: String, limit: Int) -> [String] {
        var remaining = text[...]
        var result = [String]()
        while remaining.count > limit {
            let prefix = remaining.prefix(limit)
            let cut = prefix.lastIndex(where: { $0.isWhitespace && $0.isNewline })
                ?? prefix.lastIndex(where: { $0.isWhitespace }) ?? prefix.endIndex
            let end = cut == prefix.endIndex ? cut : remaining.index(after: cut)
            result.append(String(remaining[..<end]))
            remaining = remaining[end...]
        }
        if !remaining.isEmpty { result.append(String(remaining)) }
        return result
    }

    static func analyze(_ text: String, prompt: String, limit: Int,
                        request: (String, String) async throws -> String) async throws -> String {
        var input = text
        while true {
            let chunks = parts(input, limit: limit)
            if chunks.count == 1 { return try await request(input, prompt) }
            var notes = [String]()
            for chunk in chunks {
                try Task.checkCancellation()
                notes.append(try await request(chunk, prompt + """

                This is one excerpt. Extract only relevant evidence for the final response in brief notes,
                under \(limit / 4) characters. Keep names and decisions. Mark missing evidence explicitly.
                """))
            }
            let reduced = notes.joined(separator: "\n")
            guard !reduced.isEmpty, reduced.count < input.count else { throw MeetingError("mtContext") }
            input = reduced
        }
    }
}
