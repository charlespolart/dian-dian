/**
 * Every template tracker and two of one's own, full of plausible days, on a
 * LOCAL account, to test the Stats pages on every kind of tracker (Charles,
 * 2026-12-11). Days from 1 January 2025 to yesterday; today stays empty.
 * The trackers are created as a phone creates them (applyMutation), their
 * days numbered like any write, so the account's phones receive them at
 * their next sync. The account's local test subscription is made active
 * (Premium stats). A Cycle tracker is created with its consent, as the app
 * creates it after the consent screen.
 *
 * Run: cd backend && npx tsx scripts/seed-stats-local.ts <email> [en|fr|zh-CN|zh-TW]
 * Refuses a non-local database, and an account that already has trackers.
 */
import 'dotenv/config';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { and, count, eq, sql } from 'drizzle-orm';
import { db } from '../src/db/index.js';
import { cells, pages, subscriptions, users } from '../src/db/schema.js';
import { applyMutation } from '../src/sync/apply.js';
import { nextRev, touchPageContent } from '../src/lib/revs.js';

const email = process.argv[2]?.toLowerCase();
const lang = (process.argv[3] ?? 'en') as 'en' | 'fr' | 'zh-CN' | 'zh-TW';
if (!email) throw new Error('usage: seed-stats-local.ts <email> [en|fr|zh-CN|zh-TW]');
const url = process.env.DATABASE_URL ?? '';
if (!/@(localhost|127\.0\.0\.1)[:/]/.test(url)) throw new Error('a local database only');

type Leg = { color: string; labels: Record<string, string>; inScale: boolean; nothing: boolean };
type Template = { id: string; cadence: string; scale: boolean; reminder: string; estimate: boolean; title: Record<string, string>; forms: { new: Leg[] } };
const catalogue = JSON.parse(readFileSync(new URL('../src/lib/trackerTemplates.json', import.meta.url), 'utf8')) as { templates: Template[] };

// A seeded random, the same days at every run.
let state = 20261211;
const rand = () => {
  state = (state + 0x6d2b79f5) | 0;
  let t = Math.imul(state ^ (state >>> 15), 1 | state);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const gauss = () => Math.sqrt(-2 * Math.log(rand() + 1e-9)) * Math.cos(2 * Math.PI * rand());
const chance = (p: number) => rand() < p;

const first = Date.UTC(2025, 0, 1);
const now = new Date();
const last = Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()) - 86_400_000; // yesterday
const days: Date[] = [];
for (let t = first; t <= last; t += 86_400_000) days.push(new Date(t));
const dow = (d: Date) => (d.getUTCDay() + 6) % 7; // Monday 0 … Sunday 6
const key = (d: Date) => d.toISOString().slice(0, 10);
const monthsSince = (d: Date) => (d.getUTCFullYear() - 2025) * 12 + d.getUTCMonth();

// The nights first: the mood follows them (a link the Stats page can find).
const sleepHours = new Map<string, number>();
for (const d of days) {
  // Better nights from September 2026 (a trend), longer at the weekend.
  const lift = monthsSince(d) >= 20 ? 0.8 : monthsSince(d) >= 18 ? 0.3 : 0;
  sleepHours.set(key(d), 6.9 + lift + (dow(d) >= 5 ? 0.7 : 0) + gauss() * 0.8);
}
// The workouts too: a better mood on those days.
const sick = (d: Date) => (d.getUTCMonth() === 1 && d.getUTCDate() >= 10 && d.getUTCDate() <= 13) || (d.getUTCMonth() === 10 && d.getUTCDate() >= 3 && d.getUTCDate() <= 5);
const workout = new Map<string, boolean>();
for (const d of days) workout.set(key(d), !sick(d) && ([0, 2, 4, 6].includes(dow(d)) ? chance(0.8) : chance(0.15)));

type Day = { color: string; comment?: string };
type Plan = { title: string; template?: Template; cadence: string; scale: boolean; reminder: string; estimate: boolean; legends: { color: string; label: string; inScale: boolean; nothing: boolean }[]; fill: (d: Date, c: string[]) => Day | null };

const fromTemplate = (id: string, fill: Plan['fill']): Plan => {
  const t = catalogue.templates.find((x) => x.id === id)!;
  return {
    title: t.title[lang], template: t, cadence: t.cadence, scale: t.scale, reminder: t.reminder, estimate: t.estimate,
    legends: t.forms.new.map((l) => ({ color: l.color, label: l.labels[lang], inScale: l.inScale, nothing: l.nothing })), fill,
  };
};

