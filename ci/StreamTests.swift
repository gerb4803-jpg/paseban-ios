import Foundation
import SwiftData

@main
struct StreamTests {
    @MainActor static func main() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly:true)
        let container = try ModelContainer(for:Service.self,Engine.self,Conversation.self,Persona.self,UsageRecord.self,configurations:config)
        let db = container.mainContext
        let service = Service("Test","https://example.com/v1")
        db.insert(service)
        let engine = Engine("test",service:service)
        db.insert(engine)
        precondition(Target(engine) == nil)
        engine.enabled = true
        try db.save()
        precondition(Target(engine)?.code == "test")
        precondition(service.engines.count == 1)
        let persona = Persona("Brief","Keep it short.")
        db.insert(persona)
        let chat = ChatSession()
        chat.db = db
        chat.persona = persona.uuid
        chat.instructions = "In Indonesian."
        chat.lines = [Line(user:true,text:"What is a triangle?"),Line(user:false,text:"Three sides.",model:"test",input:8,output:3,duration:0.5)]
        chat.persist()
        let rows = try db.fetch(FetchDescriptor<Conversation>())
        precondition(rows.count == 1 && rows[0].searchable.contains("triangle"))
        let reopened = ChatSession()
        reopened.db = db
        reopened.open(rows[0])
        precondition(reopened.lines == chat.lines)
        precondition(reopened.system.contains("Keep it short.") && reopened.system.contains("In Indonesian."))
        let exported = MarkdownExport(rows[0].title,reopened.lines).body
        precondition(exported.contains("Three sides.") && !exported.contains("Keep it short."))
        let last = reopened.lines[1]
        db.insert(UsageRecord(last))
        try db.save()
        let stats = try db.fetch(FetchDescriptor<UsageRecord>())
        precondition(stats.first?.output == 3)
        reopened.pending = last.id
        reopened.stop()
        precondition(reopened.pending == nil && reopened.lines.last?.issue != nil)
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
