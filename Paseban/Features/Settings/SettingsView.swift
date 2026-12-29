import SwiftUI
import SwiftData

struct SettingsView: View {
    @AppStorage("language") private var language = "system"
    @AppStorage("theme") private var theme = "system"
    var body: some View {
        List {
            Section {
                Picker("Language",selection:$language) {
                    Text("System").tag("system")
                    Text(verbatim:"English").tag("en")
                    Text(verbatim:"Bahasa Indonesia").tag("id")
                    Text(verbatim:"Basa Jawa · Krama Alus").tag("jv")
                }
                Picker("Theme",selection:$theme) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
            }
            Section {
                NavigationLink { ProvidersView() } label: {
                    Label("Providers and models", systemImage: "server.rack")
            }
                NavigationLink { FallbackView() } label: { Label("Fallback models",systemImage:"arrow.triangle.branch") }
                NavigationLink { StatsView() } label: { Label("Statistics",systemImage:"chart.bar") }
                NavigationLink { PersonasView() } label: { Label("Personas",systemImage:"person.crop.circle") }
                NavigationLink { NotesView() } label: { Label("Notes about me",systemImage:"note.text") }
            }
            NavigationLink { AboutView() } label: { Label("About",systemImage:"info.circle") }
        }
        .scrollContentBackground(.hidden).background(Color.canvas)
        .navigationTitle("Settings")
    }
}