const notes: Record<string, string[]> = {
  en: ['Dinner with friends', 'Long walk in the snow', 'Finished the book!', 'First 10K!', 'Exam week', 'Rainy Sunday', 'Trip to the sea', 'Late meeting'],
  fr: ['Dîner entre amis', 'Longue balade dans la neige', 'Livre fini !', 'Premier 10 km !', 'Semaine d\'examens', 'Dimanche pluvieux', 'Week-end à la mer', 'Réunion tardive'],
  'zh-CN': ['和朋友吃饭', '雪中散步', '读完了！', '第一次跑 10 公里！', '考试周', '下雨的周日', '去海边', '开会到很晚'],
  'zh-TW': ['和朋友吃飯', '雪中散步', '讀完了！', '第一次跑 10 公里！', '考試週', '下雨的週日', '去海邊', '開會到很晚'],
};
const note = (p: number) => (chance(p) ? notes[lang][Math.floor(rand() * notes[lang].length)] : undefined);

// Cycle: a start every 27–30 days, five days each.
const periodDay = new Map<string, number>();
for (let t = Date.UTC(2025, 0, 6); t <= last; ) {
  for (let i = 0; i < 5; i++) periodDay.set(key(new Date(t + i * 86_400_000)), i);
  t += (27 + Math.floor(rand() * 4)) * 86_400_000;
}
// Migraine: some days, more often in the darker months, after short nights.
const plans: Plan[] = [
  fromTemplate('mood', (d, c) => {
    if (chance(0.04)) return null;
    const s = (sleepHours.get(key(d))! - 7.2) * 0.9 + (workout.get(key(d)) ? 0.6 : 0) + (dow(d) >= 5 ? 0.4 : 0) + gauss() * 0.7;
    return { color: c[s > 1.1 ? 0 : s > 0.3 ? 1 : s > -0.5 ? 2 : s > -1.2 ? 3 : 4], comment: note(0.03) };
  }),
  fromTemplate('sleep', (d, c) => {
    if (chance(0.03)) return null;
    const h = sleepHours.get(key(d))!;
    return { color: c[h >= 8.5 ? 0 : h >= 7.5 ? 1 : h >= 6.5 ? 2 : h >= 5.5 ? 3 : 4] };
  }),
  fromTemplate('exercise', (d, c) => {
    if (chance(0.03)) return null;
    if (sick(d)) return { color: c[3] };
    if (workout.get(key(d))) return { color: c[0], comment: note(0.02) };
    return { color: chance(0.35) ? c[1] : c[2] };
  }),
  fromTemplate('reading', (d, c) => {
    if (chance(0.04)) return null;
    const p = dow(d) >= 5 ? 0.75 : 0.55;
    if (!chance(p)) return { color: c[3] };
    const r = rand();
    return { color: c[r < 0.2 ? 0 : r < 0.55 ? 1 : 2], comment: note(0.015) };
  }),
  fromTemplate('habits', (d, c) => {
    if (chance(0.04)) return null;
    if (dow(d) === 6) return { color: c[2] };
    const r = rand();
    return { color: c[r < 0.62 ? 0 : r < 0.84 ? 1 : 3] };
  }),
  fromTemplate('cycle', (d, c) => {
    const i = periodDay.get(key(d));
    if (i === undefined) return null;
    return { color: c[i <= 1 ? 0 : i <= 2 ? 1 : 2] };
  }),
  fromTemplate('study', (d, c) => {
    if (chance(0.04)) return null;
    const m = d.getUTCMonth();
    if (m === 6 || m === 7) return { color: chance(0.85) ? c[4] : c[3] }; // summer
    const exams = m === 0 || m === 5;
    const base = dow(d) >= 5 ? 0.6 : 1.6;
    const h = base + (exams ? 1.2 : 0) + gauss() * 0.7;
    return { color: c[h >= 2.6 ? 0 : h >= 1.6 ? 1 : h >= 0.8 ? 2 : h >= 0.3 ? 3 : 4], comment: exams ? note(0.02) : undefined };
  }),
  fromTemplate('spending', (d, c) => {
    if (chance(0.05)) return null;
    const r = rand() - (dow(d) >= 5 ? 0.15 : 0);
    return { color: c[r < 0.03 ? 0 : r < 0.12 ? 1 : r < 0.38 ? 2 : r < 0.75 ? 3 : 4] };
  }),
  fromTemplate('emotions', (d, c) => {
    if (chance(0.05)) return null;
    const w = dow(d);
    const weights = [w >= 5 ? 4 : 1.5, 2, w === 3 ? 3 : 1.2, w === 0 ? 3.5 : 1.2, 0.5];
    let r = rand() * weights.reduce((a, b) => a + b, 0);
    for (let i = 0; i < weights.length; i++) if ((r -= weights[i]) <= 0) return { color: c[i] };
    return { color: c[4] };
  }),
];
const own: Record<string, { migraine: string; levels: string[]; outings: string; kinds: string[] }> = {
  en: { migraine: 'Migraine', levels: ['Strong', 'Medium', 'Light'], outings: 'Outings', kinds: ['Cinema', 'Restaurant', 'Friends', 'Concert'] },
  fr: { migraine: 'Migraine', levels: ['Forte', 'Moyenne', 'Légère'], outings: 'Sorties', kinds: ['Cinéma', 'Resto', 'Amis', 'Concert'] },
  'zh-CN': { migraine: '偏头痛', levels: ['严重', '中等', '轻微'], outings: '外出', kinds: ['电影', '餐厅', '朋友', '音乐会'] },
  'zh-TW': { migraine: '偏頭痛', levels: ['嚴重', '中等', '輕微'], outings: '外出', kinds: ['電影', '餐廳', '朋友', '音樂會'] },
};
const o = own[lang];
// Of one's own, « only when »: a scale (Migraine) and kinds (Outings).
plans.push({
  title: o.migraine, cadence: 'occasional', scale: true, reminder: 'none', estimate: true,
  legends: [['#C92A2A', o.levels[0]], ['#F76707', o.levels[1]], ['#FFC078', o.levels[2]]].map(([color, label]) => ({ color, label, inScale: true, nothing: false })),
  fill: (d, c) => {
    const dark = [0, 1, 10, 11].includes(d.getUTCMonth());
    const short = sleepHours.get(key(d))! < 6.2;
    if (!chance((dark ? 0.06 : 0.03) + (short ? 0.08 : 0))) return null;
    const r = rand();
    return { color: c[r < 0.25 ? 0 : r < 0.7 ? 1 : 2] };
  },
});
plans.push({
  title: o.outings, cadence: 'occasional', scale: false, reminder: 'none', estimate: false,
  legends: [['#7950F2', o.kinds[0]], ['#F59F00', o.kinds[1]], ['#12B886', o.kinds[2]], ['#E64980', o.kinds[3]]].map(([color, label]) => ({ color, label, inScale: true, nothing: false })),
  fill: (d, c) => {
    const p = dow(d) === 4 || dow(d) === 5 ? 0.35 : dow(d) === 6 ? 0.2 : 0.05;
    if (!chance(p)) return null;
    const r = rand();
    return { color: c[r < 0.3 ? 0 : r < 0.6 ? 1 : r < 0.93 ? 2 : 3], comment: note(0.05) };
  },
});

