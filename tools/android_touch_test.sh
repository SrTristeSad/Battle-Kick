#!/bin/sh
# Open the installed app; exercise actual touch controls using ALPHA_TEST.md.
# No fixed screen coordinates or destructive setup changes.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
exec python3 "$ROOT/tools/android_test.py" --launch "$@"
