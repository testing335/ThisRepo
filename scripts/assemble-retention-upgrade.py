#!/usr/bin/env python3
"""Fill a CLI-created upgrade without running housekeeping or touching records."""
from pathlib import Path
import sys

root = Path(__file__).resolve().parent.parent
target = Path(sys.argv[1])
if not target.is_file():
    raise SystemExit('The Supabase CLI must create the migration file first.')
if target.stat().st_size:
    raise SystemExit('Refusing to overwrite a nonempty migration.')
parts = []
for name in ['retention.sql', 'system_api.sql']:
    source = (root / 'database' / name).read_text()
    if name == 'system_api.sql':
        source = source.split('create function public.pnc_system', 1)[0]
    parts.append('-- Source: database/' + name + '\n' + '\n'.join(
        line for line in source.splitlines()
        if line.strip().lower() not in ('begin;', 'commit;')
    ))
target.write_text('\n\n'.join(parts) + '\n')
