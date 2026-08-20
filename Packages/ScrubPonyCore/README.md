# ScrubPonyCore

The metadata-scrubbing engine for ScrubPony on iOS, as a local Swift package.
It vendors the same C core the desktop and Android apps use — unmodified — and
exposes it to Swift through one thin bridge. No scrubbing logic lives in Swift.

## Layout

    Sources/
      CScrubPony/          C target
        include/
          sp_scrub.h       the only public header
          module.modulemap module CScrubPony { header "sp_scrub.h" }
        core/              vendored verbatim from github.com/norsehorse-dev/ScrubPony
        sp_scrub.c         the bridge (de-JNI'd port of scrubpony_jni.c)
      ScrubPonyCore/       Swift target
        Scrubber.swift     the public Swift API
    Tests/
      ScrubPonyCoreTests/
        ScrubberParityTests.swift   golden-value parity gate
        Fixtures/                   synthetic test images from the desktop repo

`sp_scrub.h` is the only header the module exposes; every core type stays
private, so the Swift side sees nothing but paths, ints, and a packed result.

## Usage

```swift
import ScrubPonyCore

let result = try Scrubber.scrub(input: sandboxCopyURL, output: cleanCopyURL)
if result.didScrub {
    // result.dropped, result.hadGPS, result.format, result.outputSize ...
} else if result.isUnsupported {
    // valid image, but the core won't rewrite this layout
} else {
    // result.status.message
}
```

Options:

```swift
Scrubber.scrub(input: a, output: b,
               options: ScrubOptions(strict: true, keepOrientation: false))
```

### ScrubEngine (the batch layer)

`Scrubber` is the low-level, one-file bridge. `ScrubEngine` is what the UI and
the Share Extension actually call: it stages each input into the sandbox, runs
the core, renames the output to the real detected format, and tallies a batch.

```swift
let engine = try ScrubEngine()               // or ScrubEngine(workingDirectory: appGroupURL)
let summary = engine.scrub([
    ScrubInput(url: pickedURL, displayName: "IMG_0001.HEIC"),
    ScrubInput(url: sharedURL)
], options: .default)

summary.scrubbed        // how many had metadata removed
summary.alreadyClean    // already had nothing to remove
summary.unsupported     // not a supported container, or a HEIC layout the core won't touch
summary.withGPS         // how many were carrying location
for r in summary.results { r.outcome; r.message; r.outputURL }
```

Batches are processed **sequentially** on purpose: one file is fully done and
released before the next, keeping peak memory flat for the Share Extension.
Originals are never modified — every input is copied into the working directory
first, and clean copies land in `engine.outputDirectory`.

The core needs **real filesystem paths** because its atomic write is a
temp-file-then-rename in the output's directory. On iOS, copy the picked or
shared item into the app sandbox (temp/caches) first, point `input` at that
copy and `output` at a sibling path, then move the clean copy where it needs to
go. The original at `input` is never modified.

## The packed result

`sp_scrub` returns a `long[9]`, the same layout Android's `ScrubStats.kt`
decodes:

| index | meaning |
|-------|---------|
| 0 | status (0 = ok) |
| 1 | dropped segments |
| 2 | kept segments |
| 3 | input size |
| 4 | output size |
| 5 | had GPS (1/0) |
| 6 | orientation mattered (1/0) |
| 7 | orientation re-emitted (1/0) |
| 8 | format: 0 JPEG, 1 PNG, 2 WebP, 3 HEIC |

`Scrubber` unpacks this into `ScrubResult` for you.

## Tests

`swift test` (macOS) or run the test target on the simulator. `ScrubberParityTests`
runs `sp_scrub` over the desktop synthetic fixtures and checks the packed result
against known-good values — the iOS port of `tests/run_golden.sh`. If those
assertions drift, the core's behaviour changed; investigate before shipping.

## Updating the core

`Sources/CScrubPony/core/` is a verbatim copy from
`github.com/norsehorse-dev/ScrubPony`. To update, re-copy the same file set the
Android app vendors (everything except `main.c` and `walk.c`), rebuild, and
re-run the parity tests. Never edit the core in place here.
