import SwiftUI
import SwiftData

@main
struct PasebanApp: App {
    var body: some Scene {
        WindowGroup { RootView() }
            .modelContainer(for: [Service.self, Engine.self, Conversation.self, Persona.self, UsageRecord.self])
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var db
    @AppStorage("language") private var language = "system"
    @AppStorage("theme") private var theme = "system"
    @State private var failed = false

    var body: some View {
        ChatView()
            .preferredColorScheme(theme == "system" ? nil : (theme == "dark" ? .dark : .light))
            .background(Color.canvas.ignoresSafeArea())
            .environment(\.locale,language == "system" ? .autoupdatingCurrent : Locale(identifier:language))
            .task { do { try Presets.install(in: db) } catch { failed = true } }
            .alert("Could not save providers", isPresented: $failed) { Button("OK") {} }
    }
}
