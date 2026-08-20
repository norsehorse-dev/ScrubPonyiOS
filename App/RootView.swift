import SwiftUI

/// Bottom-nav shell: Scrub and Settings, with the first-run tour presented over
/// everything until it's finished (and replayable from Settings).
struct RootView: View {
    @EnvironmentObject private var settings: AppSettings
    // Observing the shared manager re-runs this body when the language changes,
    // cascading a live re-render of every screen (their L lookups re-evaluate
    // against the new bundle) without resetting the tab or dismissing sheets.
    @ObservedObject private var localization = LocalizationManager.shared
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            ScrubView()
                .tabItem { Label(L.navScrub, systemImage: "wand.and.stars") }
                .tag(0)
            SettingsView()
                .tabItem { Label(L.navSettings, systemImage: "gearshape") }
                .tag(1)
        }
        .tint(Palette.accent)
        .onAppear {
            #if DEBUG
            if DemoSupport.openSettings { selection = 1 }
            #endif
        }
        .environment(\.locale, Locale(identifier: localization.language ?? Locale.current.identifier))
        .fullScreenCover(isPresented: Binding(
            get: { !settings.hasSeenOnboarding },
            set: { showing in if !showing { settings.hasSeenOnboarding = true } }
        )) {
            OnboardingView(onFinish: { settings.hasSeenOnboarding = true })
                .interactiveDismissDisabled()
        }
    }
}

#Preview {
    RootView()
        .environmentObject(AppSettings())
        .preferredColorScheme(.dark)
}
