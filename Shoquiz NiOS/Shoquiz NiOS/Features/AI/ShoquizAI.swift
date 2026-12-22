import Foundation
import Security

#if canImport(FoundationModels)
import FoundationModels
#endif

enum ShoquizAIModel: String, CaseIterable, Identifiable {
    case none = "none"
    case appleFoundationModelsV1 = "apple/foundation-models-v1"
    case appleFoundationModels3Core = "apple/foundation-models-3-core"
    case appleFoundationModels3CoreAdvanced = "apple/foundation-models-3-core-advanced"
    case appleFoundationModels3Cloud = "apple/foundation-models-3-cloud"
    case openAI = "custom/openai"
    case gemini = "custom/gemini"
    case anthropic = "custom/anthropic"

    static let storageKey = "shoquizAIModel"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "No AI model"
        case .appleFoundationModelsV1: return "AFM V1"
        case .appleFoundationModels3Core: return "AFM 3 Core"
        case .appleFoundationModels3CoreAdvanced: return "AFM 3 Core Advanced"
        case .appleFoundationModels3Cloud: return "AFM 3 Cloud"
        case .openAI: return "OpenAI"
        case .gemini: return "Gemini"
        case .anthropic: return "Anthropic"
        }
    }

    var isAvailable: Bool {
        if self == .none { return false }
        if let provider = customProvider {
            if #available(iOS 16.0, macOS 13.0, *) {
                return ShoquizAdvancedProviderConfiguration.isConfigured(for: provider)
            }
            return false
        }

        #if canImport(FoundationModels)
        switch self {
        case .appleFoundationModelsV1:
            if #available(iOS 26.0, macOS 26.0, *), !isIOS27OrLater {
                return SystemLanguageModel.default.availability == .available
            }
        case .appleFoundationModels3Core:
            if #available(iOS 27.0, macOS 27.0, *) {
                let model = SystemLanguageModel.default
                return model.availability == .available && model.variant == .core3
            }
        case .appleFoundationModels3CoreAdvanced:
            if #available(iOS 27.0, macOS 27.0, *) {
                let model = SystemLanguageModel.default
                return model.availability == .available && model.variant == .coreAdvanced3
            }
        case .appleFoundationModels3Cloud:
            if #available(iOS 27.0, macOS 27.0, *) {
                return PrivateCloudComputeLanguageModel().availability == .available
            }
        default:
            break
        }
        #endif
        return false
    }

    var customProvider: ShoquizAIProvider? {
        switch self {
        case .openAI: return .openAI
        case .gemini: return .gemini
        case .anthropic: return .anthropic
        default: return nil
        }
    }

    var isSelectable: Bool {
        self == .none || isAvailable
    }

    var availabilityMessage: String? {
        if isAvailable { return nil }
        switch self {
        case .none:
            return "AI is turned off."
        case .appleFoundationModelsV1:
            return isIOS26OrLater
                ? "Apple Intelligence is unavailable on this device."
                : "Requires iOS 26 and a device that supports Apple Intelligence."
        case .appleFoundationModels3Core:
            if !isIOS27OrLater { return "Requires iOS 27 and a device that supports Apple Intelligence." }
            if #available(iOS 27.0, macOS 27.0, *), SystemLanguageModel.default.variant == .coreAdvanced3 {
                return "This device uses AFM 3 Core Advanced."
            }
            return "Apple Intelligence is unavailable on this device."
        case .appleFoundationModels3CoreAdvanced:
            if !isIOS27OrLater { return "Requires iOS 27 and a supported A19 Pro or later device." }
            if #available(iOS 27.0, macOS 27.0, *), SystemLanguageModel.default.variant == .core3 {
                return "Requires a supported A19 Pro or later device."
            }
            return "Apple Intelligence is unavailable on this device."
        case .appleFoundationModels3Cloud:
            return isIOS27OrLater
                ? "Requires Apple to enable Private Cloud Compute for this app and device."
                : "Requires iOS 27, Apple Intelligence, and Private Cloud Compute."
        case .openAI, .gemini, .anthropic:
            return "Configure an API key and model ID in Advanced Providers."
        }
    }

    private var isIOS26OrLater: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    private var isIOS27OrLater: Bool {
        if #available(iOS 27.0, *) { return true }
        return false
    }

    static var defaultModel: ShoquizAIModel {
        #if canImport(FoundationModels)
        if #available(iOS 27.0, macOS 27.0, *),
           SystemLanguageModel.default.availability == .available {
            return SystemLanguageModel.default.variant == .coreAdvanced3
                ? .appleFoundationModels3CoreAdvanced
                : .appleFoundationModels3Core
        }
        if #available(iOS 26.0, macOS 26.0, *),
           SystemLanguageModel.default.availability == .available { return .appleFoundationModelsV1 }
        #endif
        return .none
    }

    static var selectedModel: ShoquizAIModel {
        if let raw = UserDefaults.standard.string(forKey: storageKey),
           let stored = ShoquizAIModel(rawValue: raw),
           stored.isSelectable {
            return stored
        }
        return defaultModel
    }
}

