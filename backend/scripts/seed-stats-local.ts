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
 * Run: cd backend && npx tsx scripts/seed-stats-local.ts <email> [en|fr|zh-CN|zh-TW] [--replace] [--store]
 * --store adds four trackers of one's own (water, steps, gratitude, screen
 * time): fifteen in all, a full grid on the iPad of the store screenshots.
 * They come last, so the eleven others keep the same days.
 * For the promo videos (a free account, as someone who installs the app
 * sees it): --only=mood,sleep,reading keeps those templates alone, none of
 * one's own; --free leaves the account without Premium (a local test
 * subscription it had is made inactive); --empty-from=YYYY-MM-DD fills no
 * day from that date on (the week a video fills on screen).
 * Refuses a non-local database, and an account that already has trackers —
 * unless --replace: they are deleted first, as a phone deletes them
 * (page.delete), so the account's phones drop them at their next sync.
 */
import 'dotenv/config';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { and, count, eq, sql } from 'drizzle-orm';
import { db } from '../src/db/index.js';
import { cells, pages, subscriptions, users } from '../src/db/schema.js';
import { applyMutation } from '../src/sync/apply.js';
import { nextRev, touchPageContent } from '../src/lib/revs.js';

const USAGE = 'seed-stats-local.ts <email> [en|fr|zh-CN|zh-TW] [--replace] [--store] [--free] [--only=<template>,…] [--empty-from=YYYY-MM-DD]';
const args = process.argv.slice(2).filter((a) => !a.startsWith('--'));
// An option the script does not know would be dropped, and another seed
// made without a word (« --fre », or « --empty-from 2026-12-07 » with a space).
const strange = process.argv.slice(2).filter((a) => a.startsWith('--') && !['--replace', '--store', '--free'].includes(a) && !/^--(only|empty-from)=./.test(a));
if (strange.length) throw new Error(`unknown option ${strange.join(', ')} — ${USAGE}`);
if (args.length > 2) throw new Error(`too many arguments (${args.slice(2).join(' ')}): an option takes its value after « = » — ${USAGE}`);
const replace = process.argv.includes('--replace');
const store = process.argv.includes('--store');
const free = process.argv.includes('--free');
const option = (name: string) => process.argv.find((a) => a.startsWith(`--${name}=`))?.slice(name.length + 3);
const only = option('only')?.split(',');
const emptyFrom = option('empty-from');
if (emptyFrom && !/^\d{4}-\d{2}-\d{2}$/.test(emptyFrom)) throw new Error('--empty-from=YYYY-MM-DD');
if (only && store) throw new Error('--only and --store do not go together');
const email = args[0]?.toLowerCase();
const lang = (args[1] ?? 'en') as 'en' | 'fr' | 'zh-CN' | 'zh-TW';
if (!email) throw new Error(`usage: ${USAGE}`);
if (!['en', 'fr', 'zh-CN', 'zh-TW'].includes(lang)) throw new Error(`no such language: ${lang} — ${USAGE}`);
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
const yesterday = Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()) - 86_400_000;
const last = emptyFrom ? Math.min(yesterday, Date.parse(`${emptyFrom}T00:00:00Z`) - 86_400_000) : yesterday;
const days: Date[] = [];
for (let t = first; t <= last; t += 86_400_000) days.push(new Date(t));
const dow = (d: Date) => (d.getUTCDay() + 6) % 7; // Monday 0 … Sunday 6
const key = (d: Date) => d.toISOString().slice(0, 10);
const monthsSince = (d: Date) => (d.getUTCFullYear() - 2025) * 12 + d.getUTCMonth();

// One life behind every tracker, so the Stats pages find links between them
// (Charles, 2026-12-11: « des données plus cohérentes pour qu'il y ait des
// liens entre les trackers »). The causes first, then what they shape:
// a period (its first days) shortens the nights and lowers the mood; a
// workout, a meditation and an outing lift the mood; reading at night and a
// workout lengthen the night, an outing shortens it; exam weeks shorten the
// nights; short nights and a period bring migraines, which sink the mood; the
// emotion of the day follows all of it.
const sick = (d: Date) => (d.getUTCMonth() === 1 && d.getUTCDate() >= 10 && d.getUTCDate() <= 13) || (d.getUTCMonth() === 10 && d.getUTCDate() >= 3 && d.getUTCDate() <= 5);
const exams = (d: Date) => [0, 5].includes(d.getUTCMonth()) && d.getUTCDate() >= 8 && d.getUTCDate() <= 24;
const summer = (d: Date) => [6, 7].includes(d.getUTCMonth());

