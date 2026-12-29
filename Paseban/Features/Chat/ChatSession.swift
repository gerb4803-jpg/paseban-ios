import SwiftUI
import SwiftData

struct Line: Identifiable, Codable, Equatable {
    var id = UUID()
    var user: Bool
    var text: String
    var model = ""
    var files: [Attachment]?
    var images: [Data]?
    var remoteImages: [URL]?
    var issue: String?
    var input: Int?
    var output: Int?
    var duration: Double?
}

struct Target: Identifiable, Sendable {
    let id: UUID
    let name: String
    let code: String
    let url: String
    let adapter: String
    let keyID: UUID
    let flags: [String]

    @MainActor init?(_ model: Engine) {
        guard model.enabled, let service = model.service else { return nil }
        id = model.uuid
        name = model.label
        code = model.code
        url = service.address
        adapter = service.adapter
        keyID = service.uuid
        flags = model.flags
    }

    func run(_ prompt: Prompt, emit: @Sendable (Chunk) async -> Void) async throws {
        let provider = try Registry.make(adapter, url, Vault.read(keyID))
        try await provider.stream(prompt, emit: emit)
    }
}

@Observable @MainActor
final class ChatSession {
    var lines: [Line] = []
    var draft = ""
    var attachments: [Attachment] = []
    var pending: UUID?
    var notice = ""
    private var task: Task<Void,Never>?

    var comparing = false
    var db: ModelContext?
    private var started: Date?
    private func chain(after first: Target, needsVision: Bool) -> [Target] {
        guard !comparing, let db, let saved = UserDefaults.standard.string(forKey:"fallbackIDs"),
              !saved.isEmpty, let all = try? db.fetch(FetchDescriptor<Engine>()) else { return [first] }
        var result = [first]
        for id in saved.split(separator:",") {
            guard let engine = all.first(where: { $0.uuid.uuidString == String(id) }),
                  let next = Target(engine), !result.contains(where:{ $0.id == next.id }),
                  !needsVision || next.flags.contains("vision") else { continue }
            result.append(next)
        }
        return result
    }
    var conversation: Conversation?
    var persona: UUID?
    var instructions = ""

    var system: String {
        let people = try? db?.fetch(FetchDescriptor<Persona>())
        let role = people?.first(where: { $0.uuid == persona })?.prompt ?? ""
        let notes = UserDefaults.standard.string(forKey: "notes")?.clean ?? ""
        return [role, instructions.clean, notes.isEmpty ? "" : "User context:\n" + notes]
            .filter { !$0.isEmpty }.joined(separator:"\n\n")
    }

    func persist() {
        guard !comparing, let db, let first = lines.first else { return }
        do {
            let data = try JSONEncoder().encode(lines)
            let seed = first.text.split(whereSeparator: { $0.isWhitespace }).prefix(10).joined(separator:" ")
            let title = seed.isEmpty ? String(localized:"New chat") : String(seed.prefix(68)) + (first.text.count > 68 ? "…" : "")
            let row = conversation ?? Conversation(title:title)
            if conversation == nil { db.insert(row); conversation = row }
            if row.transcript == data && row.persona == persona && row.instructions == instructions { return }
            row.transcript = data
            row.searchable = lines.map(\.text).joined(separator:"\n")
            row.modified = Date()
            row.persona = persona
            row.instructions = instructions
            try db.save()
        } catch { notice = String(localized:"Could not save this conversation.") }
    }

    func open(_ row: Conversation) {
        do {
            if row.uuid == conversation?.uuid { return }
            let saved = try JSONDecoder().decode([Line].self,from:row.transcript)
            clear()
            conversation = row
            persona = row.persona
            instructions = row.instructions
            lines = saved
        } catch { notice = String(localized:"Could not read this conversation.") }
    }

    func clear() {
        stop()
        conversation = nil
        persona = nil
        instructions = ""
        attachments = []
        lines = []
        draft = ""
        notice = ""
    }

    func stop() {
        guard pending != nil else { return }
        task?.cancel()
        if let pending, let i = lines.firstIndex(where: { $0.id == pending }) {
            lines[i].duration = started.map { Date().timeIntervalSince($0) }
            lines[i].issue = String(localized: "Stopped")
        }
        pending = nil
        task = nil
        persist()
    }

    func send(to target: Target?, regenerate: Bool = false) {
        guard pending == nil else { return }
        guard let target else { notice = ClientError.noModel.localizedDescription; return }
        let inputs = regenerate ? (lines.dropLast().last?.files ?? []) : attachments
        if inputs.contains(where: { !$0.images.isEmpty }) && !target.flags.contains("vision") {
            notice = String(localized:"Choose a vision model. If the provider omits capabilities, mark Vision in Manage models.")
            return
        }
        if regenerate {
            guard lines.last?.user == false else { return }
            lines.removeLast()
        } else {
            guard !draft.clean.isEmpty || !attachments.isEmpty else { return }
            let content = draft.clean.isEmpty ? String(localized:"Describe the attachment.") : draft.clean
            lines.append(Line(user: true, text: content, files: attachments))
            attachments = []
            draft = ""
        }
        notice = ""
        let messages = lines.filter { !$0.text.isEmpty }.map {
            Turn(role: $0.user ? "user" : "assistant", text: $0.text, files:$0.files ?? [])
        }
        let answer = Line(user: false, text: "", model: target.name)
        let id = answer.id
        let context = system
        persist()
        lines.append(answer)
        pending = id
        let vision = messages.contains { $0.files.contains { !$0.images.isEmpty } }
        let options = chain(after:target,needsVision:vision)
        task = Task {
            for (index,candidate) in options.enumerated() {
                guard pending == id, !Task.isCancelled else { return }
                let i = lines.count - 1
                if index > 0 {
                    lines[i] = Line(id:id,user:false,text:"",model:candidate.name)
                    notice = String(localized:"Retrying with \(candidate.name)")
                }
                let start = Date()
                started = start
                do {
                    let prompt = Prompt(model:candidate.code, messages:messages,system:context,
                                        imageOutput:candidate.flags.contains("imageOutput"))
                    try await candidate.run(prompt) { chunk in await self.receive(chunk, for:id) }
                    guard pending == id else { return }
                    lines[i].duration = Date().timeIntervalSince(start)
                    notice = ""
                    db?.insert(UsageRecord(lines[i]))
                    do { try db?.save() } catch { notice = String(localized:"Could not save statistics.") }
                    break
                } catch {
                    guard pending == id else { return }
                    if index + 1 == options.count {
                        lines[i].issue = errorText(error)
                        lines[i].duration = Date().timeIntervalSince(start)
                        notice = ""
                    }
                }
            }
            guard pending == id else { return }
            pending = nil
            task = nil
            persist()
        }
    }

    private func receive(_ chunk: Chunk, for id: UUID) {
        guard pending == id, let i = lines.indices.last else { return }
        switch chunk {
        case .text(let delta): lines[i].text.append(delta)
        case .usage(let input, let output):
            if let input { lines[i].input = input }
            if let output { lines[i].output = output }
        case .image(let data):
            if lines[i].images == nil { lines[i].images = [] }
            lines[i].images?.append(data)
        case .remote(let url):
            if lines[i].remoteImages == nil { lines[i].remoteImages = [] }
            lines[i].remoteImages?.append(url)
        case .done: break
        }
    }
}
