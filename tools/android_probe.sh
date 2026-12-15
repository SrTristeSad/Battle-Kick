#!/bin/sh
# Collect a recent, app-scoped log without changing settings or logcat.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
LOG=${1:-"$ROOT/build/android/BattleKick-Android.log"}
if [ "$#" -gt 0 ]; then shift; fi
exec python3 "$ROOT/tools/android_test.py" --log "$LOG" "$@"
