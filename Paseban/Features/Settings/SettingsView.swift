import SwiftUI
import SwiftData

struct SettingsView: View {
    var body: some View {
        List {
            NavigationLink { ProvidersView() } label: {
                Label("Providers and models", systemImage: "server.rack")
            }
            NavigationLink { PersonasView() } label: { Label("Personas",systemImage:"person.crop.circle") }
            NavigationLink { NotesView() } label: { Label("Notes about me",systemImage:"note.text") }
        }
        .navigationTitle("Settings")
    }
}
