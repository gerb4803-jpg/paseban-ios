import SwiftUI
import SwiftData

struct ProvidersView: View {
    @Query(sort: \Service.name) private var services: [Service]
    @Environment(\.modelContext) private var db
    @State private var adding = false
    @State private var deleting: Service?
    @State private var errorMessage = ""

    var body: some View {
        List(services) { service in
            NavigationLink {
                ProviderEditor(service: service)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(service.name)
                    Text("\(service.engines.filter(\.enabled).count) enabled")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .swipeActions {
                Button("Delete", role: .destructive) { deleting = service }
            }
        }
        .navigationTitle("Providers")
        .toolbar {
            Button("Add provider", systemImage: "plus") { adding = true }
        }
        .sheet(isPresented: $adding) { NavigationStack { ProviderEditor(service: nil) } }
        .confirmationDialog("Delete provider and its API key?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                guard let deleting else { return }
                do {
                    try Vault.store("", for: deleting.uuid)
                    db.delete(deleting)
                    try db.save()
                } catch { db.rollback(); errorMessage = Language.text("Could not remove provider.") }
            }
        }
        .alert(errorMessage, isPresented: Binding(get: { !errorMessage.isEmpty }, set: { _ in errorMessage = "" })) {
            Button("OK") {}
        }
    }
}

struct ProviderEditor: View {
    @Environment(\.modelContext) private var db
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var address: String
    @State private var adapter: String
    @State private var key = ""
    @State private var saved: Service?
    @State private var busy = false
    @State private var message = ""
    @State private var hasKey = false
    @State private var removeKey = false
    @State private var work: Task<Void, Never>?

    init(service: Service?) {
        _saved = State(initialValue: service)
        _name = State(initialValue: service?.name ?? "")
        _address = State(initialValue: service?.address ?? "")
        _adapter = State(initialValue: service?.adapter ?? "OpenAI")
    }

    private var changedHost: Bool {
        guard let saved else { return false }
        return saved.address != address.clean || saved.adapter != adapter
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name)
                Picker("Adapter", selection: $adapter) {
                    ForEach(Registry.types.map { $0.id }, id: \.self) { id in
                        Text(verbatim: id == "OpenAI" ? Language.text("OpenAI compatible") : id).tag(id)
                    }
                }
                TextField("Base URL", text: $address, axis: .vertical)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField(hasKey && !changedHost ? Language.text("Saved in Keychain") : Language.text("API key"), text: $key)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .privacySensitive().disabled(removeKey)
                if hasKey && !changedHost {
                    Toggle("Remove saved key", isOn: $removeKey)
                }
            } footer: {
                if changedHost && hasKey {
                    Text("Changing the address or adapter clears the saved key and models. Enter a new key if needed.")
                } else {
                    Text("Include the API path. For a local server, enter its LAN address ending in /api for Ollama or /v1 for LM Studio.")
                }
            }
            Section {
                Button("Save and fetch models") { save(fetch: true) }
                    .disabled(busy || name.clean.isEmpty)
                if busy { ProgressView() }
                if !message.isEmpty { Text(message).font(.footnote).accessibilityLabel(message) }
                if let saved, !changedHost {
                    NavigationLink("Manage models") { ModelsView(service: saved) }
                        .disabled(busy)
                }
            }
        }
        .navigationTitle(saved == nil ? Text("Add provider") : Text("Edit provider"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Save") { save(fetch: false) }.disabled(busy || name.clean.isEmpty) }
            if saved == nil {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .onAppear {
            if let saved { hasKey = (try? Vault.read(saved.uuid).isEmpty) == false }
        }
        .onDisappear { work?.cancel(); busy = false }
    }

    private func save(fetch: Bool) {
        let service = saved ?? Service(name.clean, address.clean, adapter)
        do {
            let prior = try Vault.read(service.uuid)
            let token = removeKey ? "" : (key.clean.isEmpty && !changedHost ? prior : key.clean)
            let provider = try Registry.make(adapter, address.clean, token)
            if prior != token { try Vault.store(token, for: service.uuid) }
            if changedHost { for item in service.engines { db.delete(item) } }
            if saved == nil { db.insert(service) }
            service.name = name.clean
            service.address = address.clean
            service.adapter = adapter
            do { try db.save() } catch {
                db.rollback()
                try Vault.store(prior, for: service.uuid)
                message = Language.text("Could not save providers")
                return
            }
            saved = service
            hasKey = !token.isEmpty
            key = ""
            removeKey = false
            guard fetch else { dismiss(); return }
            message = ""
            busy = true
            work = Task {
                defer { busy = false }
                do {
                    let rows = try await provider.models()
                    try Task.checkCancellation()
                    var seen = Set<String>()
                    let old = service.engines
                    for row in rows where seen.insert(row.code).inserted {
                        if let engine = old.first(where: { $0.code == row.code }) {
                            engine.flags = row.flags
                        } else { db.insert(Engine(row.code, flags: row.flags, service: service)) }
                    }
                    for engine in old where !seen.contains(engine.code) { engine.enabled = false }
                    try db.save()
                    message = Language.text("\(seen.count) models found. Enable models below.")
                } catch { if !Task.isCancelled { message = errorText(error) } }
            }
        } catch { message = errorText(error) }
    }
}
