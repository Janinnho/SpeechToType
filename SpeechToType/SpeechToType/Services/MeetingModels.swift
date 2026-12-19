import Foundation
import Speech

/// One batch model per configured speech service. Never put endpoints in menu labels.
struct MeetingSpeech: Equatable {
    let provider: SpeechModelProvider
    let model: String
    private let endpoint: String
    private let version: String

    var title: String {
        let name = model.isEmpty ? String(localized: "mtServerDefault") : model
        return provider.displayName + " · " + name
    }

    var speakers: MeetingSpeakers? {
        MeetingSpeakers(provider: provider, model: model, endpoint: endpoint, version: version)
    }

    static func validServer(_ address: String) -> Bool {
        guard let url = URLComponents(string: address), let host = url.host, !host.isEmpty,
              let scheme = url.scheme?.lowercased() else { return false }
        return ["http", "https"].contains(scheme)
    }

    init?(provider: SpeechModelProvider, configured: Bool, model: String = "",
          endpoint: String = "", version: String = "") {
        guard configured else { return nil }
        self.provider = provider
        self.endpoint = endpoint
        self.version = version
        switch provider {
        case .openAI: self.model = TranscriptionModel.gptTranscribe.rawValue
        case .gemini: self.model = GeminiSpeechModel.transcribe.rawValue
        case .appleSpeech: self.model = model
        case .local:
            guard Self.validServer(endpoint), !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            self.model = model
        case .azureFoundry:
            guard Self.validServer(endpoint), !version.isEmpty else { return nil }
            self.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    static func option(_ provider: SpeechModelProvider, settings: AppSettings) -> Self? {
        func present(_ key: String) -> Bool { !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        switch provider {
        case .openAI: return Self(provider: provider, configured: present(settings.apiKey))
        case .gemini: return Self(provider: provider, configured: present(settings.geminiApiKey))
        case .local:
            return Self(provider: provider, configured: true, model: settings.whisperServerModel,
                        endpoint: settings.whisperServerURL)
        case .azureFoundry:
            return Self(provider: provider, configured: present(settings.azureFoundryApiKey),
                        model: settings.azureFoundryModel, endpoint: settings.azureFoundryEndpoint.trimmingCharacters(in: .whitespacesAndNewlines),
                        version: settings.azureFoundryApiVersion.trimmingCharacters(in: .whitespacesAndNewlines))
        case .appleSpeech:
            guard let recognizer = SFSpeechRecognizer(), recognizer.supportsOnDeviceRecognition else { return nil }
            return Self(provider: provider, configured: true, model: recognizer.locale.identifier)
        }
    }

    func validate(current: MeetingSpeech?, diarize: Bool) throws {
        guard self == current, !diarize || speakers != nil else { throw MeetingError("mtChanged") }
    }
}

struct MeetingText {
    let selection: ChatModelSelection
    let config: ChatProviderConfig

    func request(_ text: String, instructions: String) -> ChatRequest {
        ChatRequest(messages: [ChatMessage(role: .user, content: text)], model: selection,
                    instructions: instructions, config: config)
    }

    static func options(_ settings: AppSettings) -> [ChatModelSelection] {
        TextProcessingProvider.allCases.flatMap { provider -> [ChatModelSelection] in
            guard ChatModelCatalog.isConfigured(provider, settings: settings) else { return [] }
            let local = settings.selectedOllamaModel
            if provider == .ollama && (!MeetingSpeech.validServer(settings.ollamaServerURL)
                || local.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) { return [] }
            return ChatModelCatalog.models(for: provider, ollamaModels: [local])
        }
    }
}

struct MeetingJob {
    let speech: MeetingSpeech
    let diarize: Bool

    var seconds: Int { [.appleSpeech, .gemini, .azureFoundry].contains(speech.provider) ? 45 : 300 }

    func process(_ file: URL, offset: Int,
                 send: (URL, MeetingSpeech, Bool, Int) async throws -> String) async throws -> (String, Bool) {
        return try await MeetingProcessing.processPart(file, offset: offset, seconds: seconds) { part in
            try await send(part, speech, diarize, offset)
        }
    }
}
