#!/usr/bin/env bash
set -euo pipefail
task_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
command -v flutter >/dev/null || { echo 'Flutter 3.47.6 is required; no Android files were generated.' >&2; exit 1; }
flutter --version --machine | python3 -c 'import sys,json;v=json.load(sys.stdin);assert v["frameworkVersion"]=="3.47.6", "Use the pinned Flutter 3.47.6 release"'
if [[ ! -f "$task_root/app/android/gradlew" ]]; then
  task_tmp="$(mktemp -d)"
  trap 'rm -rf "$task_tmp"' EXIT
  flutter create --platforms=android --org pk.parkncharge --project-name park_n_charge --android-language kotlin --no-pub "$task_tmp/generated"
  mkdir -p "$task_root/app/android"
  cp -R "$task_tmp/generated/android/." "$task_root/app/android/"
fi
cp -R "$task_root/android-overlay/." "$task_root/app/android/"
chmod +x "$task_root/app/android/gradlew"
echo 'Android project generated using the pinned Flutter template and reviewed overlay.'