enum ShoquizAIProvider: String, CaseIterable, Identifiable {
    case openAI = "openai"
    case gemini = "gemini"
    case anthropic = "anthropic"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .openAI: return "OpenAI"
        case .gemini: return "Gemini"
        case .anthropic: return "Anthropic"
        }
    }
}

enum ShoquizAdvancedProviderConfiguration {
    private static let modelKeyPrefix = "shoquizAI.advancedProvider.model."

    static func modelID(for provider: ShoquizAIProvider) -> String? {
        guard let value = UserDefaults.standard.string(forKey: modelKeyPrefix + provider.rawValue)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        return value
    }

    static func isConfigured(for provider: ShoquizAIProvider) -> Bool {
        guard modelID(for: provider) != nil else { return false }
        do {
            return try APIKeychain.load(account: provider.rawValue) != nil
        } catch {
            return false
        }
    }

    static func apiKey(for provider: ShoquizAIProvider) throws -> String {
        guard let key = try APIKeychain.load(account: provider.rawValue), !key.isEmpty else {
            throw ShoquizAIError.requestFailed("Add an API key for \(provider.title) in Advanced Providers.")
        }
        return key
    }

    static func save(provider: ShoquizAIProvider, modelID: String, apiKey: String) throws {
        let cleanedModelID = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedModelID.isEmpty else {
            throw ShoquizProviderConfigurationError.missingModelID
        }

        let cleanedAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanedAPIKey.isEmpty {
            try APIKeychain.save(cleanedAPIKey, account: provider.rawValue)
        } else if try APIKeychain.load(account: provider.rawValue) == nil {
            throw ShoquizProviderConfigurationError.missingAPIKey
        }
        UserDefaults.standard.set(cleanedModelID, forKey: modelKeyPrefix + provider.rawValue)
    }

    static func remove(provider: ShoquizAIProvider) throws {
        try APIKeychain.remove(account: provider.rawValue)
        UserDefaults.standard.removeObject(forKey: modelKeyPrefix + provider.rawValue)
    }
}

private enum ShoquizProviderConfigurationError: LocalizedError {
    case missingAPIKey
    case missingModelID
    case keychain(OSStatus)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey: return "Enter an API key before saving this provider."
        case .missingModelID: return "Enter the model ID from your provider before saving."
        case .keychain: return "Shoquiz couldn't securely save or read this API key."
        }
    }
}

private enum APIKeychain {
    private static let service = Bundle.main.bundleIdentifier ?? "com.shoquiz.ai-provider-keys"

    static func load(account: String) throws -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else {
            throw ShoquizProviderConfigurationError.keychain(status)
        }
        return value
    }

    static func save(_ value: String, account: String) throws {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [kSecValueData as String: data]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var newItem = query
            newItem[kSecValueData as String] = data
            newItem[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(newItem as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw ShoquizProviderConfigurationError.keychain(addStatus)
            }
        } else if updateStatus != errSecSuccess {
            throw ShoquizProviderConfigurationError.keychain(updateStatus)
        }
    }

    static func remove(account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw ShoquizProviderConfigurationError.keychain(status)
        }
    }
}

struct ShoquizAIMessage {
    enum Role: String {
        case user
        case assistant
    }

