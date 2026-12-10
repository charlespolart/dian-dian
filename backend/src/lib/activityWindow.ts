/**
 * A tracker's activity counts its days filled among the last 90: today and
 * the 89 before, as numbers `yyyymmdd`. « Today » is the UTC date, never the
 * database's time zone: the phone counts on the same date
 * (`LocalStore.load`), so the server and the app lock the same trackers
 * (`trackerLock.ts`) whatever the phone's time zone.
 */
export const activityDays = 90;

export function activityWindow(now: Date): { from: number; to: number } {
  const key = (d: Date) => d.getUTCFullYear() * 10000 + (d.getUTCMonth() + 1) * 100 + d.getUTCDate();
  const first = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() - (activityDays - 1)));
  return { from: key(first), to: key(now) };
}
