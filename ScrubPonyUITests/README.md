# ScrubPonyUITests

The fastlane screenshot UI test target. It contains exactly one test —
`ScrubPonySnapshotTests.testCaptureScreenshots` — which the `ScrubPonySnapshots`
scheme runs to produce the App Store screenshot matrix.

## One file you must add before this builds

`SnapshotHelper.swift` (fastlane's `setupSnapshot` / `snapshot` helper) is not
committed here. Drop in the known-good copy from a sibling app:

```
cp ~/Apps/VaultPony/VaultPonyUITests/SnapshotHelper.swift ~/Apps/ScrubPonyIos/ScrubPonyUITests/
```

(or run `fastlane snapshot init` in the repo root, which writes the same file).
Then `xcodegen generate` and the target compiles.
