#!/bin/sh
# Marking tests. Optional: a word from a case name to run only those.
cd "$(dirname "$0")/../.." || exit 1
G="${GODOT:-../engine/mac/Godot.app/Contents/MacOS/Godot}"
for f in ledger detectors script adapter coach tests/sim tests/run_tests; do
  "$G" --headless --xr-mode off --check-only --path . --script "res://coach/$f.gd" 2>&1 | grep -A1 "SCRIPT ERROR" && exit 2
done
exec "$G" --headless --xr-mode off --path . --script res://coach/tests/run_tests.gd -- "only=$1" 2>&1
