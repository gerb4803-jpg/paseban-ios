import SwiftUI

struct AboutView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        List {
            Section {
                VStack(spacing:8) {
                    Text(verbatim:"Paseban").font(.largeTitle.weight(.semibold))
                    Text("Version \(version)").font(.subheadline).foregroundStyle(.secondary)
                }.frame(maxWidth:.infinity).padding(.vertical,24)
            }.listRowBackground(Color.clear)
            Section {
                LabeledContent("Developer",value:"Endi")
                Link("endi.novieanto@gmail.com", destination:URL(string:"mailto:endi.novieanto@gmail.com")!)
                    .tint(.copper)
                NavigationLink("Changelog") { ChangelogView() }
            } footer: {
                Text(verbatim:"Powered by Jeng Claude").frame(maxWidth:.infinity).padding(.top,24)
            }
        }.navigationTitle("About").navigationBarTitleDisplayMode(.inline)
    }
}

struct ChangelogView: View {
    var body: some View {
        List {
            Section("1.0.0") { Text("English, Indonesian and Javanese, theme controls and the new app icon.") }
            Section("0.6.0") { Text("Compare models, configure retries and review usage.") }
            Section("0.5.0") { Text("Photos, PDF reading and generated images.") }
            Section("0.4.0") { Text("Conversation history, personas, notes and Markdown export.") }
            Section("0.3.0") { Text("Streaming replies, Markdown, stop and regenerate.") }
            Section("0.2.0") { Text("Provider presets, model tests and Keychain storage.") }
            Section("0.1.0") { Text("First iPhone build.") }
        }.navigationTitle("Changelog")
    }
}
