import SwiftUI
import SwiftData

struct Line: Identifiable, Codable, Equatable {
    var id = UUID()
    var user: Bool
    var text: String
    var model = ""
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
    var pending: UUID?
    var notice = ""
    private var task: Task<Void,Never>?

    func clear() {
        stop()
        lines = []
        draft = ""
        notice = ""
    }

    func stop() {
        task?.cancel()
        if let pending, let i = lines.firstIndex(where: { $0.id == pending }) {
            lines[i].issue = String(localized: "Stopped")
        }
        pending = nil
        task = nil
    }

    func send(to target: Target?, regenerate: Bool = false) {
        guard pending == nil else { return }
        guard let target else { notice = ClientError.noModel.localizedDescription; return }
        if regenerate {
            guard lines.last?.user == false else { return }
            lines.removeLast()
        } else {
            guard !draft.clean.isEmpty else { return }
            lines.append(Line(user: true, text: draft.clean))
            draft = ""
        }
        notice = ""
        let messages = lines.filter { !$0.text.isEmpty }.map {
            Turn(role: $0.user ? "user" : "assistant", text: $0.text)
        }
        let answer = Line(user: false, text: "", model: target.name)
        let id = answer.id
        lines.append(answer)
        pending = id
        task = Task {
            let start = Date()
            do {
                try await target.run(Prompt(model: target.code, messages: messages)) { chunk in
                    await self.receive(chunk, for: id)
                }
            } catch {
                if pending == id { lines[lines.count-1].issue = errorText(error) }
            }
            guard pending == id else { return }
            lines[lines.count-1].duration = Date().timeIntervalSince(start)
            pending = nil
            task = nil
        }
    }

    private func receive(_ chunk: Chunk, for id: UUID) {
        guard pending == id, let i = lines.indices.last else { return }
        switch chunk {
        case .text(let delta): lines[i].text.append(delta)
        case .usage(let input, let output):
            if let input { lines[i].input = input }
            if let output { lines[i].output = output }
        case .done: break
        }
    }
}
