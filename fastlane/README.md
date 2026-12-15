fastlane documentation
----

# Installation

Make sure you have the latest version of the Xcode command line tools installed:

```sh
xcode-select --install
```

For _fastlane_ installation instructions, see [Installing _fastlane_](https://docs.fastlane.tools/#installing-fastlane)

# Available Actions

## iOS

### ios generate

```sh
[bundle exec] fastlane ios generate
```

Generate the Xcode project (xcodegen) -- run whenever project.yml or a source file list changes

### ios build

```sh
[bundle exec] fastlane ios build
```

Archive and export a release .ipa (automatic signing, solo team)

### ios screenshots

```sh
[bundle exec] fastlane ios screenshots
```

Capture raw iPhone and iPad screenshots on the simulator, then frame them. langs:"ru zh-Hans" limits the languages.

### ios duo

```sh
[bundle exec] fastlane ios duo
```

Capture the iPhone Duo outer display (restarts the Duo simulator so it is folded). The inner set is scripts/duo_inner_screenshots.sh

### ios frame

```sh
[bundle exec] fastlane ios frame
```

Re-frame the raw captures under build/screenshots into fastlane/screenshots (no simulator needed)

### ios creative

```sh
[bundle exec] fastlane ios creative
```

Render the Header and Search Results assets into fastlane/creative, with a contact sheet

### ios release

```sh
[bundle exec] fastlane ios release
```

Update release: build and upload the binary plus What's New and promotional text only (no other listing text, no screenshots). Releases automatically once approved. Does NOT submit by default -- run with submit:true when ready.

### ios upload_metadata

```sh
[bundle exec] fastlane ios upload_metadata
```

Upload localized App Store text only -- name, subtitle, keywords, description, promo, release notes. No binary, no screenshots.

### ios upload_screenshots

```sh
[bundle exec] fastlane ios upload_screenshots
```

Upload only the framed screenshots in fastlane/screenshots (plain overwrite). No binary, no metadata.

### ios nuke_screenshots

```sh
[bundle exec] fastlane ios nuke_screenshots
```

Delete EVERY screenshot from the editable App Store version, all locales -- clears stuck/duplicated assets the ASC UI can't remove

### ios fix_screenshots

```sh
[bundle exec] fastlane ios fix_screenshots
```

Repair the screenshot set: make ASC exactly match fastlane/screenshots. Touches neither metadata nor the binary.

----

This README.md is auto-generated and will be re-generated every time [_fastlane_](https://fastlane.tools) is run.

More information about _fastlane_ can be found on [fastlane.tools](https://fastlane.tools).

The documentation of _fastlane_ can be found on [docs.fastlane.tools](https://docs.fastlane.tools).
