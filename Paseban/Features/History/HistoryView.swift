import SwiftUI
import SwiftData

struct HistoryView: View {
    let chat: ChatSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var db
    @Query(sort:\Conversation.modified, order:.reverse) private var all: [Conversation]
    @State private var search = ""
    @State private var deleting: Conversation?
    @State private var failed = false

    private var results: [Conversation] {
        guard !search.clean.isEmpty else { return all }
        return all.filter { $0.title.localizedCaseInsensitiveContains(search.clean) ||
            $0.searchable.localizedCaseInsensitiveContains(search.clean) }
    }

    var body: some View {
        NavigationStack {
            List(results) { item in
                Button {
                    chat.open(item)
                    dismiss()
                } label: {
                    VStack(alignment:.leading, spacing:5) {
                        Text(item.title).lineLimit(2)
                        Text(item.modified, style:.date).foregroundStyle(.secondary).font(.caption)
                    }
                }
                .swipeActions {
                    Button("Delete", role:.destructive) { deleting = item }
                }
            }
            .overlay { if results.isEmpty { ContentUnavailableView.search(text:search) } }
            .searchable(text:$search, prompt:"Search conversations")
            .navigationTitle("History")
            .toolbar { Button("Done") { dismiss() } }
            .confirmationDialog("Delete this conversation?", isPresented: Binding(
                get: { deleting != nil }, set: { if !$0 { deleting = nil } }
            ), titleVisibility:.visible) {
                Button("Delete",role:.destructive) {
                    guard let deleting else { return }
                    if chat.conversation?.uuid == deleting.uuid { chat.clear() }
                    db.delete(deleting)
                    do { try db.save() } catch { db.rollback(); failed = true }
                }
            }
            .alert("Could not delete conversation",isPresented:$failed) { Button("OK") {} }
        }
    }
}

struct PromptView: View {
    @Bindable var chat: ChatSession
    @Environment(\.dismiss) private var dismiss
    @Query(sort:\Persona.name) private var personas: [Persona]
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Persona", selection:$chat.persona) {
                        Text("None").tag(UUID?.none)
                        ForEach(personas) { item in Text(item.name).tag(Optional(item.uuid)) }
                    }
                    NavigationLink("Manage personas") { PersonasView() }
                }
                Section("System prompt") {
                    TextField("Instructions for this conversation",text:$chat.instructions,axis:.vertical)
                        .lineLimit(4...16)
                }
                Section {
                    NavigationLink("Notes about me") { NotesView() }
                } footer: {
                    Text("Your persona, instructions and notes are included in requests to the selected provider.")
                }
            }
            .navigationTitle("Chat instructions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onDisappear { chat.persist() }
        }
    }
}

struct NotesView: View {
    @AppStorage("notes") private var notes = ""
    var body: some View {
        Form {
            Section {
                TextField("What should models know about you?", text:$notes, axis:.vertical).lineLimit(6...20)
            } footer: {
                Text("These notes are sent with every chat and comparison. Leave blank to send none. Never include API keys.")
            }
        }.navigationTitle("Notes about me")
    }
}

struct PersonasView: View {
    @Environment(\.modelContext) private var db
    @Query(sort:\Persona.name) private var items: [Persona]
    @State private var editing: Persona?
    @State private var form = false
    @State private var name = ""
    @State private var prompt = ""
    @State private var failed = false

    var body: some View {
        List {
            ForEach(items) { item in
                Button {
                    editing = item
                    name = item.name
                    prompt = item.prompt
                    form = true
                } label: {
                    VStack(alignment:.leading) {
                        Text(item.name)
                        Text(item.prompt).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
            }.onDelete { indices in
                let selected = indices.map { items[$0] }
                for persona in selected { db.delete(persona) }
                do { try db.save() } catch { db.rollback(); failed = true }
            }
            Button("Add persona",systemImage:"plus") { editing = nil; name = ""; prompt = ""; form = true }
        }
        .navigationTitle("Personas")
        .sheet(isPresented:$form) {
            NavigationStack {
                Form {
                    TextField("Name",text:$name)
                    TextField("System prompt",text:$prompt,axis:.vertical).lineLimit(5...20)
                }
                .navigationTitle("Persona")
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("Cancel") { form = false } }
                    ToolbarItem(placement:.confirmationAction) {
                        Button("Save") {
                            if let editing {
                                editing.name = name.clean
                                editing.prompt = prompt.clean
                            } else { db.insert(Persona(name.clean,prompt.clean)) }
                            form = false
                            do { try db.save() } catch { db.rollback(); failed = true }
                        }.disabled(name.clean.isEmpty || prompt.clean.isEmpty)
                    }
                }
            }
        }
        .alert("Could not save personas", isPresented:$failed) { Button("OK") {} }
    }
}
