#!/usr/bin/env bash
set -euo pipefail
task_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$task_root/app"
# CI prebuilds before starting the emulator to avoid CPU/memory contention.
# Preserve standalone use by building only when the native project is missing.
if [[ ${1:-} == --prepare || ! -f build/app/outputs/flutter-apk/app-debug.apk ]]; then
  flutter build apk --debug --target integration_test/smoke_test.dart --target-platform android-x64 --dart-define-from-file=config.staging.json 2>&1 | tee android-smoke-build.log
fi
if [[ ${1:-} == --prepare ]]; then
  ./android/gradlew --stop
  exit 0
fi
flutter test integration_test/smoke_test.dart --dart-define-from-file=config.staging.json -d emulator-5554 --reporter expanded 2>&1 | tee android-smoke.log
