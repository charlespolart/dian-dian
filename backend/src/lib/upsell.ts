/**
 * The occasional Premium pop-up (chantier 6): its settings, the block the
 * profile carries, the triggers the server accepts.
 *
 * The phone decides which reason is due from its own copy; the server keeps
 * what was shown and refused on the account (every device of it), and
 * gives each pop-up through a claim, so that two phones never show the
 * same one. The settings are environment switches read at start: changing
 * one is a restart, never a new version of the app.
 */

/** The reasons a pop-up may have. `year_end` is claimed as `year_end_<year>`. */
export const UPSELL_REASONS = ['trackers', 'stats_ready', 'link_found', 'year_end'] as const;

/** The first year whose end may be offered (Charles, 2026-11-23: « à partir de fin 2027 »). */
const YEAR_END_FROM = 2027;

export type UpsellSettings = {
  on: boolean;
  triggers: string[];
  afterDays: number;
  everyDays: number;
  refusals: number;
  refusalsSince: Date | null;
  trackersDays: number;
  trackersWindow: number;
  yearEndDays: number;
  yearEndFrom: number;
};

/** What the account remembers of its pop-ups (users columns). */
export type UpsellUser = {
  createdAt: Date;
  upsellShown: string[];
  upsellLastAt: Date | null;
  upsellRefusals: number;
  upsellRefusedAt: Date | null;
  upsellOff: boolean;
};

type Env = Record<string, string | undefined>;

function whole(env: Env, key: string, fallback: number, min: number): number {
  const said = env[key]?.trim();
  if (said === undefined || said === '') return fallback;
  if (!/^\d+$/.test(said) || Number(said) < min) throw new Error(`${key}: a whole number of at least ${min} is expected, not « ${said} »`);
  return Number(said);
}

/**
 * The settings, from [env]. A value badly written stops the server here,
 * naming its setting: a typo never silently changes who sees a pop-up.
 */
export function upsellSettings(env: Env): UpsellSettings {
  const said = (env.UPSELL ?? '').trim().toLowerCase();
  let on = true;
  if (['off', 'false', '0', 'no'].includes(said)) on = false;
  else if (said !== '' && !['on', 'true', '1', 'yes'].includes(said)) throw new Error(`UPSELL: on or off is expected, not « ${env.UPSELL} »`);

  let triggers: string[] = [...UPSELL_REASONS];
  if (env.UPSELL_TRIGGERS !== undefined) {
    triggers = env.UPSELL_TRIGGERS.split(',').map((s) => s.trim()).filter(Boolean);
    const unknown = triggers.filter((t) => !(UPSELL_REASONS as readonly string[]).includes(t));
    if (unknown.length > 0) throw new Error(`UPSELL_TRIGGERS: unknown ${unknown.join(', ')} (known: ${UPSELL_REASONS.join(', ')})`);
  }

  let refusalsSince: Date | null = null;
  const since = env.UPSELL_REFUSALS_SINCE?.trim();
  if (since) {
    refusalsSince = new Date(since);
    if (!/^\d{4}-\d{2}-\d{2}(T[\d:.]+Z)?$/.test(since) || Number.isNaN(refusalsSince.getTime())) {
      throw new Error(`UPSELL_REFUSALS_SINCE: a date like 2027-02-01 is expected, not « ${since} »`);
    }
  }

  const trackersDays = whole(env, 'UPSELL_TRACKERS_DAYS', 5, 1);
  const trackersWindow = whole(env, 'UPSELL_TRACKERS_WINDOW', 14, 1);
  if (trackersDays > trackersWindow) throw new Error(`UPSELL_TRACKERS_DAYS: ${trackersDays} days cannot fit in UPSELL_TRACKERS_WINDOW (${trackersWindow})`);
  return {
    on,
    triggers,
    afterDays: whole(env, 'UPSELL_AFTER_DAYS', 3, 0),
    everyDays: whole(env, 'UPSELL_EVERY_DAYS', 14, 0),
    refusals: whole(env, 'UPSELL_REFUSALS', 2, 1),
    refusalsSince,
    trackersDays,
    trackersWindow,
    yearEndDays: whole(env, 'UPSELL_YEAR_END_DAYS', 30, 1),
    yearEndFrom: YEAR_END_FROM,
  };
}

