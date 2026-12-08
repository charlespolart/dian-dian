/**
 * The date of a Cycle tracker's consent the server keeps (open points,
 * 2026-12-08; register, fiche 3): none without the flag; for a fresh
 * consent its own clock; for one a phone already holds (a copy, a tracker
 * sent again) that date — never ahead of the server, never before 2020.
 */
export function consentDate(given: true | undefined, at: string | null | undefined, now: Date): Date | null {
  if (given !== true) return null;
  if (typeof at !== 'string') return now;
  const t = Date.parse(at);
  if (!Number.isFinite(t) || t > now.getTime() || t < Date.UTC(2020, 0, 1)) return now;
  return new Date(t);
}
