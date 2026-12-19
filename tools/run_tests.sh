#!/usr/bin/env bash
# Runs every headless test suite (tests/test_*.gd). GODOT may point to the Godot 4.8 binary.
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
status=0
for suite in tests/test_*.gd; do
  echo "=== $suite"
  "$GODOT" --headless --xr-mode off --fixed-fps 72 --path . --script "res://$suite" || status=1
done
exit $status
