import SwiftUI

@main
struct ScrubPonyIosApp: App {
    @StateObject private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .preferredColorScheme(.dark) // ScrubPony is dark-only, like the site and siblings
        }
    }
}
