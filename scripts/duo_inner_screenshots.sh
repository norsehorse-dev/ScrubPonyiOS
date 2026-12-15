#!/usr/bin/env bash
# Captures the iPhone Duo inner-display App Store screenshots. Open the Duo simulator in Device
# Hub first, leave it on its side with ScrubPony on the big screen, then run this. Nothing here
# restarts the simulator, because a restarted Duo is folded.
#
# Usage: scripts/duo_inner_screenshots.sh [lang ...]     (default: all eight)
set -euo pipefail
cd "$(dirname "$0")/.."
exec tools/appstore-screenshots.sh --duo-inner "$@"
