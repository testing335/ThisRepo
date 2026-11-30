#!/usr/bin/env bash
set -euo pipefail
task_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mode="${1:-debug}"
[[ "$mode" == debug || "$mode" == release ]] || { echo 'Usage: build-android.sh debug|release [configuration.json]' >&2; exit 1; }
task_config="${2:-$task_root/app/config.json}"
if [[ "$mode" == debug && $# -lt 2 && ! -f "$task_config" ]]; then
  task_config="$task_root/app/config.staging.json"
fi
python3 "$task_root/scripts/validate-config.py" "$task_config" "$mode"
bash "$task_root/scripts/bootstrap-android.sh"
cd "$task_root/app"
flutter pub get
dart format lib test integration_test
flutter analyze --fatal-infos
flutter test --coverage
if [[ "$mode" == release ]]; then
  [[ -f android/key.properties ]] || { echo 'Release signing key.properties is required. Debug signing is never substituted.' >&2; exit 1; }
  [[ "${PNC_RELEASE_GATES_APPROVED:-}" == yes ]] || { echo 'Review docs/RELEASE_GATES.md and set PNC_RELEASE_GATES_APPROVED=yes only after passing every gate.' >&2; exit 1; }
  flutter build apk --release --split-per-abi --dart-define-from-file="$task_config"
  flutter build appbundle --release --dart-define-from-file="$task_config"
else
  flutter build apk --debug --dart-define-from-file="$task_config"
fi
