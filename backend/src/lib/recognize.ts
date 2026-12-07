/**
 * Recognising a tracker made from a template (chantier 5, spec « Les
 * trackers déjà créés »): the same number of colours and the same labels,
 * in order, as a legend app 1.4.0's first-tracker flow made, in one of the
 * four languages; the title is ignored (often renamed). « Autre… » of that
 * flow (Oui / Un peu / Non) becomes « every day, from more to less »,
 * without a template.
 *
 * Only those legends: a tracker without settings comes from app 1.4.0 (the
 * new app sends them with every tracker it makes), and 1.4.0 never made the
 * four new templates nor today's forms — such a match would be an accident,
 * a person's own Heavy / Medium / Light read as a Cycle (final review, I2).
 *
 * The catalogue is the app's (scripts/tracker_catalogue.py writes both;
 * flutter_app/test/tracker_catalogue_test.dart checks they agree).
 */
import { readFileSync } from 'node:fs';
import { and, asc, eq, isNull, lte } from 'drizzle-orm';
import { db } from '../db/index.js';
import { legends, pages, serverJobs, users } from '../db/schema.js';
import { nextRev, type Tx } from './revs.js';
import { notifySync } from './ws.js';

type Legend = { color: string; labels: Record<string, string>; inScale: boolean; nothing: boolean };
export type CatalogueTemplate = {
  id: string; cadence: 'daily' | 'occasional'; scale: boolean; reminder: 'none' | 'morning' | 'evening'; estimate: boolean;
  forms: Record<string, Legend[]>;
};
type Catalogue = { templates: CatalogueTemplate[]; other: { cadence: 'daily'; scale: true; reminder: 'evening'; labels: Record<string, string>[] } };

// Read at runtime next to this module: `npm run build` copies it into dist.
export const catalogue: Catalogue = JSON.parse(readFileSync(new URL('./trackerTemplates.json', import.meta.url), 'utf8'));
const LANGS = ['en', 'fr', 'zh-CN', 'zh-TW'] as const;

/** The form of each template app 1.4.0 made (Humeur did not change). */
const MADE_BY_1_4_0: Record<string, string> = { mood: 'new', sleep: 'old', exercise: 'old', reading: 'old', habits: 'old' };

/** A label as compared: spaces trimmed and collapsed, accents off, lower case. */
export function fold(s: string): string {
  return s.normalize('NFKD').replace(/[̀-ͯ]/g, '').trim().replace(/\s+/g, ' ').toLowerCase();
}

const same = (labels: string[], wanted: string[]) => labels.length === wanted.length && labels.every((l, i) => fold(l) === fold(wanted[i]));

/** What [labels] (the legend's, top to bottom) are: a form of a template, « Autre… », or nothing known. */
export function recognize(labels: string[]): { template: string; form: string } | { other: true } | null {
  if (labels.length === 0) return null;
  for (const t of catalogue.templates) {
    const form = MADE_BY_1_4_0[t.id];
    const legends = form === undefined ? undefined : t.forms[form];
    if (!legends) continue;
    for (const lang of LANGS) {
      if (same(labels, legends.map((l) => l.labels[lang]))) return { template: t.id, form };
    }
  }
  for (const lang of LANGS) {
    if (same(labels, catalogue.other.labels.map((l) => l[lang]))) return { other: true };
  }
  return null;
}

export function templateOf(id: string | null | undefined): CatalogueTemplate | undefined {
  return catalogue.templates.find((t) => t.id === id);
}

/**
 * [d] without its template when this server does not know it, or its form
 * (a later app's template, after a rollback), or when one comes without the
 * other: the tracker and its other settings are kept, never refused with its
 * days (final review, M6).
 */
export function onlyKnownTemplate<T extends { template?: string; templateForm?: string }>(d: T): T {
  if (d.template !== undefined && d.templateForm !== undefined && templateOf(d.template)?.forms[d.templateForm] !== undefined) return d;
  if (d.template === undefined && d.templateForm === undefined) return d;
  return { ...d, template: undefined, templateForm: undefined };
}