// Cycle: a start every 26–31 days, four to six days each, its flow heavy
// for one or two days, then medium, then light (as a real one varies).
const periodDay = new Map<string, number>();
const flowOf = new Map<string, number>(); // 0 heavy, 1 medium, 2 light
for (let t = Date.UTC(2025, 0, 6); t <= last; ) {
  const length = 4 + Math.floor(rand() * 3), heavyDays = 1 + Math.floor(rand() * 2), mediumDays = 1 + Math.floor(rand() * 2);
  for (let i = 0; i < length; i++) {
    const k = key(new Date(t + i * 86_400_000));
    periodDay.set(k, i);
    flowOf.set(k, i < heavyDays ? 0 : i < heavyDays + mediumDays ? 1 : 2);
  }
  t += (26 + Math.floor(rand() * 6)) * 86_400_000;
}
const period = (d: Date) => periodDay.get(key(d));
const heavy = (d: Date) => (period(d) ?? 9) <= 1; // its first two days

type Life = { workout: boolean; light: boolean; read: number; study: number; meditation: 'done' | 'half' | 'missed' | 'rest'; outing: boolean; sleep: number; migraine: number; mood: number };
const life = new Map<string, Life>();
for (const d of days) {
  const k = key(d), w = dow(d);
  const workout = !sick(d) && !heavy(d) && ([0, 2, 4, 6].includes(w) ? chance(0.8) : chance(0.12));
  const light = !workout && !sick(d) && chance(0.3);
  // Minutes read: most evenings, more at the weekend and in summer.
  const read = !chance(w >= 5 || summer(d) ? 0.8 : 0.55) ? 0 : [60, 30, 15][Math.floor(rand() * 3)];
  const outing = w === 4 || w === 5 ? chance(0.35) : w === 6 ? chance(0.2) : chance(0.04);
  // Hours of study: weekdays, far more in exam weeks, none in summer; a long
  // evening of it ends late.
  const study = summer(d) ? (chance(0.15) ? 0.5 : 0) : Math.max(0, (w >= 5 ? 0.6 : 1.6) + (exams(d) ? 1.4 : 0) + gauss() * 0.6);
  // A longer night at the weekend; better from September 2026 (a trend).
  const lift = monthsSince(d) >= 20 ? 0.6 : monthsSince(d) >= 18 ? 0.25 : 0;
  const sleep = 6.9 + lift + (w >= 5 ? 0.6 : 0) + (workout ? 0.7 : light ? 0.4 : 0) + (read ? 0.7 : 0)
    - (outing ? 0.6 : 0) - (heavy(d) ? 1.5 : period(d) === 2 ? 1.0 : period(d) === 3 ? 0.5 : 0) - Math.max(0, study - 1.5) * 0.9 + gauss() * 0.6;
  // The habit (Méditer): rarely on a short night, rest on Sundays.
  const meditation = w === 6 ? 'rest' : sleep < 6.2 ? (chance(0.6) ? 'missed' : 'half') : chance(0.7) ? 'done' : chance(0.5) ? 'half' : 'missed';
  const migraine = chance(0.04 + (sleep < 6.2 ? 0.15 : 0) + (heavy(d) ? 0.2 : 0) + ([0, 1, 10, 11].includes(d.getUTCMonth()) ? 0.03 : 0)) ? 1 + Math.floor(rand() * 3) : 0;
  const mood = (sleep - 7.8) * 0.7 - 0.4 + (workout ? 0.9 : light ? 0.5 : 0) + (meditation === 'done' ? 1.3 : meditation === 'half' ? 0.4 : 0) + (outing ? 1.6 : 0) + (w >= 5 ? 0.3 : 0)
    - (heavy(d) ? 0.9 : period(d) === 2 ? 0.4 : 0) - (migraine ? 2.2 : 0) - (exams(d) ? 0.4 : 0) - (sick(d) ? 1.2 : 0) + gauss() * 0.55;
  life.set(k, { workout, light, read, study, meditation, outing, sleep, migraine, mood });
}
const of = (d: Date) => life.get(key(d))!;

