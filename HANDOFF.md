# ScrubPony for iOS: kickoff handoff

Goal: an iOS ScrubPony at parity with the Android app, reusing the same C core.
This doc is the starting brief for that work. It captures what already exists and
can be reused, what is genuinely iOS-specific, a build order, and the open
questions to settle first.

## The one big win: the core is already portable

The metadata engine is the same C core the desktop and Android apps use. It was
checked for this port and it is pure POSIX with no Linux-only calls, no external
image libraries (the WebP and HEIC handling are the project's own byte-level
rewriters, not libwebp or libheif), and its atomic write is plain rename plus
fsync in io.c. That means it compiles on iOS/Darwin as-is. Do not reimplement any
scrubbing logic in Swift.

Vendor these files verbatim (same set Android uses, minus main.c and walk.c which
are CLI and directory-walk only):

    crc32.c/.h  exif.c/.h  io.c/.h  jpeg.c/.h
    png.c/.h  pngpolicy.c/.h  pngrewrite.c/.h
    webp.c/.h  webppolicy.c/.h  webprewrite.c/.h
    heif.c/.h  heifpolicy.c/.h  heifrewrite.c/.h
    policy.c/.h  report.c/.h  rewrite.c/.h  scrubpony.h

Source of truth: github.com/norsehorse-dev/ScrubPony (the desktop repo, note the
name is ScrubPony, not ScrubPonyDesktop). The Android copy lives at
ScrubPonyAndroid/app/src/main/cpp/core if you want a known-good reference set.

## Bridging the core to Swift

Android used a JNI shim (scrubpony_jni.c) that detects the format, calls the
matching sp_*_rewrite, and packs the stats plus a format code into a long[9].
Mirror that on iOS with a tiny C shim exposed through a bridging header (or a
module map / a small SwiftPM C target):

- One function, roughly `int sp_scrub(const char *inPath, const char *outPath,
  int strict, int noOrientation, long out[9])`, doing the same probe-then-rewrite
  the desktop main.c and the JNI do (sp_jpeg_probe, then png, webp, heif, each on
  a rewind; then sp_open_read / sp_out_open / sp_*_rewrite / sp_out_commit).
- Swift calls it, decodes the packed array the same way ScrubStats.kt does
  (status, dropped, kept, inSize, outSize, hasGps, orientationMatters,
  orientationKept, format: 0=JPEG 1=PNG 2=WebP 3=HEIC).

The core needs real filesystem paths (that is where the atomic rename lives). iOS
gives you those in the app sandbox: copy each picked or shared item into
NSTemporaryDirectory or the caches dir, run the core against that real file, and
the output lands next to it. Same shape as Android's ScrubEngine.

## What else is already done and reusable

- Branding and theme. Dark near-black with a warm lavender accent, matched to
  scrubpony.app. Reuse the exact tokens (see the values block at the bottom).
  Serif for the wordmark and headers, monospace for small labels.
- The app icon. The 1024 master is a magenta-to-violet gradient tile with the
  off-white photo card and the pony, at
  ScrubPonyAndroid/play-assets/scrubpony_icon_master_1024.png. iOS wants a single
  opaque 1024x1024 with no transparency and no rounding (Apple rounds it), so that
  master works directly for the App Store icon and the asset catalog.
- The copy, in six languages. English, German, Spanish, French, Japanese and
  Brazilian Portuguese are already translated in
  ScrubPonyAndroid/app/src/main/res/values*/strings.xml. The wording is done;
  porting is a mechanical move into an iOS String Catalog (.xcstrings) or .strings
  files. Do not re-translate.
- Store copy. The short description, full description and changelog written for
  F-Droid (ScrubPonyAndroid/fastlane/metadata) carry straight over to the App
  Store listing.

## Parity checklist (what the Android app does)

- Two ways in: the system photo picker, and a Files picker, plus receiving photos
  shared from other apps.
- Batch: a whole set at once, with per-file results and a summary line.
- Three ways out: save to the photo library, save to a folder, share clean copies.
- Formats: JPEG, PNG, WebP, HEIC. HEIC is what most phones save.
- Originals never changed; every scrub writes a fresh copy.
- Two options: keep orientation, and strict (also drop the colour profile).
- Bottom nav: Scrub and Settings. First-run tour, replayable from Settings.
- Settings: options, language, links to the source and the rest of the family, and
  open-source licenses.
- No broad permissions: it only sees what you hand it.

