import Foundation

@main
struct StreamTests {
    static func main() throws {
        var parser = EventParser()
        precondition(parser.consume(": ping") == nil)
        precondition(parser.consume("event: message") == nil)
        precondition(parser.consume("data: first") == nil)
        precondition(parser.consume("data: second") == nil)
        precondition(parser.consume("") == "first\nsecond")
        precondition(parser.consume("data:[DONE]") == nil)
        precondition(parser.consume("") == "[DONE]")
        let delta = try OpenAICompatProvider.decode(["choices":[["delta":["content":"Halo"]]]])
        precondition(delta == [.text("Halo")])
        precondition(OllamaProvider.decode(["done":true,"eval_count":2]) == [.usage(nil,2),.done])
        precondition(AnthropicProvider.decode(["type":"message_stop"]) == [.done])
        let local = try Endpoint("http://192.168.1.15:11434/api", "")
        let request = try local.request("chat")
        precondition(request.url?.path == "/api/chat")
        precondition((try? Endpoint("http://192.168.1.15:11434/api", "fixture")) == nil)
        precondition((try? Endpoint("http://example.com", "")) == nil)
        let attachment = Attachment(name:"scan",images:[Data([1,2,3])])
        let turn = Turn(role:"user",text:"read",files:[attachment])
        precondition((turn.ollama()["images"] as? [String]) == ["AQID"])
        precondition((turn.openAI()["content"] as? [Object])?.count == 2)
        precondition((turn.anthropic()["content"] as? [Object])?.count == 2)
        precondition(ImageResponse.decode("data:image/png;base64,AQID") == .image(Data([1,2,3])))
        let listing = Listing(["id":"sample","architecture":["input_modalities":["image","file"]],"supported_parameters":["tools"]])
        precondition(listing?.flags == ["vision","file","tools"])
    }
}