await db.transaction(async (tx) => {
  const [user] = await tx.select({ id: users.id }).from(users).where(sql`lower(${users.email}) = ${email}`).limit(1);
  if (!user) throw new Error('no such local account');
  const [{ n }] = await tx.select({ n: count() }).from(pages).where(eq(pages.userId, user.id));
  if (Number(n) > 0) throw new Error(`the account already has ${n} trackers: delete them in the app first`);

  // Premium stats: its local test subscription, active.
  const renewed = await tx.update(subscriptions).set({ active: true, expiresAt: new Date(Date.UTC(2027, 11, 31)), updatedAt: new Date() })
    .where(and(eq(subscriptions.userId, user.id), eq(subscriptions.productId, 'local_test'))).returning({ id: subscriptions.id });
  if (renewed.length === 0) {
    await tx.insert(subscriptions).values({ userId: user.id, store: 'apple', productId: 'local_test', originalTransactionId: `local_test_${randomUUID()}`, expiresAt: new Date(Date.UTC(2027, 11, 31)), active: true });
  }

  for (const plan of plans) {
    const pageId = randomUUID();
    const legendIds = plan.legends.map(() => randomUUID());
    const { result } = await applyMutation(tx, user.id, {
      id: randomUUID(), kind: 'page.create', waited: true, base: null,
      data: {
        id: pageId, title: plan.title, cadence: plan.cadence, scale: plan.scale, reminder: plan.reminder, estimate: plan.estimate,
        ...(plan.template ? { template: plan.template.id, templateForm: 'new' } : {}),
        ...(plan.template?.id === 'cycle' ? { healthConsent: true } : {}),
        legends: plan.legends.map((l, i) => ({ id: legendIds[i], color: l.color, label: l.label, inScale: l.inScale, nothing: l.nothing, ...(plan.template ? { templateSlot: i } : {}) })),
      },
    });
    if (result.status !== 'applied') throw new Error(`${plan.title}: ${JSON.stringify(result)}`);
    await tx.update(pages).set({ createdAt: new Date(first) }).where(eq(pages.id, pageId));

    const colors = plan.legends.map((l) => l.color);
    const rows = days.flatMap((d) => {
      const day = plan.fill(d, colors);
      return day ? [{ d, ...day }] : [];
    });
    const rev = await nextRev(tx, user.id);
    for (let i = 0; i < rows.length; i += 500) {
      await tx.insert(cells).values(rows.slice(i, i + 500).map(({ d, color, comment }) => ({
        pageId, year: d.getUTCFullYear(), month: d.getUTCMonth() + 1, day: d.getUTCDate(), color, comment: comment ?? null, updatedAt: new Date(), rev, editRev: rev,
      })));
    }
    await touchPageContent(tx, pageId, rev);
    console.log(`${plan.title}: ${rows.length} days`);
  }
});
process.exit(0);
