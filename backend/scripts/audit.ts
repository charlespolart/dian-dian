/**
 * The dependency audit (Security workflow): `npm audit --json`, judged by
 * `auditVerdict` against `audit-allowlist.json`. Exit 1 when an advisory
 * blocks. Run from backend/: npx tsx scripts/audit.ts
 */
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { auditVerdict, type Allowed } from '../src/lib/auditGate.js';

let output: string;
try {
  output = execFileSync('npm', ['audit', '--json'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'] });
} catch (err) {
  // npm audit exits non-zero whenever it finds anything: its report is still on stdout.
  output = (err as { stdout?: string }).stdout ?? '';
}
const allowlist = (JSON.parse(readFileSync(new URL('../audit-allowlist.json', import.meta.url), 'utf8')) as { allowed: Allowed[] }).allowed;
const { blocking, waiting } = auditVerdict(JSON.parse(output || '{}'), allowlist, new Date());
for (const w of waiting) console.log(`held back until ${w.until}: ${w.id} (${w.severity}, ${w.package}) — ${w.reason}`);
for (const b of blocking) console.error(`BLOCKS: ${b.id} (${b.severity}, ${b.package}) ${b.title}`);
if (blocking.length > 0) {
  console.error(`${blocking.length} high or critical advisor${blocking.length === 1 ? 'y' : 'ies'}: fix it, or name it in audit-allowlist.json with a reason and a date.`);
  process.exit(1);
}
console.log('audit: no high or critical advisory to act on.');
