#!/usr/bin/env bash
set -euo pipefail
task_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
task_config="${1:-$task_root/app/config.json}"
python3 "$task_root/scripts/validate-config.py" "$task_config" debug
command -v flutter >/dev/null || { echo 'Flutter 3.47.6 is required.' >&2; exit 1; }
flutter --version --machine | python3 -c 'import sys,json;assert json.load(sys.stdin)["frameworkVersion"]=="3.47.6"'
if [[ ! -f "$task_root/app/web/index.html" ]]; then
  task_tmp="$(mktemp -d)"
  trap 'rm -rf "$task_tmp"' EXIT
  flutter create --platforms=web --project-name park_n_charge --no-pub "$task_tmp/generated"
  cp -R "$task_tmp/generated/web" "$task_root/app/web"
fi
cd "$task_root/app"
flutter pub get
dart format lib test integration_test
flutter analyze --fatal-infos
flutter build web --release --dart-define-from-file="$task_config"
echo 'Serve app/build/web over HTTPS. Administrator permissions and MFA remain server-enforced.'
