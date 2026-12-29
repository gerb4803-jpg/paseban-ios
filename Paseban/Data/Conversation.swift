import Foundation
import SwiftData
import CoreTransferable
import UniformTypeIdentifiers

@Model
final class Conversation {
    @Attribute(.unique) var uuid: UUID
    var title: String
    var modified: Date
    var persona: UUID?
    var instructions: String
    var searchable: String
    @Attribute(.externalStorage) var transcript: Data

    init(title: String) {
        self.uuid = UUID()
        self.title = title
        self.modified = Date()
        self.instructions = ""
        self.searchable = ""
        self.transcript = Data()
    }
}

@Model
final class Persona {
    @Attribute(.unique) var uuid: UUID
    var name: String
    var prompt: String

    init(_ name: String, _ prompt: String) {
        self.uuid = UUID()
        self.name = name
        self.prompt = prompt
    }
}

struct MarkdownExport: Transferable {
    let body: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: UTType(filenameExtension:"md") ?? .plainText) {
            Data($0.body.utf8)
        }.suggestedFileName("Paseban.md")
    }

    init(_ title: String, _ lines: [Line]) {
        let content = lines.map { line in
            let speaker = line.user ? String(localized:"You") : line.model
            return "## \(speaker)\n\n\(line.text)"
        }.joined(separator:"\n\n")
        body = "# \(title)\n\n\(content)\n"
    }
}
