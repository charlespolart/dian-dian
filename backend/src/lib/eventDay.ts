/**
 * The day an event is about, when it is not the day it arrives (chantier 12,
 * lot 2): `widget.colored` is sent when the app opens, for each day coloured
 * from a widget meanwhile — a return on that day, not on the day of the
 * opening. The phone's own calendar day, `YYYY-MM-DD`: kept when it is a real
 * date of the last 31 days, up to tomorrow in UTC (a phone ahead of UTC is
 * already there); anything else is dropped, never refused — the event still
 * counts, dated by its arrival.
 */
const maxAgeDays = 31;

export function eventDay(day: string | undefined, now: Date): string | null {
  if (day === undefined || !/^\d{4}-\d{2}-\d{2}$/.test(day)) return null;
  const at = new Date(`${day}T00:00:00Z`);
  if (Number.isNaN(at.getTime()) || at.toISOString().slice(0, 10) !== day) return null;
  const today = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate());
  const days = Math.round((at.getTime() - today) / 86_400_000);
  return days >= -maxAgeDays && days <= 1 ? day : null;
}
