#!/usr/bin/env bash
# Builds the Meta Quest APK headlessly.
#
#   tools/build_apk.sh [debug|release]
#
# Environment:
#   GODOT         Godot 4.8 editor binary (default: godot)
#   ANDROID_HOME  Android SDK with platform-tools, build-tools 36.1.0, platforms;android-36
#   JAVA_HOME     JDK 17 or newer
#   GODOT_ANDROID_KEYSTORE_DEBUG_PATH / _USER / _PASSWORD    (optional, debug keystore)
#   GODOT_ANDROID_KEYSTORE_RELEASE_PATH / _USER / _PASSWORD  (required for release)
# Never commit keystores or passwords: pass them through the environment.
set -euo pipefail
cd "$(dirname "$0")/.."
MODE="${1:-debug}"
GODOT="${GODOT:-godot}"
: "${ANDROID_HOME:?ANDROID_HOME must point to the Android SDK}"
JAVA_HOME="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")}"

# Point the editor settings at the SDK and JDK (Godot reads them from there).
VER="$("$GODOT" --version | cut -d. -f1-2)"
SETTINGS="${XDG_CONFIG_HOME:-$HOME/.config}/godot/editor_settings-${VER}.tres"
if [ ! -f "$SETTINGS" ]; then
  "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
fi
if [ -f "$SETTINGS" ]; then
  sed -i "/^export\/android\/android_sdk_path/d; /^export\/android\/java_sdk_path/d" "$SETTINGS"
  # Append under the [resource] section (last section of the file).
  printf 'export/android/android_sdk_path = "%s"\nexport/android/java_sdk_path = "%s"\n' "$ANDROID_HOME" "$JAVA_HOME" >> "$SETTINGS"
fi

"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
mkdir -p build
OUT="build/kinetika-quest-${MODE}.apk"
EXTRA=()
[ -d android/build ] || EXTRA+=(--install-android-build-template)
"$GODOT" --headless --xr-mode off --path . "${EXTRA[@]}" "--export-${MODE}" "Meta Quest" "$OUT"
ls -l "$OUT"