/**
 * A tracker none of whose settings was ever set: the only one recognition
 * may write (a person's answer, even partial, is never overwritten).
 */
const untouched = and(
  isNull(pages.cadence), isNull(pages.scale), isNull(pages.template), eq(pages.reminder, 'evening'),
  eq(pages.estimate, false), isNull(pages.fillConfirmedAt),
);

/**
 * Writes what [pageId]'s legend says it is: a template's settings (and each
 * colour's place, apart or not, « nothing » or not), or « Autre… »'s — only
 * on a tracker none of whose settings was set. The account is locked first,
 * as every change of the sync locks it: a change committed meanwhile is seen,
 * never overwritten (final review, M5). Its rev and its legends' move, so
 * that every phone reads it at its next sync; never its editRev or
 * contentRev: nobody edited it. True when it was recognised.
 */
export async function applyRecognition(tx: Tx, userId: string, pageId: string): Promise<boolean> {
  await tx.select({ id: users.id }).from(users).where(eq(users.id, userId)).for('no key update');
  const [page] = await tx.select({ id: pages.id }).from(pages).where(and(eq(pages.id, pageId), untouched));
  if (!page) return false;
  const rows = await tx.select({ id: legends.id, label: legends.label }).from(legends)
    .where(eq(legends.pageId, pageId)).orderBy(asc(legends.position), asc(legends.createdAt));
  const found = recognize(rows.map((r) => r.label));
  if (!found) return false;
  const rev = await nextRev(tx, userId);
  if ('other' in found) {
    await tx.update(pages).set({ cadence: 'daily', scale: true, reminder: 'evening', rev }).where(and(eq(pages.id, pageId), untouched));
    return true;
  }
  const t = templateOf(found.template)!;
  const form = t.forms[found.form];
  await tx.update(pages).set({
    cadence: t.cadence, scale: t.scale, reminder: t.reminder, template: t.id, templateForm: found.form, estimate: t.estimate, rev,
  }).where(and(eq(pages.id, pageId), untouched));
  for (const [slot, row] of rows.entries()) {
    await tx.update(legends).set({ inScale: form[slot].inScale, nothing: form[slot].nothing, templateSlot: slot, rev }).where(eq(legends.id, row.id));
  }
  return true;
}

/** The job that recognises the trackers made before their settings existed. */
export const RECOGNIZE_JOB = 'recognize_trackers_v1';

/**
 * Once (chantier 5; CONFIRMATION 18 — a migration cannot call this): every
 * tracker never asked, made before the job first started, is recognised if
 * its legend is a template's. Its row in `server_jobs` bounds it (started_at)
 * and closes it (done_at): a restart half-way goes on, a finished job does
 * nothing. One transaction per account; each account's phones are told.
 */
export async function recognizeExisting(name = RECOGNIZE_JOB): Promise<{ recognized: number } | null> {
  await db.insert(serverJobs).values({ name }).onConflictDoNothing();
  const [job] = await db.select().from(serverJobs).where(eq(serverJobs.name, name));
  if (!job || job.doneAt) return null;
  const candidates = await db.select({ id: pages.id, userId: pages.userId }).from(pages)
    .where(and(untouched, lte(pages.createdAt, job.startedAt)));
  const byAccount = new Map<string, string[]>();
  for (const c of candidates) byAccount.set(c.userId, [...(byAccount.get(c.userId) ?? []), c.id]);
  let recognized = 0;
  for (const [userId, ids] of byAccount) {
    let here = 0;
    await db.transaction(async (tx) => {
      for (const id of ids) if (await applyRecognition(tx, userId, id)) here++;
    });
    recognized += here;
    if (here > 0) notifySync(userId);
  }
  await db.update(serverJobs).set({ doneAt: new Date() }).where(eq(serverJobs.name, name));
  return { recognized };
}
