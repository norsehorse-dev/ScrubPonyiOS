# ScrubPonyIos

ScrubPony for iOS. Strips identifying metadata (GPS, timestamps, device info,
thumbnails) from JPEG, PNG, WebP, and HEIC photos, keeping the picture itself
untouched. Parity target is the Android app; both reuse the same C core.

App source: this repo. Core source:
[github.com/norsehorse-dev/ScrubPony](https://github.com/norsehorse-dev/ScrubPony).

## Status

Steps 1–3 of the build plan:

- **Step 1** — the C core + `sp_scrub` bridge + low-level Swift `Scrubber` API,
  proven against the reference fixtures.
- **Step 2** — `ScrubEngine`: URL → sandbox temp copy → core → decoded result,
  output renamed to the detected format, results tallied into a batch summary.
  Batches run sequentially so the Share Extension stays within its memory
  ceiling.
- **Step 3** — the Scrub screen (`App/`): PhotosPicker + Files picker, a
  sequential batch run with progress, per-file results and a summary line.
  Themed to scrubpony.app.
- **Step 4** — export: Save to Photos (add-only, the primary action), Save to
  Files (document picker), and Share. Save to Photos triggers the one add-only
  permission prompt the first time; the other paths need nothing.
- **Step 5** — the shell: a bottom `TabView` (Scrub, Settings), a first-run
  onboarding tour (replayable from Settings), and the Settings screen — scrub
  options moved here, plus the NorseHorse cross-promo, support/legal links, and
  an open-source licenses screen. Scrub options are persisted in `AppSettings`.
- **Step 6** — localization: all six languages (en/de/es/fr/ja/pt-BR) ported
  from the Android `strings.xml` into `App/Resources/*.lproj/Localizable.strings`,
  the UI strings routed through `L` (`Localization.swift`), the add-only
  permission line localized via `InfoPlist.strings`, and an in-app language
  picker (`LanguagePickerView`) that overrides `AppleLanguages` and also links to
  the iOS per-app language screen.

- **Step 7** — the Share Extension (`ShareExtension/`): receives images shared
  from other apps (`public.image`), scrubs them in-process with the shared
  `ScrubPonyCore` engine (sequentially), and shows a result screen with Save to
  Photos / Save to Files. Embedded in the app; links the same core package.

- **Step 8** — store assets: the app icon (opaque 1024, alpha stripped) in
  `App/Assets.xcassets/AppIcon.appiconset`, and the App Store listing copy in
  `fastlane/metadata/en-US/` (ported from the F-Droid listing, iOS-adapted).

The engine lives in `Packages/ScrubPonyCore`; the app is in `App/`; the share
extension is in `ShareExtension/`; store metadata is in `fastlane/`.

All eight build-plan steps are in.

## Screenshots (fastlane snapshot)

`fastlane ios screenshots` captures the App Store matrix (2 devices × 6
languages × 4 screens: Home, Results, Settings, Onboarding). The UI test
(`ScrubPonyUITests`) drives the app with `-resetOnboarding -seedDemoResults`
(from the `Snapfile`), so it opens on the tour with a populated results view
seeded behind it — no photo picker involved. Demo filenames are unlocalized data
strings; taps use accessibilityIdentifiers.

Before the first run: add `SnapshotHelper.swift` to `ScrubPonyUITests/` (see that
folder's README), then `xcodegen generate`. Debugging failures: narrow the
Snapfile to one device/one language and pin `derived_data_path` to read the real
assertion out of the xcresult.

Remaining before an App Store submission: run the screenshots, set the
privacy-policy URL in App Store Connect, an Apple Developer team for signing, and
(optional) localized store copy — see `fastlane/README.md`.

## Share Extension notes

The extension scrubs **in-process** into its own temporary directory and saves
from there, so it needs no App Group for the core flow. The planned "overflow to
the main app" fallback (for very large batches) does need an App Group and is
deferred; add `group.com.norsehorse.scrubpony` to both targets' entitlements when
wiring it. The extension's UI strings are English for now; routing them through
the same localization as the app is a small follow-up.

## Localization

Strings live in `App/Resources/<lang>.lproj/Localizable.strings`, ported
mechanically from the Android `strings.xml` plus a few iOS-only keys (the
Save-to-Photos flow, the language picker). The Swift side reads them through the
`L` enum. To change wording, edit the `.strings` files; to add a string, add the
key to every locale and a property to `L`. The in-app picker writes
`AppleLanguages`, which iOS applies on the next launch (hence the restart nudge);
choosing System clears the override.

## Permissions

Picking photos, picking files, scrubbing, Save to Files, and Share need **no
permission**. The only prompt is add-only Photos access, shown the first time
you use Save to Photos (`NSPhotoLibraryAddUsageDescription`). ScrubPony never
reads your existing library.

## Building the app

The Xcode project is generated from `project.yml` with
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (not committed, per the .gitignore),
so the project definition stays reviewable as text.

```
brew install xcodegen
cd ~/Apps/ScrubPonyIos
xcodegen generate
open ScrubPonyIos.xcodeproj
```

Then set your development team in the target's Signing & Capabilities tab (or
`DEVELOPMENT_TEAM` in `project.yml`) and run on a simulator or device. Picking
photos or files needs no permission; the first save into Photos will prompt once
the export step lands.

## Building the core

## Building the core

Open `Packages/ScrubPonyCore/Package.swift` in Xcode (File → Open), or from a
terminal on macOS:

```
cd Packages/ScrubPonyCore
swift test
```

The parity tests run the engine over the desktop synthetic fixtures and check
the results against known-good values.
