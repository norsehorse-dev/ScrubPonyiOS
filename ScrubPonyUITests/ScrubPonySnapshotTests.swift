import XCTest

/// Drives the app screen-to-screen and captures the App Store screenshot set.
/// Two launches with clean argument sets — one for the tour + seeded results,
/// one that opens straight to Settings — so the test never taps the tab bar
/// (whose layout differs between iPhone and iPad). Taps use
/// accessibilityIdentifiers; nothing here touches the system photo picker.
@MainActor
final class ScrubPonySnapshotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCaptureScreenshots() {
        let app = XCUIApplication()
        setupSnapshot(app)
        // Snapshot's own locale arguments live here already; keep them and add
        // ours per launch.
        let base = app.launchArguments

        // Pass 1 — first-run tour (opens on "Choose your language") with a
        // populated results view seeded behind it.
        app.launchArguments = base + ["-resetOnboarding", "-seedDemoResults"]
        app.launch()

        XCTAssertTrue(app.buttons["onboardingContinueButton"].waitForExistence(timeout: 30),
                      "language screen never appeared")
        snapshot("04Onboarding")

        app.buttons["onboardingContinueButton"].tap()   // → the tour
        app.buttons["onboardingSkipButton"].tap()        // finish onboarding

        XCTAssertTrue(app.buttons["startOverButton"].waitForExistence(timeout: 30),
                      "results screen never appeared")
        snapshot("02Results")

        app.buttons["startOverButton"].tap()             // → idle Scrub screen
        snapshot("01Home")

        // Pass 2 — open straight to the Settings tab (no tab-bar tap).
        app.launchArguments = base + ["-skipOnboarding", "-openSettings"]
        app.launch()

        XCTAssertTrue(app.staticTexts["settingsScreen"].waitForExistence(timeout: 30),
                      "settings screen never appeared")
        snapshot("03Settings")
    }
}
