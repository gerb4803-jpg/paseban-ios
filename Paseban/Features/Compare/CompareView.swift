import SwiftUI
import SwiftData

struct CompareView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var db
    @Query(filter:#Predicate<Engine> { $0.enabled },sort:\Engine.code) private var models: [Engine]
    @State private var picked: [UUID] = []
    @State private var sessions: [ChatSession] = []
    @State private var prompt = ""
    @State private var page = 0
    @State private var search = ""
    private var active: Bool { sessions.contains { $0.pending != nil } }

    var body: some View {
        NavigationStack {
            Group {
                if sessions.isEmpty { choices } else { results }
            }
            .navigationTitle("Compare")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) {
                    Button("Done") { stop(); dismiss() }
                }
                ToolbarItem(placement:.confirmationAction) {
                    if active {
                        Button("Stop") { stop() }
                    } else if !sessions.isEmpty {
                        Button("Edit") { sessions = []; page = 0 }
                    }
                }
            }
        }.onDisappear { stop() }
    }

    private var choices: some View {
        List {
            Section {
                TextField("One prompt for all models",text:$prompt,axis:.vertical).lineLimit(3...7)
                Button("Compare",systemImage:"rectangle.split.2x1") { start() }
                    .disabled(picked.count < 2 || prompt.clean.isEmpty)
            } footer: {
                Text("Choose 2 to 4 models. Each receives this prompt and your notes. Charges may apply.")
            }
            Section {
                TextField("Search models",text:$search)
                ForEach(models.filter { search.isEmpty || $0.label.localizedCaseInsensitiveContains(search) }) { item in
                    let selected = picked.contains(item.uuid)
                    Button {
                        if selected { picked.removeAll { $0 == item.uuid } }
                        else if picked.count < 4 { picked.append(item.uuid) }
                    } label: {
                        Label(item.label,systemImage:selected ? "checkmark.circle.fill" : "circle")
                            .multilineTextAlignment(.leading)
                    }.disabled(!selected && picked.count == 4)
                }
            } header: { Text("\(picked.count) of 4 models") }
        }
    }

    private var results: some View {
        VStack(spacing:10) {
            Text(prompt).font(.callout).lineLimit(3).padding(12).background(Color.quiet,in:RoundedRectangle(cornerRadius:16))
            Picker("Model",selection:$page) {
                ForEach(sessions.indices,id:\.self) { i in
                    Text("\(i+1)").tag(i)
                }
            }.pickerStyle(.segmented)
            TabView(selection:$page) {
                ForEach(sessions.indices,id:\.self) { i in
                    let session = sessions[i]
                    ScrollView {
                        if let answer = session.lines.last, !answer.user {
                            ReplyView(line:answer,streaming:session.pending != nil,regenerate:nil)
                                .padding(.vertical,10)
                        }
                        if !session.notice.isEmpty { Text(session.notice) }
                    }.tag(i)
                }
            }.tabViewStyle(.page(indexDisplayMode:.never))
        }.padding(.horizontal,18)
    }

    private func stop() {
        for session in sessions { session.stop() }
    }

    private func start() {
        for id in picked {
            guard let engine = models.first(where:{ $0.uuid == id }), let target = Target(engine) else { continue }
            let session = ChatSession()
            session.db = db
            session.comparing = true
            session.draft = prompt.clean
            sessions.append(session)
            session.send(to:target)
        }
    }
}
