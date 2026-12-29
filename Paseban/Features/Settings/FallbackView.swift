import SwiftUI
import SwiftData

struct FallbackView: View {
    @AppStorage("fallbackIDs") private var saved = ""
    @Query(filter:#Predicate<Engine> { $0.enabled }, sort:\Engine.code) private var models: [Engine]
    private var ordered: [Engine] {
        saved.split(separator:",").compactMap { id in models.first { $0.uuid.uuidString == String(id) } }
    }

    private func update(_ rows:[Engine]) {
        saved = rows.map { $0.uuid.uuidString }.joined(separator:",")
    }

    var body: some View {
        List {
            Section {
                if ordered.isEmpty { Text("No fallback models").foregroundStyle(.secondary) }
                ForEach(ordered) { model in
                    Text(model.label)
                }
                .onDelete { indices in
                    var rows = ordered
                    rows.remove(atOffsets:indices)
                    update(rows)
                }
                .onMove { offsets,destination in
                    var rows = ordered
                    rows.move(fromOffsets:offsets,toOffset:destination)
                    update(rows)
                }
            } header: { Text("Retry order") }
            footer: {
                Text("After a failure, each listed model may receive the entire chat, files, instructions and notes. Each provider may charge for usage. Stop cancels retries. Comparisons never use fallback.")
            }
            Section("Enabled models") {
                ForEach(models.filter { item in !ordered.contains { $0.uuid == item.uuid } }) { item in
                    Button { update(ordered + [item]) } label: {
                        Label(item.label,systemImage:"plus.circle")
                    }
                }
            }
        }
        .navigationTitle("Fallback models")
        .toolbar { EditButton() }
    }
}
