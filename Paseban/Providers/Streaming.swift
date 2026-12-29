import Foundation

struct Turn: Sendable {
    var role: String
    var text: String
    var files: [Attachment] = []
}

struct Prompt: Sendable {
    var model: String
    var messages: [Turn]
    var system: String = ""
    var imageOutput = false
    func chat(ollama: Bool = false) -> [Object] {
        var all = messages.map { ollama ? $0.ollama() : $0.openAI() }
        if !system.isEmpty { all.insert(["role":"system","content":system], at:0) }
        return all
    }
}

enum Chunk: Sendable, Equatable {
    case text(String), image(Data), remote(URL), usage(Int?, Int?), done
}

struct EventParser {
    private var parts: [String] = []
    mutating func consume(_ line: String) -> String? {
        if line.isEmpty {
            guard !parts.isEmpty else { return nil }
            defer { parts.removeAll(keepingCapacity: true) }
            return parts.joined(separator:"\n")
        }
        guard line.hasPrefix("data:") else { return nil }
        var fragment = line.dropFirst(5)
        if fragment.first == " " { fragment = fragment.dropFirst() }
        parts.append(String(fragment))
        return nil
    }
}

extension Endpoint {
    static func read(_ request: URLRequest, sse: Bool,
                     decode: @Sendable (Object) throws -> [Chunk],
                     emit: @Sendable (Chunk) async -> Void) async throws {
        var request = request
        request.setValue(sse ? "text/event-stream" : "application/x-ndjson", forHTTPHeaderField:"Accept")
        let (bytes, response) = try await session.bytes(for: request)
        defer { bytes.task.cancel() }
        try check(response)
        var parser = EventParser()
        var visible = false
        var ended = false
        var buffer = Data()
        var lastWasCR = false
        for try await byte in bytes {
            if lastWasCR && byte == 10 { lastWasCR = false; continue }
            lastWasCR = byte == 13
            guard byte == 10 || byte == 13 else {
                guard buffer.count < 48_000_000 else { throw ClientError.invalidResponse }
                buffer.append(byte)
                continue
            }
            let line = String(decoding: buffer, as: UTF8.self)
            buffer.removeAll(keepingCapacity: true)
            try Task.checkCancellation()
            guard let payload = sse ? parser.consume(line) : line, !payload.isEmpty else { continue }
            if payload == "[DONE]" { ended = true; break }
            guard let json = try JSONSerialization.jsonObject(with: Data(payload.utf8)) as? Object,
                  json["error"] == nil else { throw ClientError.invalidResponse }
            for event in try decode(json) {
                if case .text(let value) = event, !value.isEmpty { visible = true }
                if case .image = event { visible = true }
                if case .remote = event { visible = true }
                if case .done = event { ended = true }
                else { await emit(event) }
            }
            if ended { break }
        }
        try Task.checkCancellation()
        guard ended else { throw ClientError.interrupted }
        guard visible else { throw ClientError.invalidResponse }
    }
}

extension OpenAICompatProvider {
    static func decode(_ json: Object) throws -> [Chunk] {
        var result: [Chunk] = []
        if let choice = (json["choices"] as? [Object])?.first {
            if choice["finish_reason"] as? String == "error" { throw ClientError.invalidResponse }
            let delta = (choice["delta"] ?? choice["message"]) as? Object ?? [:]
            result += ImageResponse.chunks(delta["images"] as? [Object] ?? [])
            if let text = delta["content"] as? String { result.append(.text(text)) }
            if let parts = delta["content"] as? [Object] {
                result += ImageResponse.chunks(parts.filter { ($0["type"] as? String)?.contains("image") == true })
                for item in parts { if let text = item["text"] as? String { result.append(.text(text)) } }
            }
        }
        if let usage = json["usage"] as? Object {
            result.append(.usage(usage["prompt_tokens"] as? Int,usage["completion_tokens"] as? Int))
        }
        return result
    }

    func stream(_ input: Prompt, emit: @Sendable (Chunk) async -> Void) async throws {
        if input.model.hasPrefix("gpt-image-") || input.model.hasPrefix("dall-e-") {
            try await generate(input, emit:emit)
            return
        }
        var body: Object = ["model":input.model, "messages":input.chat(), "stream":true,
                            "stream_options":["include_usage":true]]
        if input.imageOutput { body["modalities"] = ["image","text"] }
        do {
            try await Endpoint.read(api.request("chat/completions",body), sse:true, decode:Self.decode, emit:emit)
        } catch ClientError.http(let code) where code == 400 || code == 422 {
            body.removeValue(forKey:"stream_options")
            try await Endpoint.read(api.request("chat/completions",body), sse:true, decode:Self.decode, emit:emit)
        }
    }
}

extension OllamaProvider {
    static func decode(_ json: Object) -> [Chunk] {
        var result: [Chunk] = []
        if let text = (json["message"] as? Object)?["content"] as? String { result.append(.text(text)) }
        if let value = json["image"] as? String, let image = ImageResponse.decode(value) { result.append(image) }
        if json["done"] as? Bool == true {
            result.append(.usage(json["prompt_eval_count"] as? Int,json["eval_count"] as? Int))
            result.append(.done)
        }
        return result
    }

    func stream(_ input: Prompt, emit: @Sendable (Chunk) async -> Void) async throws {
        let body: Object = ["model":input.model, "messages":input.chat(ollama:true), "stream":true]
        try await Endpoint.read(api.request("chat",body), sse:false, decode:Self.decode, emit:emit)
    }
}

extension AnthropicProvider {
    static func decode(_ json: Object) -> [Chunk] {
        var result: [Chunk] = []
        if let delta = json["delta"] as? Object, let text = delta["text"] as? String { result.append(.text(text)) }
        if let usage = ((json["message"] as? Object)?["usage"] ?? json["usage"]) as? Object {
            result.append(.usage(usage["input_tokens"] as? Int,usage["output_tokens"] as? Int))
        }
        if json["type"] as? String == "message_stop" { result.append(.done) }
        return result
    }

    func stream(_ input: Prompt, emit: @Sendable (Chunk) async -> Void) async throws {
        var body: Object = ["model":input.model,"messages":input.messages.map { $0.anthropic() },
                            "max_tokens":4096,"stream":true]
        if !input.system.isEmpty { body["system"] = input.system }
        try await Endpoint.read(api.request("messages",body,claude:true), sse:true, decode:Self.decode, emit:emit)
    }
}
