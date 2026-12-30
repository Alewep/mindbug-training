#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [ ! -f android/gradlew ]; then
if [ -e android ]; then echo 'Incomplete Android scaffold' >&2; exit 1; fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
flutter create --platforms=android --org fr.alewep --project-name mindbug_training --no-pub "$tmp/mindbug_training"
cp -R "$tmp/mindbug_training/android" ./android
cp "$tmp/mindbug_training/.metadata" ./.metadata
fi
cp scripts/android/MainActivity.kt android/app/src/main/kotlin/fr/alewep/mindbug_training/MainActivity.kt
cp scripts/android/AppUpdater.kt android/app/src/main/kotlin/fr/alewep/mindbug_training/AppUpdater.kt
python3 scripts/android/patch_manifest.py
