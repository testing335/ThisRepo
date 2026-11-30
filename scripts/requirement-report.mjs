import {readFileSync, writeFileSync} from 'node:fs';
import {resolve} from 'node:path';

const root = resolve(import.meta.dirname, '..');
const coverage = JSON.parse(readFileSync(resolve(root, 'docs/requirement-coverage.json'), 'utf8'));
const evidence = JSON.parse(readFileSync(resolve(root, 'docs/verification/current.json'), 'utf8'));
const cell = value => String(value ?? '').replaceAll('|', '\\|').replaceAll('\n', ' ');
const lines = [
  '# Requirement coverage and remaining work', '',
  `Updated ${coverage.as_of}. All 60 functional and 24 non-functional requirements are mapped. Complete accepted requirements: **${coverage.accepted_requirements}**. Source presence and narrow automated checks do not establish full acceptance.`, '',
  `Latest fully verified build: **${evidence.latest_verified_build.version}**, [CI ${evidence.latest_verified_build.run_id}](${evidence.latest_verified_build.url}): strict analysis, ${evidence.latest_verified_build.flutter_tests} Flutter tests, rules/database checks, Android debug/admin web compilation and signed-out native smoke on API 29/36 passed.`, '',
  `Current source: **${evidence.current_source.version}** — ${evidence.current_source.scope}; Flutter verification: ${evidence.current_source.flutter_verification}. See [code standards](CODE_STANDARDS.md), [maps](MAPS.md), [build evidence](verification/current.json) and [release gates](RELEASE_GATES.md).`, '',
  'External merchant, push/scanner configuration, complete authenticated journeys, all-screen visual review, production signing, load/usability and backup/restore evidence remain acceptance work.', '',
];
for (const [prefix, title] of [['FR-', 'Functional requirements'], ['NFR-', 'Non-functional requirements']]) {
  lines.push('## ' + title, '', '| ID / requirement | Source references | Status | Evidence or required verification |', '|---|---|---|---|');
  for (const item of coverage.requirements.filter(item => item.id.startsWith(prefix))) {
    lines.push(`| ${cell(item.id)} — ${cell(item.title)} | ${item.sources.map(source => '`' + source + '`').join('<br>')} | ${cell(item.status)} | ${cell(item.evidence_or_gap)} |`);
  }
  lines.push('');
}
const output = lines.join('\n');
const path = resolve(root, 'docs/REQUIREMENT_COVERAGE.md');
if (process.argv.includes('--check')) {
  if (readFileSync(path, 'utf8') !== output) {
    console.error('Requirement report is stale. Run node scripts/requirement-report.mjs.');
    process.exitCode = 1;
  }
} else {
  writeFileSync(path, output);
}
