import Foundation
import ScrubPonyCore

/// App-wide, persisted settings shared between the Scrub and Settings tabs.
/// The scrub options (strict, keep-orientation) live here now — the Settings
/// tab owns them and the Scrub tab reads them.
@MainActor
final class AppSettings: ObservableObject {

    @Published var strict: Bool { didSet { defaults.set(strict, forKey: Keys.strict) } }
    @Published var keepOrientation: Bool { didSet { defaults.set(keepOrientation, forKey: Keys.keepOrientation) } }
    @Published var hasSeenOnboarding: Bool { didSet { defaults.set(hasSeenOnboarding, forKey: Keys.onboarding) } }

    // Language is handled by LocalizationManager (live in-app switching).

    private let defaults: UserDefaults

    private enum Keys {
        static let strict = "scrub.strict"
        static let keepOrientation = "scrub.keepOrientation"
        static let onboarding = "onboarding.seen"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // didSet does not fire for assignments in init, so these loads don't
        // write back. Defaults: strict off, orientation kept, tour unseen.
        strict = defaults.bool(forKey: Keys.strict)
        keepOrientation = (defaults.object(forKey: Keys.keepOrientation) as? Bool) ?? true
        hasSeenOnboarding = defaults.bool(forKey: Keys.onboarding)

        #if DEBUG
        // Screenshot UI-test control (playbook Bug 1: a persisted "seen" flag
        // otherwise skips onboarding forever on a reused simulator).
        if DemoSupport.resetOnboarding {
            hasSeenOnboarding = false
            defaults.set(false, forKey: Keys.onboarding)
        } else if DemoSupport.skipOnboarding {
            hasSeenOnboarding = true
            defaults.set(true, forKey: Keys.onboarding)
        }
        #endif
    }

    var scrubOptions: ScrubOptions {
        ScrubOptions(strict: strict, keepOrientation: keepOrientation)
    }
}
