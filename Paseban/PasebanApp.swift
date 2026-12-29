import SwiftUI
import SwiftData

@main
struct PasebanApp: App {
    var body: some Scene {
        WindowGroup { RootView() }
            .modelContainer(for: [Service.self, Engine.self])
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var db
    @State private var failed = false

    var body: some View {
        NavigationStack { SettingsView() }
            .task { do { try Presets.install(in: db) } catch { failed = true } }
            .alert("Could not save providers", isPresented: $failed) { Button("OK") {} }
    }
}
