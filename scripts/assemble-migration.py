#!/usr/bin/env python3
from pathlib import Path
import sys
root=Path(__file__).resolve().parent.parent
target=Path(sys.argv[1])
parts=[]
for name in ['schema.sql','helpers.sql','read_api.sql','mutate_api.sql','retention.sql','system_api.sql','default_policy.sql','indexes.sql']:
 text=(root/'database'/name).read_text()
 # Migrations are applied in one transaction by the migration runner.
 lines=[s for s in text.splitlines() if s.strip().lower() not in ('begin;','commit;')]
 parts.append('-- Source: database/'+name+'\n'+'\n'.join(lines))
if target.exists() and target.stat().st_size:raise SystemExit('Refusing to overwrite a nonempty migration.')
target.write_text('\n\n'.join(parts)+'\n')
