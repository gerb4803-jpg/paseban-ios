import Foundation
import SwiftData

@Model
final class Service {
    @Attribute(.unique) var uuid: UUID
    var name: String
    var address: String
    var adapter: String
    @Relationship(deleteRule: .cascade, inverse: \Engine.service) var engines: [Engine] = []

    init(_ name: String, _ address: String, _ adapter: String = "OpenAI") {
        self.uuid = UUID()
        self.name = name
        self.address = address
        self.adapter = adapter
    }
}

@Model
final class Engine {
    @Attribute(.unique) var uuid: UUID
    var code: String
    var flags: [String]
    var enabled: Bool
    var service: Service?
    var label: String { "\(code) · \(service?.name ?? "")" }

    init(_ code: String, flags: [String] = [], service: Service) {
        self.uuid = UUID()
        self.code = code
        self.flags = flags
        self.enabled = false
        self.service = service
    }
}

enum Presets {
    @MainActor static func install(in db: ModelContext) throws {
        guard !UserDefaults.standard.bool(forKey: "installedPresets") else { return }
        if try db.fetchCount(FetchDescriptor<Service>()) == 0 {
            let items = [
                Service("OpenRouter", "https://openrouter.ai/api/v1"),
                Service("Groq", "https://api.groq.com/openai/v1"),
                Service("Google Gemini", "https://generativelanguage.googleapis.com/v1beta/openai"),
                Service("Ollama Cloud", "https://ollama.com/api", "Ollama"),
                Service("Anthropic", "https://api.anthropic.com/v1", "Anthropic"),
                Service("OpenAI", "https://api.openai.com/v1"),
                Service("Mistral", "https://api.mistral.ai/v1"),
                Service("DeepSeek", "https://api.deepseek.com/v1"),
                Service("Together", "https://api.together.xyz/v1"),
                Service("Local Ollama", "", "Ollama"),
                Service("LM Studio", "")
            ]
            for service in items { db.insert(service) }
            try db.save()
        }
        UserDefaults.standard.set(true, forKey: "installedPresets")
    }
}

extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
