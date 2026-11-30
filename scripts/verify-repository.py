"""Verify the expanded checkout against the reviewed source publication manifest."""
import hashlib
import json
from pathlib import Path

root = Path(__file__).resolve().parent.parent
manifest = json.loads((root / 'docs/verification/repository-manifest.json').read_text())
assert manifest['layout'] == 'expanded', 'Expected a normal expanded checkout'
assert not (root / 'Park_N_Charge_Android_Source.zip').exists(), 'Remove the obsolete root source ZIP'
for name, expected in manifest['sha256'].items():
    relative = Path(name)
    assert not relative.is_absolute() and '..' not in relative.parts, name
    path = root / relative
    assert path.is_file(), f'Missing published source: {name}'
    assert hashlib.sha256(path.read_bytes()).hexdigest() == expected, f'Published source differs: {name}'
print(f"Expanded checkout verified: {len(manifest['sha256'])} source/configuration/asset files match the publication manifest.")
