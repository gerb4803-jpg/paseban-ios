import SwiftUI
import SwiftData

struct SettingsView: View {
    var body: some View {
        List {
            NavigationLink { ProvidersView() } label: {
                Label("Providers and models", systemImage: "server.rack")
            }
        }
        .navigationTitle("Settings")
    }
}
