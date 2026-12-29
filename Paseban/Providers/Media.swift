import Foundation

struct Attachment: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var text = ""
    var images: [Data] = []
}

extension Turn {
    var fullText: String {
        ([text] + files.filter { !$0.text.isEmpty }.map { "[\($0.name)]\n\($0.text)" }).joined(separator:"\n\n")
    }

    func openAI() -> Object {
        let images = files.flatMap(\.images)
        if images.isEmpty { return ["role":role, "content":fullText] }
        var blocks: [Object] = [["type":"text","text":fullText]]
        for image in images {
            blocks.append(["type":"image_url", "image_url":["url":"data:image/jpeg;base64," + image.base64EncodedString()]])
        }
        return ["role":role, "content":blocks]
    }

    func ollama() -> Object {
        var item: Object = ["role":role, "content":fullText]
        let images = files.flatMap(\.images).map { $0.base64EncodedString() }
        if !images.isEmpty { item["images"] = images }
        return item
    }

    func anthropic() -> Object {
        var blocks: [Object] = files.flatMap(\.images).map { bytes in
            ["type":"image", "source":["type":"base64", "media_type":"image/jpeg", "data":bytes.base64EncodedString()]]
        }
        blocks.append(["type":"text", "text":fullText])
        return ["role":role, "content":blocks]
    }
}

enum ImageResponse {
    static func decode(_ value: String) -> Chunk? {
        if value.hasPrefix("https://"), let url = URL(string:value), url.user == nil, url.password == nil {
            return .remote(url)
        }
        let raw = value.hasPrefix("data:image/") ? value.split(separator:",", maxSplits:1).last.map(String.init) : value
        guard let raw, raw.count <= 44_000_000, let bytes = Data(base64Encoded:raw), !bytes.isEmpty else { return nil }
        return .image(bytes)
    }

    static func chunks(_ items: [Object]) -> [Chunk] {
        items.compactMap { item in
            if let nested = item["image_url"] as? Object, let url = nested["url"] as? String { return decode(url) }
            for key in ["b64_json","image_url","url","data"] {
                if let value = item[key] as? String { return decode(value) }
            }
            return nil
        }
    }
}

extension OpenAICompatProvider {
    func generate(_ input: Prompt, emit: @Sendable (Chunk) async -> Void) async throws {
        guard let prompt = input.messages.last else { throw ClientError.invalidResponse }
        let images = prompt.files.flatMap(\.images)
        let description = [input.system, prompt.fullText].filter { !$0.isEmpty }.joined(separator:"\n\n")
        var request: URLRequest
        if images.isEmpty {
            var body: Object = ["model":input.model,"prompt":description,"n":1]
            if input.model.hasPrefix("dall-e") { body["response_format"] = "b64_json" }
            request = try api.request("images/generations",body)
        } else {
            let boundary = UUID().uuidString
            var body = Data()
            func write(_ value: String) { body.append(Data(value.utf8)) }
            for (name,value) in [("model",input.model),("prompt",description)] {
                write("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
            }
            for (i,image) in images.enumerated() {
                let field = images.count == 1 ? "image" : "image[]"
                write("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(field)\"; filename=\"image\(i).jpg\"\r\nContent-Type: image/jpeg\r\n\r\n")
                body.append(image)
                write("\r\n")
            }
            write("--\(boundary)--\r\n")
            request = try api.request("images/edits")
            request.httpMethod = "POST"
            request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField:"Content-Type")
            request.httpBody = body
        }
        let response = try await Endpoint.fetch(request)
        let results = ImageResponse.chunks(response["data"] as? [Object] ?? [])
        guard !results.isEmpty else { throw ClientError.invalidResponse }
        for result in results { await emit(result) }
        if let usage = response["usage"] as? Object {
            await emit(.usage(usage["input_tokens"] as? Int,usage["output_tokens"] as? Int))
        }
    }
}
