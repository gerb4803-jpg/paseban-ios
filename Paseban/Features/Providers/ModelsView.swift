import SwiftUI
import SwiftData

struct ModelsView: View {
    let service: Service
    @Environment(\.modelContext) private var db
    @State private var search = ""
    @State private var capability: Capability?
    @State private var testing: UUID?
    @State private var status = ""
    @State private var selected: Engine?
    @State private var newCode = ""
    @State private var adding = false

    private var filtered: [Engine] {
        service.engines.filter { model in
            (search.isEmpty || model.code.localizedCaseInsensitiveContains(search)) &&
            (capability.map { model.flags.contains($0.rawValue) } ?? true)
        }.sorted { $0.code < $1.code }
    }

    var body: some View {
        List {
            Picker("Capability", selection: $capability) {
                Text("All").tag(Capability?.none)
                ForEach(Capability.allCases, id: \.self) { item in
                    Text(item.title).tag(Optional(item))
                }
            }
            if !status.isEmpty { Text(status).font(.callout) }
            if filtered.isEmpty { Text("No models found. Fetch models or add a model ID.").foregroundStyle(.secondary) }
            ForEach(filtered) { model in
                ModelRow(model: model, loading: testing == model.uuid) { selected = model }
            }
        }
        .searchable(text: $search)
        .navigationTitle("Models")
        .toolbar { Button("Add model", systemImage: "plus") { adding = true } }
        .alert("Add model", isPresented: $adding) {
            TextField("Model ID", text: $newCode).textInputAutocapitalization(.never)
            Button("Add") {
                if !newCode.clean.isEmpty && !service.engines.contains(where: { $0.code == newCode.clean }) {
                    db.insert(Engine(newCode.clean, service: service))
                    try? db.save()
                }
                newCode = ""
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Send a short test prompt? Your provider may charge for usage.",
                            isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }),
                            titleVisibility: .visible) {
            Button("Test model") {
                guard let model = selected, testing == nil else { return }
                testing = model.uuid
                status = ""
                Task {
                    defer { testing = nil }
                    do {
                        let provider = try Registry.make(service.adapter, service.address, Vault.read(service.uuid))
                        try await provider.test(model.code)
                        status = String(localized: "Connected to \(model.code)")
                    } catch { status = errorText(error) }
                }
            }.disabled(testing != nil)
        }
    }
}

private struct ModelRow: View {
    @Bindable var model: Engine
    let loading: Bool
    let test: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: $model.enabled) { Text(model.code).font(.body.weight(.medium)) }
            if !model.flags.isEmpty {
                Text(model.flags.compactMap { Capability(rawValue: $0)?.title }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Test model", action: test).buttonStyle(.borderless)
                if loading { ProgressView() }
                Spacer()
                Menu("Capabilities") {
                    ForEach(Capability.allCases,id:\.self) { flag in
                        Toggle(flag.title,isOn:Binding(
                            get: { model.flags.contains(flag.rawValue) },
                            set: { active in
                                model.flags.removeAll { $0 == flag.rawValue }
                                if active { model.flags.append(flag.rawValue) }
                            }))
                    }
                }
            }.font(.footnote)
        }.padding(.vertical, 4)
    }
}
