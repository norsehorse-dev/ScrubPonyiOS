# App Store metadata & fastlane

App Store Connect listing text for `fastlane deliver`, localized in all six
languages the app ships: `en-US`, `de-DE`, `es-ES`, `fr-FR`, `ja`, `pt-BR`.

Each `metadata/<locale>/` has `name`, `subtitle`, `keywords`, `description`,
`promotional_text`, `release_notes`, `support_url`, `marketing_url`. App-level
files at `metadata/` root: `copyright`, `primary_category`.

Optimized per the metadata rules: `name` and `subtitle` carry distinct search
terms (name leads with the action, subtitle names formats), `keywords` are single
words that don't repeat name/subtitle words, and technical tokens (EXIF, GPS,
JPEG, HEIC, PNG, WebP) are left untranslated. All fields are within the App Store
limits (name 30, subtitle 30, keywords 100, promo 170).

## Uploading

The shared NorseHorse App Store Connect API key is already wired: `.env` at the
repo root holds `ASC_KEY_ID` / `ASC_ISSUER_ID` / `ASC_KEY_FILEPATH`, and the key
is at `fastlane/AuthKey_C56M689AC5.p8`. The signing team (`4AVJZV35G8`) is set in
`project.yml` and the `Appfile`. All of these are gitignored.

Push the localized text for every locale — no binary, no screenshots:

```
bundle exec fastlane ios upload_metadata
```

`fix_screenshots` syncs the screenshot set the same way.

The `.env`, the `.p8`, and `metadata/review_information/` are gitignored.

## Before submitting

- **Fill `metadata/review_information/phone_number.txt`** with a real number (it
  ships a placeholder). This directory exists so a first-ever `deliver` creates
  the App Review record instead of crashing on "No data".
- **Privacy policy URL** (App Store Connect, app-level, not a metadata file):
  https://scrubpony.app/privacy.php
- **Screenshots**: run `fastlane ios screenshots` (2 devices × 6 languages ×
  4 screens), then `upload_screenshots`.
- **Binary**: `bundle exec fastlane ios release` builds and uploads (signing team
  and API key are already configured); add `submit:true` to also submit for
  review. Export compliance is pre-answered via `ITSAppUsesNonExemptEncryption: NO`.

## Lanes

- `generate` — run `xcodegen generate`.
- `screenshots` — capture the 2×6×4 matrix.
- `upload_metadata` — localized text only, all six locales.
- `fix_screenshots` — checksum-sync the screenshots (run `nuke_screenshots`
  first if stuck failed-processing assets exist).
- `nuke_screenshots` — delete every screenshot the ASC UI won't.
- `build` — signed App Store `.ipa` into `build/`.
- `release [submit:true]` — build + upload the binary with What's New and promotional text only; releases automatically once approved.

App bundle id: `com.norsehorse.scrubpony`.
