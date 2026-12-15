#!/bin/sh
# Install an already-built Battle Kick APK without removing app data.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
APK=${1:-"$ROOT/build/android/BattleKick.apk"}
if [ "$#" -gt 0 ]; then shift; fi
exec python3 "$ROOT/tools/android_test.py" --apk "$APK" "$@"