/** The refusals in a row that still count: none from before UPSELL_REFUSALS_SINCE. */
export function refusalsCounted(user: UpsellUser, s: UpsellSettings): number {
  if (s.refusalsSince && (!user.upsellRefusedAt || user.upsellRefusedAt < s.refusalsSince)) return 0;
  return user.upsellRefusals;
}

const dayMs = 24 * 60 * 60 * 1000;

/**
 * The block the profile carries. `on`: a pop-up may still come (the switch
 * on, not Premium, not objected to, the refusals below the limit). `from`:
 * the instant none may come before (the account's delay, the interval
 * since the last one). The phone checks the rest from its copy; the claim
 * checks all of it again.
 */
export function upsellBlock(user: UpsellUser, s: UpsellSettings, premium: boolean) {
  const after = user.createdAt.getTime() + s.afterDays * dayMs;
  const every = user.upsellLastAt ? user.upsellLastAt.getTime() + s.everyDays * dayMs : 0;
  return {
    on: s.on && !premium && !user.upsellOff && refusalsCounted(user, s) < s.refusals,
    from: new Date(Math.max(after, every)).toISOString(),
    shown: user.upsellShown,
    triggers: s.triggers,
    trackers: { days: s.trackersDays, window: s.trackersWindow },
    yearEnd: { days: s.yearEndDays, from: s.yearEndFrom },
  };
}

/** The reason of a trigger's name: `year_end_2027` → `year_end`. */
function reasonOf(name: string): string | null {
  if ((UPSELL_REASONS as readonly string[]).includes(name) && name !== 'year_end') return name;
  return /^year_end_\d{4}$/.test(name) ? 'year_end' : null;
}

/** A name of the right shape (what an answer may name, whatever the date). */
export function isTriggerName(name: string): boolean {
  return reasonOf(name) !== null;
}

/**
 * A trigger the server accepts at [now]: one of the reasons; a year's end
 * from 25 December to 9 January, UTC — a day around the phone's 26
 * December to 7 January, whatever its time zone — from the first year
 * allowed.
 */
export function isTrigger(name: string, now: Date, s: UpsellSettings): boolean {
  const reason = reasonOf(name);
  if (reason !== 'year_end') return reason !== null;
  const year = Number(name.slice('year_end_'.length));
  if (year < s.yearEndFrom) return false;
  const t = now.getTime();
  return t >= Date.UTC(year, 11, 25) && t < Date.UTC(year + 1, 0, 10);
}

/** The trigger's reason is on (UPSELL_TRIGGERS). */
export function triggerOn(name: string, s: UpsellSettings): boolean {
  const reason = reasonOf(name);
  return reason !== null && s.triggers.includes(reason);
}

/**
 * The memory of two accounts joined or merged (lib/joinAccounts.ts): every
 * pop-up shown by either — the latest account's last, so that an answer to
 * it still counts — the latest pop-up, the longer run of refusals with its
 * date, and an objection of either.
 */
export function upsellJoined(a: UpsellUser, b: UpsellUser): Omit<UpsellUser, 'createdAt'> {
  const time = (d: Date | null) => d?.getTime() ?? -Infinity;
  const [earlier, latest] = time(a.upsellLastAt) <= time(b.upsellLastAt) ? [a, b] : [b, a];
  const refused = a.upsellRefusals > b.upsellRefusals
    || (a.upsellRefusals === b.upsellRefusals && time(a.upsellRefusedAt) >= time(b.upsellRefusedAt)) ? a : b;
  return {
    upsellShown: [...earlier.upsellShown.filter((t) => !latest.upsellShown.includes(t)), ...latest.upsellShown],
    upsellLastAt: latest.upsellLastAt,
    upsellRefusals: refused.upsellRefusals,
    upsellRefusedAt: refused.upsellRefusedAt,
    upsellOff: a.upsellOff || b.upsellOff,
  };
}
