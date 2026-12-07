/**
 * The dependency audit of the Security workflow (`scripts/audit.ts`): a high
 * or critical advisory fails the check, unless `audit-allowlist.json` names
 * it with a reason and a date — the day it blocks again, so that nothing is
 * silenced for good. `npm audit` alone cannot leave one advisory out: on a
 * day one has no fix, the only way left was to switch the whole step off,
 * which is how thirteen advisories piled up unseen until 2026-12-07 (review
 * of the out-of-lot batch, M13).
 */

export type Allowed = { id: string; reason: string; until: string };
export type Finding = { id: string; title: string; severity: string; package: string };

const BLOCKS = new Set(['high', 'critical']);

/** What blocks the check and what the list holds back, from the output of `npm audit --json`. */
export function auditVerdict(report: unknown, allowlist: Allowed[], today: Date): { blocking: Finding[]; waiting: (Finding & Allowed)[] } {
  for (const entry of allowlist) {
    if (!/^GHSA-[0-9a-z]{4}-[0-9a-z]{4}-[0-9a-z]{4}$/.test(entry.id) || !entry.reason?.trim() || !/^\d{4}-\d{2}-\d{2}$/.test(entry.until)) {
      throw new Error(`audit-allowlist.json: each entry needs a GHSA id, a reason and a date (YYYY-MM-DD): ${JSON.stringify(entry)}`);
    }
  }
  const r = report as { error?: { code?: string; summary?: string }; vulnerabilities?: Record<string, { via?: unknown[] }> } | null;
  if (r?.error) throw new Error(`npm audit failed: ${r.error.code ?? ''} ${r.error.summary ?? ''}`.trim());
  if (!r || typeof r.vulnerabilities !== 'object' || r.vulnerabilities === null) throw new Error('npm audit gave no report');

  const found = new Map<string, Finding>();
  for (const vulnerability of Object.values(r.vulnerabilities)) {
    for (const via of vulnerability.via ?? []) {
      if (typeof via !== 'object' || via === null) continue; // through another package: counted there
      const a = via as { url?: string; title?: string; severity?: string; name?: string };
      if (!a.severity || !BLOCKS.has(a.severity)) continue;
      const id = a.url?.split('/').pop() ?? a.title ?? 'unknown';
      found.set(id, { id, title: a.title ?? '', severity: a.severity, package: a.name ?? '' });
    }
  }
  const day = today.toISOString().slice(0, 10);
  const blocking: Finding[] = [];
  const waiting: (Finding & Allowed)[] = [];
  for (const finding of found.values()) {
    const entry = allowlist.find((e) => e.id === finding.id && e.until >= day);
    if (entry) waiting.push({ ...finding, ...entry }); else blocking.push(finding);
  }
  return { blocking, waiting };
}
