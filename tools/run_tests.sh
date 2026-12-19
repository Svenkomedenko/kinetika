#!/usr/bin/env bash
# Runs the headless test suite. GODOT may point to the Godot 4.8 binary.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --xr-mode off --fixed-fps 72 --path . --script res://tests/test_runner.gd
