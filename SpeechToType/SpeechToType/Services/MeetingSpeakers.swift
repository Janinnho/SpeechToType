import Foundation

/// Only the documented Foundry resource endpoint and explicit MAI models.
/// Keep the complete configuration so a settings edit cannot redirect a running job.
struct MeetingSpeakers: Equatable {
    let model: String
    let endpoint: String
    let version: String

    init?(provider: SpeechModelProvider, model: String, endpoint: String, version: String) {
        let name = model.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard provider == .azureFoundry, ["mai-transcribe-2", "mai-transcribe-2.5"].contains(name),
              version == "2025-10-15", let url = URLComponents(string: base),
              url.scheme == "https", url.user == nil, url.password == nil, url.port == nil,
              url.query == nil, url.fragment == nil, ["", "/"].contains(url.path),
              let host = url.host?.lowercased(), host.hasSuffix(".cognitiveservices.azure.com"),
              host.split(separator: ".", omittingEmptySubsequences: false).count == 4,
              !host.hasPrefix(".") else { return nil }
        self.model = name
        self.endpoint = base
        self.version = version
    }

    static var configured: Self? {
        let settings = AppSettings.shared
        return Self(provider: settings.speechModelProvider, model: settings.azureFoundryModel,
                    endpoint: settings.azureFoundryEndpoint, version: settings.azureFoundryApiVersion)
    }

    // https://learn.microsoft.com/azure/ai-services/speech-service/mai-transcribe
    static func enable(in definition: inout [String: Any]) throws {
        guard var enhanced = definition["enhancedMode"] as? [String: Any] else {
            throw OpenAIError.invalidResponse
        }
        var options = enhanced["modelOptions"] as? [String: Any] ?? [:]
        options["timestamps"] = "segment"
        enhanced["modelOptions"] = options
        definition["enhancedMode"] = enhanced
        definition["diarization"] = ["enabled": true]
    }

    private struct Result: Decodable {
        struct Phrase: Decodable {
            let speaker: Int
            let offsetMilliseconds: Int
            let durationMilliseconds: Int
            let text: String
        }
        let phrases: [Phrase]
    }

    static func render(_ data: Data, offset: Int) throws -> String {
        guard let result = try? JSONDecoder().decode(Result.self, from: data) else {
            throw OpenAIError.invalidResponse
        }
        func timestamp(_ ms: Int) -> String {
            let seconds = ms / 1000
            return String(format: "%02d:%02d:%02d.%03d", seconds / 3600, seconds / 60 % 60, seconds % 60, ms % 1000)
        }
        let section = String(localized: "mtSection")
        let speaker = String(localized: "mtSpeaker")
        let lines = try result.phrases.sorted { $0.offsetMilliseconds < $1.offsetMilliseconds }.map { phrase in
            guard (0...Int(Int32.max)).contains(phrase.offsetMilliseconds),
                  (0...Int(Int32.max)).contains(phrase.durationMilliseconds), phrase.speaker >= 0 else {
                throw OpenAIError.invalidResponse
            }
            let start = offset * 1000 + phrase.offsetMilliseconds
            let range = timestamp(start) + "–" + timestamp(start + phrase.durationMilliseconds)
            return "[\(range)] \(section) \(timestamp(offset * 1000)) · \(speaker) \(phrase.speaker): \(phrase.text)"
        }
        return lines.joined(separator: "\n")
    }
}
