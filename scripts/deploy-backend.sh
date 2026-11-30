#!/usr/bin/env bash
set -euo pipefail
task_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
task_project="${1:-}"
[[ "$task_project" =~ ^[a-z0-9]{20}$ ]] || { echo 'Pass the explicitly selected Supabase project reference.' >&2; exit 1; }
bash "$task_root/scripts/prepare-backend.sh"
cd "$task_root"
[[ "${PNC_DEPLOY_REVIEWED:-}" == yes ]] || { echo 'Review the source, target project and migration before setting PNC_DEPLOY_REVIEWED=yes.' >&2; exit 1; }
supabase link --project-ref "$task_project"
supabase db push
for function in payments files routes account notifications settlements; do
  supabase functions deploy "$function" --project-ref "$task_project" --no-verify-jwt
done
echo 'Set server secrets securely, approve the policy, enable MFA, and schedule the authenticated notification worker before release.'