## iOS-specific pieces (where it diverges from Android)

- UI: SwiftUI. TabView for Scrub and Settings, a paged TabView for onboarding.
- Picking photos: PhotosPicker (PHPickerViewController). No permission needed to
  pick.
- Picking files: .fileImporter (UIDocumentPicker). No permission needed.
- Receiving shares from other apps: this is the biggest new build. iOS has no
  SEND intent; you add a Share Extension target that accepts public.image, writes
  the items into a shared App Group container, and either processes them in the
  extension or hands off to the main app. Budget real time for this; it is more
  involved than the Android manifest filter.
- Saving to the photo library: PHPhotoLibrary add. Unlike Android, this DOES need
  a usage string, NSPhotoLibraryAddUsageDescription (add-only authorization).
  Picking still needs nothing. So the honest "no permissions" line from Android
  becomes "no permission to pick or scrub; an add-only prompt the first time you
  save into Photos." Worth wording carefully in the copy and the listing.
- Saving to a folder / sharing: UIDocumentPicker export and the share sheet
  (UIActivityViewController).
- Localization: String Catalog. iOS does support a per-app language in Settings,
  but an in-app language switch like the Android one is not natively clean on iOS
  (it wants a relaunch). Decide whether to match Android's in-app picker (with a
  relaunch nudge) or rely on the system per-app language. Flagged as an open
  question below.
- No reproducible-build concern. That was an F-Droid thing; the App Store re-signs
  anyway.

## Distribution

Not F-Droid; that is Android only. The iOS paths are App Store (Apple Developer
Program, App Store Connect, real signing), TestFlight for testing, or sideload
via a self-signed build or AltStore (7-day limit without a paid account). This
choice drives signing, entitlements, and whether the Share Extension and App
Group are provisioned. Settle it before wiring capabilities.

## Standards (same as the rest of the family)

- New project in its own directory: ~/Apps/ScrubPonyIos (PascalCase). Do not nest
  it inside another project.
- Git identity norsehorse-dev, never the personal account. License Apache-2.0 to
  match the family. No AI attribution anywhere in commits, PRs, or docs. See the
  kevin-dev-standards notes.
- App source will be github.com/norsehorse-dev/ScrubPonyIos; core source is
  github.com/norsehorse-dev/ScrubPony. Point the in-app links there.

## Suggested build order

1. Xcode project, vendor the core, add the C shim and bridging header, and get a
   Swift Scrubber wrapper calling sp_scrub. Prove it against the desktop fixtures
   in a unit test on the simulator before any UI.
2. ScrubEngine equivalent: URL to temp file to core to decoded result, format
   detection, output renamed to the real detected format.
3. Scrub screen: PhotosPicker and fileImporter, batch, progress, per-file results,
   summary.
4. Export: save to Photos (add-only prompt), save to Files, share sheet.
5. Theme, Settings, onboarding.
6. Localization port of the six languages.
7. Share Extension: receive images from other apps into the App Group, hand to the
   engine.
8. Icon into the asset catalog, App Store metadata from the fastlane copy.

## Open questions to settle first

- Minimum iOS version. iOS 16 buys PhotosPicker and String Catalog cleanly; iOS 15
  is doable with a bit more work. Pick one.
- Distribution: App Store, TestFlight, or sideload first. Drives signing and
  entitlements.
- In-app language switch like Android, or rely on the iOS per-app language.
- Core as a small SwiftPM C target, or C files straight in the app target with a
  bridging header. SwiftPM is cleaner if the extension also needs the core.
- Does the Share Extension scrub in-process, or just stage into the App Group and
  let the main app do the work on next open.

## Reference values (paste-ready)

Theme tokens (from the warmed Android Theme.kt):

    background   #0B0A0F
    panel        #16141D
    panelHigh    #1C1926
    field        #201D2A
    line         #2A2636
    ink          #F1ECFA
    dim          #948EA6
    accent       #A878E6
    accentBright #CBB2F6
    accentDeep   #7A56A8
    onAccent     #130F1E
    success      #4CC38A
    danger       #EB5757

Icon gradient: #EB57BD (top-left) to #AA2CCD (bottom-right).

Locales: en, de, es, fr, ja, pt-BR.

Links: https://scrubpony.app , https://scrubpony.app/privacy.php ,
https://scrubpony.app/terms.php , https://scrubpony.app/guides .

Format codes in the packed result: 0 JPEG, 1 PNG, 2 WebP, 3 HEIC.
