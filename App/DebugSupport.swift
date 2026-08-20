#if DEBUG
import Foundation
import ScrubPonyCore

/// Launch-argument hooks used only by the fastlane screenshot UI test. All
/// gated behind `#if DEBUG`, so none of this ships in a Release build.
///
/// Following the screenshots playbook: demo *data* strings (the filenames) are
/// deliberately NOT localized, so they read identically in every locale and the
/// UI test can assert on them; the chrome the test taps carries stable
/// accessibilityIdentifiers instead.
enum DemoSupport {
    private static var args: Set<String> { Set(ProcessInfo.processInfo.arguments) }

    /// Start the Scrub screen already on a populated results view.
    static var seedDemoResults: Bool { args.contains("-seedDemoResults") }
    /// Force the first-run tour to appear even if it's already been seen.
    static var resetOnboarding: Bool { args.contains("-resetOnboarding") }
    /// Skip straight to the tabs (for the Home/Results/Settings shots).
    static var skipOnboarding: Bool { args.contains("-skipOnboarding") }
    /// Start on the Settings tab (so the screenshot test never taps the tab bar,
    /// whose layout differs between iPhone and iPad).
    static var openSettings: Bool { args.contains("-openSettings") }

    /// A fabricated batch summary for the 02Results screenshot. The per-file
    /// captions are English on purpose — the engine builds them in English in
    /// production too (same as Android); the localized parts of the screen (the
    /// summary line, the outcome badges) still switch language.
    static func demoSummary() -> BatchSummary {
        let tmp = FileManager.default.temporaryDirectory
        func result(_ name: String, _ outcome: FileOutcome, _ message: String,
                    removed: Int, gps: Bool, orientation: Bool, format: ImageFormat?) -> ScrubItemResult {
            ScrubItemResult(displayName: name, outcome: outcome, message: message,
                            outputURL: tmp.appendingPathComponent(name),
                            bytesRemoved: removed, hadGPS: gps,
                            orientationKept: orientation, format: format)
        }
        return BatchSummary(results: [
            result("IMG_0421.HEIC", .scrubbed, "removed 2 items, 48210 bytes", removed: 48210, gps: true, orientation: true, format: .heic),
            result("IMG_0422.JPG", .scrubbed, "removed 3 segments, 15904 bytes", removed: 15904, gps: true, orientation: false, format: .jpeg),
            result("PXL_2026.PNG", .scrubbed, "removed 1 chunk, 2210 bytes", removed: 2210, gps: false, orientation: false, format: .png),
            result("Screenshot.PNG", .alreadyClean, "already clean", removed: 0, gps: false, orientation: false, format: .png)
        ])
    }
}
#endif