    let role: Role
    let text: String
}

enum ShoquizAIError: LocalizedError {
    case modelUnavailable(String)
    case invalidResponse
    case requestFailed(String)

    var errorDescription: String? {
        switch self {
        case .modelUnavailable(let reason): return reason
        case .invalidResponse: return "The AI model returned an unreadable response. Try again."
        case .requestFailed(let message): return message
        }
    }
}

enum ShoquizAI {
    static var isAvailable: Bool {
        if #available(iOS 16.0, macOS 13.0, *) { return selectedModel.isAvailable }
        return false
    }

    static var selectedModel: ShoquizAIModel { ShoquizAIModel.selectedModel }

    static func complete(
        system: String,
        prompt: String,
        history: [ShoquizAIMessage] = []
    ) async throws -> String {
        let model = selectedModel
        let recentHistory = Array(history.suffix(16))
        guard model.isAvailable else {
            throw ShoquizAIError.modelUnavailable(
                model.availabilityMessage ?? "This AI model is unavailable. Choose another model in Settings."
            )
        }

        if let provider = model.customProvider {
            return try await completeWithCustomProvider(
                provider: provider,
                system: system,
                prompt: prompt,
                history: recentHistory
            )
        }

        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            return try await completeWithAppleModel(
                model: model,
                system: system,
                prompt: prompt,
                history: recentHistory
            )
        }
        throw ShoquizAIError.modelUnavailable("Apple Foundation Models require iOS 26 or later.")
        #else
        throw ShoquizAIError.modelUnavailable("Apple Foundation Models are not included in this build.")
        #endif
    }

    static func completeJSON<T: Decodable>(
        _ type: T.Type,
        system: String,
        prompt: String,
        history: [ShoquizAIMessage] = []
    ) async throws -> T {
        let response = try await complete(
            system: system + "\nReturn only valid JSON. Do not wrap it in Markdown fences or add commentary.",
            prompt: prompt,
            history: history
        )
        guard let objectText = jsonObject(in: response),
              let data = objectText.data(using: .utf8),
              let result = try? JSONDecoder().decode(type, from: data) else {
            throw ShoquizAIError.invalidResponse
        }
        return result
    }

    private static func completeWithCustomProvider(
        provider: ShoquizAIProvider,
        system: String,
        prompt: String,
        history: [ShoquizAIMessage]
    ) async throws -> String {
        guard let modelID = ShoquizAdvancedProviderConfiguration.modelID(for: provider) else {
            throw ShoquizAIError.requestFailed("Add a model ID for \(provider.title) in Advanced Providers.")
        }
        let apiKey = try ShoquizAdvancedProviderConfiguration.apiKey(for: provider)
        var request: URLRequest
        var responseParser: (Data) throws -> String

        switch provider {
        case .openAI:
            request = URLRequest(url: URL(string: "https://api.openai.com/v1/chat/completions")!, timeoutInterval: 90)
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            var messages: [[String: String]] = [["role": "system", "content": system]]
            messages += history.map { ["role": $0.role.rawValue, "content": $0.text] }
            messages.append(["role": "user", "content": prompt])
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": modelID,
                "messages": messages,
                "max_completion_tokens": 4096
            ])
            responseParser = { data in
                guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let choices = root["choices"] as? [[String: Any]],
                      let message = choices.first?["message"] as? [String: Any],
                      let text = providerText(message["content"]), !text.isEmpty else {
                    throw ShoquizAIError.invalidResponse
                }
                return text
            }

        case .gemini:
            let geminiModelID = modelID.hasPrefix("models/")
                ? String(modelID.dropFirst("models/".count))
                : modelID
            var components = URLComponents()
            components.scheme = "https"
            components.host = "generativelanguage.googleapis.com"
            components.path = "/v1beta/models/\(geminiModelID):generateContent"
            guard let url = components.url else { throw ShoquizAIError.invalidResponse }
            request = URLRequest(url: url, timeoutInterval: 90)
            request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
            var contents = history.map { message in
                ["role": message.role == .assistant ? "model" : "user", "parts": [["text": message.text]]]
            }
            contents.append(["role": "user", "parts": [["text": prompt]]])
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "systemInstruction": ["parts": [["text": system]]],
                "contents": contents
            ])
            responseParser = { data in
                guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let candidates = root["candidates"] as? [[String: Any]],
                      let content = candidates.first?["content"] as? [String: Any],
                      let text = providerText(content["parts"]), !text.isEmpty else {
                    throw ShoquizAIError.invalidResponse
                }
                return text
            }

        case .anthropic:
            request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!, timeoutInterval: 90)
            request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            var messages = history.map { message in
                ["role": message.role.rawValue, "content": message.text]
            }
            messages.append(["role": "user", "content": prompt])
            request.httpBody = try JSONSerialization.data(withJSONObject: [
                "model": modelID,
                "max_tokens": 4096,
                "system": system,
                "messages": messages
            ])
            responseParser = { data in
                guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let text = providerText(root["content"]), !text.isEmpty else {
                    throw ShoquizAIError.invalidResponse
                }
                return text
            }
        }

        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ShoquizAIError.requestFailed("\(provider.title) returned an invalid response.")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw ShoquizAIError.requestFailed("\(provider.title) request failed (HTTP \(http.statusCode)). Check the API key and model ID.")
        }
        return try responseParser(data)
    }

    private static func providerText(_ value: Any?) -> String? {
        if let string = value as? String { return string }
        guard let parts = value as? [[String: Any]] else { return nil }
        let strings = parts.compactMap { $0["text"] as? String }
        return strings.isEmpty ? nil : strings.joined()
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, macOS 26.0, *)
    private static func completeWithAppleModel(
        model: ShoquizAIModel,
        system: String,
        prompt: String,
        history: [ShoquizAIMessage]
    ) async throws -> String {
        let fullPrompt = conversationPrompt(prompt, history: history)
        let session: LanguageModelSession

        switch model {
        case .appleFoundationModels3Cloud:
            if #available(iOS 27.0, macOS 27.0, *) {
                session = LanguageModelSession(
                    model: PrivateCloudComputeLanguageModel(),
                    instructions: system
                )
            } else {
                throw ShoquizAIError.modelUnavailable("AFM 3 Cloud requires iOS 27 or later.")
            }
        case .appleFoundationModelsV1, .appleFoundationModels3Core, .appleFoundationModels3CoreAdvanced:
            if #available(iOS 26.0, macOS 26.0, *) {
                session = LanguageModelSession(
                    model: SystemLanguageModel.default,
                    instructions: system
                )
            } else {
                throw ShoquizAIError.modelUnavailable("Apple Foundation Models require iOS 26 or later.")
            }
        default:
            throw ShoquizAIError.invalidResponse
        }

        do {
            let response = try await session.respond(to: fullPrompt)
            return response.content
        } catch {
            if #available(iOS 27.0, macOS 27.0, *),
               (model == .appleFoundationModels3Core || model == .appleFoundationModels3CoreAdvanced),
               let modelError = error as? LanguageModelError,
               case .rateLimited = modelError {
                let cloudModel = PrivateCloudComputeLanguageModel()
                guard cloudModel.availability == .available else { throw error }
                let fallbackSession = LanguageModelSession(
                    model: cloudModel,
                    instructions: system
                )
                let fallbackResponse = try await fallbackSession.respond(to: fullPrompt)
                return fallbackResponse.content
            }
            throw error
        }
    }
    #endif

    private static func conversationPrompt(_ prompt: String, history: [ShoquizAIMessage]) -> String {
        guard !history.isEmpty else { return prompt }
        let transcript = history.map { message in
            let speaker = message.role == .user ? "Student" : "Assistant"
            return "\(speaker):\n\(message.text)"
        }.joined(separator: "\n\n")
        return "Previous conversation:\n\(transcript)\n\nCurrent message:\n\(prompt)"
    }

    private static func jsonObject(in text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("{") && trimmed.hasSuffix("}") { return trimmed }
        guard let start = trimmed.firstIndex(of: "{"),
              let end = trimmed.lastIndex(of: "}"), start <= end else { return nil }
        return String(trimmed[start...end])
    }
}
