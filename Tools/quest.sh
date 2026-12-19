#!/usr/bin/env bash
# Kinetika: setup, build and install for Meta Quest 3S (macOS / Linux).
# Usage: UNITY_EXE=/path/to/Unity Tools/quest.sh [packages|configure|build|install|all] [--development] [--with-meta-sdk]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STEP="${1:-all}"; shift || true
DEV=""; META=""
for a in "$@"; do
  case "$a" in
    --development) DEV="-development" ;;
    --with-meta-sdk) META="-withMetaSdk" ;;
  esac
done
APK="$ROOT/Builds/Android/Kinetika.apk"
mkdir -p "$ROOT/Logs"

unity() { # method log [extra]
  [ -x "${UNITY_EXE:-}" ] || { echo "Set UNITY_EXE to the Unity editor binary"; exit 1; }
  echo ">> Unity $1 (log: $ROOT/Logs/$2)"
  "$UNITY_EXE" -batchmode -projectPath "$ROOT" -buildTarget Android -executeMethod "$1" -logFile "$ROOT/Logs/$2" ${3:-}
}

case "$STEP" in packages|all) unity Kinetika.EditorBootstrap.PackageInstaller.InstallFromCommandLine setup-packages.log "$META" ;; esac
case "$STEP" in configure|all) unity Kinetika.EditorTools.XR.ProjectConfigurator.ConfigureFromCommandLine setup-configure.log ;; esac
case "$STEP" in build|all) unity Kinetika.EditorTools.BuildScript.BuildQuestAPK build.log "$DEV" ;; esac
case "$STEP" in install|all)
  adb devices
  adb install -r "$APK"
  adb shell am start -n com.kinetika.vrsandbox/com.unity3d.player.UnityPlayerActivity
  echo "Logs: adb logcat -s Unity" ;;
esac
