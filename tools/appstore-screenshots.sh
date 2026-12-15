#!/usr/bin/env bash
# Captures raw App Store screenshots from a Debug simulator build, one set per language, into
# build/screenshots/<device>/<locale>/. tools/frame-screenshots.py then turns them into the framed
# images under fastlane/screenshots/<locale>/ that deliver uploads.
#
# Usage: tools/appstore-screenshots.sh [lang ...]        (default: all eight)
#   tools/appstore-screenshots.sh ru zh-Hans             only those languages, iPhone and iPad
#   SIM_IPHONE="iPhone 17 Pro Max" tools/appstore-screenshots.sh
#   SIM_IPAD=none tools/appstore-screenshots.sh          skip the iPad
#
# iPhone Duo, two more modes, each with the same optional language list:
#   tools/appstore-screenshots.sh --duo-outer    the outer display, into build/screenshots/duo-outer/.
#       Restarts the Duo simulator first: a restarted Duo is folded, and nothing can fold it otherwise.
#   tools/appstore-screenshots.sh --duo-inner    the inner display, into build/screenshots/duo-inner/.
#       Runs on a Duo that is already booted and already open, with nothing restarted, because
#       nothing can open it either: open it by hand in Device Hub first and leave it on its side.
#   SIM_DUO="iPhone Duo" names the simulator. DUO_DISPLAY=<id> overrides the display picked for the Duo (simctl --display).
#
# Each screen is its own launch, chosen by the app's Debug-only launch arguments (App/DebugSupport.swift),
# so nothing is tapped. The language is passed as the app's own stored choice (-app.language) and as
# the system language, so both the app and the system-drawn parts follow it.
set -euo pipefail

MODE=main
case "${1:-}" in
  --duo-outer) MODE=duo-outer; shift ;;
  --duo-inner) MODE=duo-inner; shift ;;
esac

cd "$(dirname "$0")/.."
BUNDLE=com.norsehorse.scrubpony
SCHEME=ScrubPonyIos
OUT=build/screenshots
DERIVED=build/DerivedData
APP="$DERIVED/Build/Products/Debug-iphonesimulator/ScrubPony.app"
SIM_IPHONE="${SIM_IPHONE:-iPhone 17 Pro Max}"
SIM_DUO="${SIM_DUO:-iPhone Duo}"
SCREENS="home results settings onboarding"
LANGS="${*:-en de es fr ja pt-BR ru zh-Hans}"

store_locale() {
  case "$1" in
    en) echo en-US ;; de) echo de-DE ;; es) echo es-ES ;; fr) echo fr-FR ;;
    ja) echo ja ;; pt-BR) echo pt-BR ;; ru) echo ru ;; zh-Hans) echo zh-Hans ;;
    *) echo "unknown language: $1" >&2; exit 1 ;;
  esac
}

system_locale() {
  case "$1" in
    en) echo en_US ;; de) echo de_DE ;; es) echo es_ES ;; fr) echo fr_FR ;;
    ja) echo ja_JP ;; pt-BR) echo pt_BR ;; ru) echo ru_RU ;; zh-Hans) echo zh_CN ;;
  esac
}

# Launch arguments that open the app on one screen.
screen_args() {
  case "$1" in
    home) echo "-skipOnboarding" ;;
    results) echo "-skipOnboarding -seedDemoResults" ;;
    settings) echo "-skipOnboarding -openSettings" ;;
    onboarding) echo "-resetOnboarding" ;;
  esac
}

udid_for() {
  xcrun simctl list devices available -j | python3 -c '
import json, sys
want = sys.argv[1]
data = json.load(sys.stdin)
for runtime, devices in data["devices"].items():
    if "iOS" not in runtime:
        continue
    for d in devices:
        if d["name"] == want:
            print(d["udid"]); sys.exit(0)
sys.exit("no available simulator named %r (xcrun simctl list devices)" % want)
' "$1"
}

for lang in $LANGS; do store_locale "$lang" >/dev/null; done

echo "generating the Xcode project and building $SCHEME for the simulator"
xcodegen generate --quiet
xcodebuild -project ScrubPonyIos.xcodeproj -scheme "$SCHEME" -configuration Debug \
  -destination "generic/platform=iOS Simulator" -derivedDataPath "$DERIVED" build -quiet

pixels() {
  sips -g pixelWidth -g pixelHeight "$1" | awk '/pixelWidth/ {w=$2} /pixelHeight/ {h=$2} END {print w, h}'
}

# App Store sizes for the Duo: outer 1398 x 2034, inner 2853 x 2007. The inner capture comes back
# on its side and a pixel short each way, so it is turned upright here and accepted from 2850 x
# 2005; the framer brings it to the exact size.
check_duo_shot() {
  local kind="$1" file="$2" w h
  read -r w h < <(pixels "$file")
  if [ "$kind" = duo-outer ]; then
    if [ "$w" != 1398 ] || [ "$h" != 2034 ]; then
      echo "$file is ${w}x${h}, not 1398x2034. The Duo has to be folded for the outer set." >&2
      exit 1
    fi
  else
    if [ "$h" -gt "$w" ]; then
      sips -r 90 "$file" >/dev/null
      read -r w h < <(pixels "$file")
    fi
    if [ "$w" -lt 2850 ] || [ "$h" -lt 2005 ]; then
      echo "$file is ${w}x${h}, not the inner display (about 2853x2007)." >&2
      echo "Open the Duo in Device Hub, leave it on its side with ScrubPony on the big screen, and run this again." >&2
      echo "If it is open and this still happens, simctl is capturing the outer display: try DUO_DISPLAY=<id> with the id simctl lists for it." >&2
      exit 1
    fi
  fi
}

