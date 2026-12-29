import Foundation

enum Capability: String, CaseIterable, Sendable {
    case vision, audio, file, reasoning, tools, imageOutput
    var title: String {
        switch self {
        case .vision: String(localized: "Vision")
        case .audio: String(localized: "Audio")
        case .file: String(localized: "Files")
        case .reasoning: String(localized: "Reasoning")
        case .tools: String(localized: "Tools")
        case .imageOutput: String(localized: "Image output")
        }
    }
}

struct Listing: Sendable {
    let code: String
    let flags: [String]
    init?(_ row: Object) {
        guard let id = (row["id"] ?? row["name"]) as? String, !id.isEmpty else { return nil }
        code = id
        let arch = row["architecture"] as? Object ?? row
        let input = arch["input_modalities"] as? [String] ?? []
        let output = arch["output_modalities"] as? [String] ?? []
        let caps = row["capabilities"] as? Object ?? [:]
        let names = (row["capabilities"] as? [String] ?? []) + (row["supported_parameters"] as? [String] ?? [])
        func has(_ aliases: String...) -> Bool {
            aliases.contains { key in
                names.contains(key) || (caps[key] as? Bool == true) ||
                (caps[key] as? Object)?["supported"] as? Bool == true
            }
        }
        var result: [Capability] = []
        if id.hasPrefix("gpt-image-") || input.contains("image") || has("vision","image_input") { result.append(.vision) }
        if input.contains("audio") || output.contains("audio") || has("audio") { result.append(.audio) }
        if input.contains("file") || has("file","pdf_input","document") { result.append(.file) }
        if has("thinking","reasoning","reasoning_effort","reasoning_efforts") { result.append(.reasoning) }
        if has("tools","function_calling","tool_choice") { result.append(.tools) }
        if output.contains("image") || has("image_output","image_generation") || id.hasPrefix("gpt-image-") || id.hasPrefix("dall-e-") { result.append(.imageOutput) }
        flags = result.map(\.rawValue)
    }
}

protocol ChatProvider: Sendable {
    static var id: String { get }
    init(_ endpoint: Endpoint)
    func models() async throws -> [Listing]
    func test(_ code: String) async throws
    func stream(_ input: Prompt, emit: @Sendable (Chunk) async -> Void) async throws
}

enum Registry {
    static let types: [any ChatProvider.Type] = [
        OpenAICompatProvider.self, OllamaProvider.self, AnthropicProvider.self
    ]
    static func make(_ type: String, _ url: String, _ key: String) throws -> any ChatProvider {
        guard let kind = types.first(where: { $0.id == type }) else { throw ClientError.endpoint }
        return try kind.init(Endpoint(url, key))
    }
}

struct OpenAICompatProvider: ChatProvider {
    static let id = "OpenAI"
    let api: Endpoint
    init(_ endpoint: Endpoint) { api = endpoint }

    func models() async throws -> [Listing] {
        let page = try await Endpoint.fetch(api.request("models"))
        guard let rows = page["data"] as? [Object] else { throw ClientError.invalidResponse }
        return rows.compactMap(Listing.init)
    }

    func test(_ code: String) async throws {
        let body: Object = ["model": code, "messages": [["role":"user","content":"Reply with OK only."]], "stream": false]
        let reply = try await Endpoint.fetch(api.request("chat/completions", body))
        guard let choices = reply["choices"] as? [Object], !choices.isEmpty else { throw ClientError.invalidResponse }
    }
}

struct OllamaProvider: ChatProvider {
    static let id = "Ollama"
    let api: Endpoint
    init(_ endpoint: Endpoint) { api = endpoint }

    func models() async throws -> [Listing] {
        let page = try await Endpoint.fetch(api.request("tags"))
        guard let rows = page["models"] as? [Object] else { throw ClientError.invalidResponse }
        var listings: [Listing] = []
        for var row in rows {
            try Task.checkCancellation()
            if let name = row["name"] as? String, row["capabilities"] == nil,
               let details = try? await Endpoint.fetch(api.request("show", ["model": name])) {
                row["capabilities"] = details["capabilities"]
            }
            if let item = Listing(row) { listings.append(item) }
        }
        return listings
    }

    func test(_ code: String) async throws {
        let reply = try await Endpoint.fetch(api.request("chat", [
            "model":code, "messages":[["role":"user","content":"Reply with OK only."]],
            "options":["num_predict":8], "stream":false
        ]))
        guard reply["message"] != nil else { throw ClientError.invalidResponse }
    }
}

struct AnthropicProvider: ChatProvider {
    static let id = "Anthropic"
    let api: Endpoint
    init(_ endpoint: Endpoint) { api = endpoint }

    func models() async throws -> [Listing] {
        var rows: [Listing] = []
        var seen = Set<String>()
        var request = try api.request("models", claude: true)
        while true {
            let page = try await Endpoint.fetch(request)
            guard let data = page["data"] as? [Object] else { throw ClientError.invalidResponse }
            rows += data.compactMap(Listing.init)
            guard page["has_more"] as? Bool == true, let last = page["last_id"] as? String,
                  seen.insert(last).inserted else { break }
            request.url = api.base.appendingPathComponent("models").appending(queryItems: [.init(name: "after_id", value: last)])
        }
        return rows
    }

    func test(_ code: String) async throws {
        let reply = try await Endpoint.fetch(api.request("messages", [
            "model":code, "messages":[["role":"user","content":"Reply with OK only."]], "max_tokens":8
        ], claude: true))
        guard reply["content"] != nil else { throw ClientError.invalidResponse }
    }
}
