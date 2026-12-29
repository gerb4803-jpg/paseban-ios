import SwiftUI

@main
struct PasebanApp: App {
    var body: some Scene {
        WindowGroup {
            Text(verbatim: "Paseban")
                .font(.title.weight(.semibold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(uiColor: .systemBackground))
        }
    }
}