# The Duo simulator has two displays and simctl will not pick one. It lists them when asked for a
# screenshot without --display, as "--display=<id>  <name> <width>x<height>"; the outer one is
# 1398 x 2034 and the inner one is the large one.
duo_display() {
  local udid="$1" kind="$2" probe listing
  probe="$(mktemp).png"
  listing=$(xcrun simctl io "$udid" screenshot --type png "$probe" 2>&1 >/dev/null || true)
  if [ "$kind" = duo-outer ]; then
    printf '%s\n' "$listing" | sed -n 's/.*--display=\([^ ]*\) .* 1398x2034.*/\1/p' | head -n 1
  else
    printf '%s\n' "$listing" | grep -E ' (2007x2853|2853x2007|2006x2852|2852x2006)' | sed -n 's/.*--display=\([^ ]*\) .*/\1/p' | head -n 1
  fi
}

capture_device() {
  local kind="$1" name="$2"
  local udid
  udid=$(udid_for "$name")
  echo "$kind: $name ($udid)"
  local display_args=()
  if [ "$kind" = duo-inner ]; then
    if ! xcrun simctl list devices | grep -F "$udid" | grep -q Booted; then
      echo "$name is not booted. Open it in Device Hub, unfold it, then run this again." >&2
      exit 1
    fi
  else
    # A restarted Duo is folded, which is what the outer set needs.
    if [ "$kind" = duo-outer ]; then xcrun simctl shutdown "$udid" 2>/dev/null || true; fi
    xcrun simctl boot "$udid" 2>/dev/null || true
    xcrun simctl bootstatus "$udid" -b >/dev/null
  fi
  case "$kind" in
    duo-*)
      local display="${DUO_DISPLAY:-}"
      if [ -z "$display" ]; then display=$(duo_display "$udid" "$kind"); fi
      if [ -n "$display" ]; then
        display_args=(--display="$display")
        echo "$kind: capturing display $display"
      fi
      ;;
  esac
  xcrun simctl ui "$udid" appearance dark
  xcrun simctl status_bar "$udid" override --time 9:41 --batteryState charged --batteryLevel 100 \
    --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --operatorName ""
  xcrun simctl install "$udid" "$APP"
  launch_err="$(mktemp)"

  for lang in $LANGS; do
    local locale dir n
    locale=$(store_locale "$lang")
    dir="$OUT/$kind/$locale"
    mkdir -p "$dir"
    n=1
    for screen in $SCREENS; do
      xcrun simctl terminate "$udid" "$BUNDLE" 2>/dev/null || true
      launched=0
      for attempt in 1 2 3 4 5; do
        # shellcheck disable=SC2046
        if xcrun simctl launch "$udid" "$BUNDLE" $(screen_args "$screen") \
            -app.language "$lang" -AppleLanguages "($lang)" -AppleLocale "$(system_locale "$lang")" \
            >/dev/null 2>"$launch_err"; then
          launched=1; break
        fi
        sleep 5
      done
      if [ "$launched" != 1 ]; then cat "$launch_err" >&2; exit 3; fi
      sleep 4
      local file="$dir/${n}_${screen}.png"
      xcrun simctl io "$udid" screenshot --type png ${display_args[@]+"${display_args[@]}"} "$file" >/dev/null
      case "$kind" in duo-*) check_duo_shot "$kind" "$file" ;; esac
      echo "$file"
      n=$((n + 1))
    done
  done

  xcrun simctl terminate "$udid" "$BUNDLE" 2>/dev/null || true
  xcrun simctl status_bar "$udid" clear
}

if [ "$MODE" != main ]; then
  capture_device "$MODE" "$SIM_DUO"
  echo "raw Duo captures in $OUT/$MODE; now: python3 tools/frame-screenshots.py"
  exit 0
fi

capture_device iphone "$SIM_IPHONE"

# iPad: the 13-inch class App Store Connect asks for. Set SIM_IPAD to pick another, or SIM_IPAD=none to skip.
if [ "${SIM_IPAD:-}" != "none" ]; then
  ipad="${SIM_IPAD:-}"
  if [ -z "$ipad" ]; then
    for candidate in "iPad Pro 13-inch (M5)" "iPad Pro 13-inch (M4)" "iPad Pro (12.9-inch) (6th generation)"; do
      if xcrun simctl list devices available | grep -q "$candidate ("; then ipad="$candidate"; break; fi
    done
  fi
  if [ -n "$ipad" ]; then
    capture_device ipad "$ipad"
  else
    echo "no 13-inch iPad simulator found; create one in Xcode or set SIM_IPAD" >&2
  fi
fi

echo "raw captures in $OUT; now: python3 tools/frame-screenshots.py"
