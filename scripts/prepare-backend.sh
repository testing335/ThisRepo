#!/usr/bin/env bash
set -euo pipefail
task_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$task_root"
command -v supabase >/dev/null || { echo 'Install the official Supabase CLI first.' >&2; exit 1; }
[[ "$(supabase --version)" == 2.120.0 ]] || { echo 'Use the pinned Supabase CLI 2.120.0.' >&2; exit 1; }
if [[ ! -f supabase/config.toml ]]; then
  supabase init
fi
mkdir -p supabase/functions supabase/tests
cp -R backend/functions/. supabase/functions/
cp database/tests/*.sql supabase/tests/
if [[ ! -f supabase/.pnc-initial-migration ]]; then
  # The hosted tool already generated real history for the configured staging
  # project. Reuse that exported migration; never invent a second initial one.
  task_existing="$(find supabase/migrations -maxdepth 1 -name '*_park_n_charge_initial.sql' -type f | sort | tail -n 1)"
  if [[ -n "$task_existing" ]]; then
    printf '%s\n' "$task_existing" > supabase/.pnc-initial-migration
  else
  # The CLI creates the timestamped filename; source code never invents one.
  supabase migration new park_n_charge_initial
  task_migration="$(find supabase/migrations -maxdepth 1 -name '*_park_n_charge_initial.sql' -type f | sort | tail -n 1)"
  [[ -n "$task_migration" ]] || { echo 'The CLI did not create the migration.' >&2; exit 1; }
  python3 scripts/assemble-migration.py "$task_migration"
  printf '%s\n' "$task_migration" > supabase/.pnc-initial-migration
  fi
fi
# Older installations reuse the original hosted schema. Give the new internal
# helpers their own CLI-created migration instead of rewriting that history.
task_retention_migration="$(find supabase/migrations -maxdepth 1 -name '*_protect_related_retention_evidence.sql' -type f | sort | tail -n 1)"
if [[ -z "$task_retention_migration" ]]; then
  supabase migration new --help >/dev/null
  supabase migration new protect_related_retention_evidence
  task_retention_migration="$(find supabase/migrations -maxdepth 1 -name '*_protect_related_retention_evidence.sql' -type f | sort | tail -n 1)"
  [[ -n "$task_retention_migration" ]] || { echo 'The CLI did not create the retention migration.' >&2; exit 1; }
  python3 scripts/assemble-retention-upgrade.py "$task_retention_migration"
fi
python3 scripts/configure-supabase.py
echo 'Backend project prepared. Review the generated migration before applying it.'