type Day = { color: string; comment?: string };
type Plan = { title: string; template?: Template; cadence: string; scale: boolean; reminder: string; estimate: boolean; legends: { color: string; label: string; inScale: boolean; nothing: boolean }[]; fill: (d: Date, c: string[]) => Day | null };

const fromTemplate = (id: string, fill: Plan['fill'], title?: Record<string, string>): Plan => {
  const t = catalogue.templates.find((x) => x.id === id)!;
  return {
    title: (title ?? t.title)[lang], template: t, cadence: t.cadence, scale: t.scale, reminder: t.reminder, estimate: t.estimate,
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
// A day not noted now and then, as anyone forgets — never in the last three
// weeks, so the streaks of the tiles run up to yesterday.
const forgot = (d: Date, p: number) => last - d.getTime() > 21 * 86_400_000 && chance(p);

const plans: Plan[] = [
  fromTemplate('mood', (d, c) => {
    if (forgot(d, 0.04)) return null;
    const s = of(d).mood;
    return { color: c[s > 1.0 ? 0 : s > 0.2 ? 1 : s > -0.6 ? 2 : s > -1.4 ? 3 : 4], comment: note(0.03) };
  }),
  fromTemplate('sleep', (d, c) => {
    if (forgot(d, 0.03)) return null;
    const h = of(d).sleep;
    return { color: c[h >= 8.5 ? 0 : h >= 7.5 ? 1 : h >= 6.5 ? 2 : h >= 5.5 ? 3 : 4] };
  }),
  fromTemplate('exercise', (d, c) => {
    if (forgot(d, 0.03)) return null;
    if (sick(d)) return { color: c[3] };
    const l = of(d);
    return { color: l.workout ? c[0] : l.light ? c[1] : c[2], comment: l.workout ? note(0.02) : undefined };
  }),
  fromTemplate('reading', (d, c) => {
    if (forgot(d, 0.04)) return null;
    const m = of(d).read;
    return { color: c[m >= 60 ? 0 : m >= 30 ? 1 : m >= 15 ? 2 : 3], comment: m >= 60 ? note(0.02) : undefined };
  }),
  // The Habits template names one habit (a tracker per habit).
  fromTemplate('habits', (d, c) => {
    if (forgot(d, 0.04)) return null;
    return { color: c[{ done: 0, half: 1, rest: 2, missed: 3 }[of(d).meditation]] };
  }, { en: 'Meditate', fr: 'Méditer', 'zh-CN': '冥想', 'zh-TW': '冥想' }),
  fromTemplate('cycle', (d, c) => {
    const flow = flowOf.get(key(d));
    return flow === undefined ? null : { color: c[flow] };
  }),
  fromTemplate('study', (d, c) => {
    if (forgot(d, 0.04)) return null;
    const h = of(d).study;
    return { color: c[h >= 2.6 ? 0 : h >= 1.6 ? 1 : h >= 0.8 ? 2 : h >= 0.3 ? 3 : 4], comment: exams(d) ? note(0.02) : undefined };
  }),
  // An outing is the money of the day; the rest, groceries now and then.
  fromTemplate('spending', (d, c) => {
    if (forgot(d, 0.05)) return null;
    const l = of(d);
    if (l.outing) return { color: c[chance(0.3) ? 0 : 1] };
    const r = rand() - (dow(d) === 5 ? 0.25 : 0);
    return { color: c[r < 0.03 ? 0 : r < 0.12 ? 1 : r < 0.35 ? 2 : r < 0.6 ? 3 : 4] };
  }),
  // The emotion of the day: what the day was made of.
  fromTemplate('emotions', (d, c) => {
    if (forgot(d, 0.05)) return null;
    const l = of(d);
    if (l.migraine || l.mood < -1.4) return { color: c[l.sleep < 6.3 || heavy(d) ? 2 : 4] }; // Tired or Sadness
    if (l.sleep < 6.3 || heavy(d)) return { color: c[2] }; // Tired
    if (exams(d) && chance(0.6)) return { color: c[3] }; // Stress
    if (l.mood > 0.9 || l.outing) return { color: c[0] }; // Joy
    if (l.meditation === 'done' && chance(0.6)) return { color: c[1] }; // Calm
    return { color: c[chance(0.5) ? 1 : chance(0.5) ? 3 : 0] };
  }),
];
const own: Record<string, { migraine: string; levels: string[]; outings: string; kinds: string[] }> = {
  en: { migraine: 'Migraine', levels: ['Strong', 'Medium', 'Light'], outings: 'Outings', kinds: ['Cinema', 'Restaurant', 'Friends', 'Concert'] },
  fr: { migraine: 'Migraine', levels: ['Forte', 'Moyenne', 'Légère'], outings: 'Sorties', kinds: ['Cinéma', 'Resto', 'Amis', 'Concert'] },
  'zh-CN': { migraine: '偏头痛', levels: ['严重', '中等', '轻微'], outings: '外出', kinds: ['电影', '餐厅', '朋友', '音乐会'] },
  'zh-TW': { migraine: '偏頭痛', levels: ['嚴重', '中等', '輕微'], outings: '外出', kinds: ['電影', '餐廳', '朋友', '音樂會'] },
};
const o = own[lang];
if (only) {
  const unknown = only.filter((id) => !plans.some((p) => p.template?.id === id));
  if (unknown.length) throw new Error(`--only: no such template: ${unknown.join(', ')}`);
  plans.splice(0, plans.length, ...plans.filter((p) => only.includes(p.template!.id)));
}
// Of one's own, « only when »: a scale (Migraine) and kinds (Outings).
if (!only) plans.push({
  title: o.migraine, cadence: 'occasional', scale: true, reminder: 'none', estimate: true,
  legends: [['#C92A2A', o.levels[0]], ['#F76707', o.levels[1]], ['#FFC078', o.levels[2]]].map(([color, label]) => ({ color, label, inScale: true, nothing: false })),
  fill: (d, c) => (of(d).migraine ? { color: c[of(d).migraine - 1] } : null),
});
if (!only) plans.push({
  title: o.outings, cadence: 'occasional', scale: false, reminder: 'none', estimate: false,
  legends: [['#7950F2', o.kinds[0]], ['#F59F00', o.kinds[1]], ['#12B886', o.kinds[2]], ['#E64980', o.kinds[3]]].map(([color, label]) => ({ color, label, inScale: true, nothing: false })),
  fill: (d, c) => {
    if (!of(d).outing) return null;
    const r = rand();
    return { color: c[r < 0.3 ? 0 : r < 0.6 ? 1 : r < 0.93 ? 2 : 3], comment: note(0.05) };
  },
});

// For the store screenshots: four daily trackers of one's own, following the
// same life (a workout walks more, a short night drinks less, an outing
// keeps off the screen).
const extra: Record<string, { title: string; labels: string[] }[]> = {
  en: [
    { title: 'Water', labels: ['8 glasses', '5 to 7', 'Under 5'] },
    { title: 'Steps', labels: ['10k or more', '5k to 10k', 'Under 5k'] },
    { title: 'Gratitude', labels: ['Written', 'Skipped'] },
    { title: 'Screen time', labels: ['Under 2 h', '2 to 4 h', '4 h or more'] },
  ],
  fr: [
    { title: 'Eau', labels: ['8 verres', '5 à 7', 'Moins de 5'] },
    { title: 'Pas', labels: ['10 000 et plus', '5 000 à 10 000', 'Moins de 5 000'] },
    { title: 'Gratitude', labels: ['Écrite', 'Passée'] },
    { title: 'Écrans', labels: ['Moins de 2 h', '2 à 4 h', '4 h et plus'] },
  ],
  'zh-CN': [
    { title: '喝水', labels: ['8杯', '5到7杯', '少于5杯'] },
    { title: '步数', labels: ['一万以上', '五千到一万', '五千以下'] },
    { title: '感恩日记', labels: ['写了', '没写'] },
    { title: '屏幕时间', labels: ['2小时内', '2到4小时', '4小时以上'] },
  ],
  'zh-TW': [
    { title: '喝水', labels: ['8杯', '5到7杯', '少於5杯'] },
    { title: '步數', labels: ['一萬以上', '五千到一萬', '五千以下'] },
    { title: '感恩日記', labels: ['寫了', '沒寫'] },
    { title: '螢幕時間', labels: ['2小時內', '2到4小時', '4小時以上'] },
  ],
};
if (store) {
  const [water, steps, gratitude, screen] = extra[lang];
  const scale = (title: string, labels: string[], colors: string[]) => ({
    title, cadence: 'daily', scale: true, reminder: 'none', estimate: false,
    legends: colors.map((color, i) => ({ color, label: labels[i], inScale: true, nothing: false })),
  });
  plans.push({
    ...scale(water.title, water.labels, ['#1971C2', '#4DABF7', '#D0EBFF']),
    fill: (d, c) => {
      if (!chance(0.9)) return null;
      const v = gauss() + (summer(d) ? 0.7 : 0) + (of(d).workout ? 0.6 : 0) - (of(d).sleep < 6.3 ? 0.6 : 0);
      return { color: c[v > 0.2 ? 0 : v > -0.9 ? 1 : 2] };
    },
  });
  plans.push({
    ...scale(steps.title, steps.labels, ['#2B8A3E', '#69DB7C', '#D3F9D8']),
    fill: (d, c) => {
      if (!chance(0.93)) return null;
      const v = gauss() + (of(d).workout ? 1.2 : 0) + (of(d).outing ? 0.6 : 0) + (dow(d) >= 5 ? 0.3 : 0) - (sick(d) ? 2 : 0);
      return { color: c[v > 0.6 ? 0 : v > -0.6 ? 1 : 2] };
    },
  });
  plans.push({
    ...scale(gratitude.title, gratitude.labels, ['#E64980', '#FFDEEB']),
    fill: (d, c) => {
      if (!chance(0.88)) return null;
      return { color: c[chance(of(d).meditation === 'done' ? 0.85 : 0.55) ? 0 : 1] };
    },
  });
  plans.push({
    ...scale(screen.title, screen.labels, ['#FFD43B', '#FF922B', '#E8590C']),
    fill: (d, c) => {
      if (!chance(0.9)) return null;
      const v = gauss() - (of(d).outing ? 0.9 : 0) - (of(d).workout ? 0.4 : 0) + (exams(d) ? 0.7 : 0) + (sick(d) ? 1.5 : 0);
      return { color: c[v < -0.4 ? 0 : v < 0.8 ? 1 : 2] };
    },
  });
}

await db.transaction(async (tx) => {
  const [user] = await tx.select({ id: users.id }).from(users).where(sql`lower(${users.email}) = ${email}`).limit(1);
  if (!user) throw new Error('no such local account');
  const [{ n }] = await tx.select({ n: count() }).from(pages).where(eq(pages.userId, user.id));
  if (Number(n) > 0 && !replace) throw new Error(`the account already has ${n} trackers: delete them in the app first, or --replace`);
  for (const { id } of await tx.select({ id: pages.id }).from(pages).where(eq(pages.userId, user.id))) {
    const { result } = await applyMutation(tx, user.id, { id: randomUUID(), kind: 'page.delete', waited: false, base: null, data: { id } });
    if (result.status !== 'applied') throw new Error(`delete ${id}: ${JSON.stringify(result)}`);
  }

  // Premium stats: its local test subscription, active — or, --free, none.
  if (free) {
    await tx.update(subscriptions).set({ active: false, updatedAt: new Date() })
      .where(and(eq(subscriptions.userId, user.id), eq(subscriptions.productId, 'local_test')));
  } else {
    const renewed = await tx.update(subscriptions).set({ active: true, expiresAt: new Date(Date.UTC(2027, 11, 31)), updatedAt: new Date() })
      .where(and(eq(subscriptions.userId, user.id), eq(subscriptions.productId, 'local_test'))).returning({ id: subscriptions.id });
    if (renewed.length === 0) {
      await tx.insert(subscriptions).values({ userId: user.id, store: 'apple', productId: 'local_test', originalTransactionId: `local_test_${randomUUID()}`, expiresAt: new Date(Date.UTC(2027, 11, 31)), active: true });
    }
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
