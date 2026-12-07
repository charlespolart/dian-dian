/**
 * Recognising a tracker made from a template (chantier 5, spec « Les
 * trackers déjà créés »): the same number of colours and the same labels,
 * in order, as a form of a template — today's or app 1.4.0's — in one of
 * the four languages; the title is ignored (often renamed). « Autre… » of
 * 1.4.0's first-tracker flow (Oui / Un peu / Non) becomes « every day, from
 * more to less », without a template.
 *
 * The catalogue is the app's (scripts/tracker_catalogue.py writes both;
 * flutter_app/test/tracker_catalogue_test.dart checks they agree).
 */
import { readFileSync } from 'node:fs';
import { and, asc, eq, isNull, lte } from 'drizzle-orm';
import { db } from '../db/index.js';
import { legends, pages, serverJobs } from '../db/schema.js';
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

/** A label as compared: spaces trimmed and collapsed, accents off, lower case. */
export function fold(s: string): string {
  return s.normalize('NFKD').replace(/[̀-ͯ]/g, '').trim().replace(/\s+/g, ' ').toLowerCase();
}

const same = (labels: string[], wanted: string[]) => labels.length === wanted.length && labels.every((l, i) => fold(l) === fold(wanted[i]));

/** What [labels] (the legend's, top to bottom) are: a form of a template, « Autre… », or nothing known. */
export function recognize(labels: string[]): { template: string; form: string } | { other: true } | null {
  if (labels.length === 0) return null;
  for (const t of catalogue.templates) {
    for (const [form, legends] of Object.entries(t.forms)) {
      for (const lang of LANGS) {
        if (same(labels, legends.map((l) => l.labels[lang]))) return { template: t.id, form };
      }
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
 * Writes what [pageId]'s legend says it is: a template's settings (and each
 * colour's place, apart or not, « nothing » or not), or « Autre… »'s — only
 * on a tracker never asked (no cadence, no template). Its rev and its
 * legends' move, so that every phone reads it at its next sync; never its
 * editRev or contentRev: nobody edited it. True when it was recognised.
 */
export async function applyRecognition(tx: Tx, userId: string, pageId: string): Promise<boolean> {
  const [page] = await tx.select({ cadence: pages.cadence, template: pages.template }).from(pages).where(eq(pages.id, pageId));
  if (!page || page.cadence !== null || page.template !== null) return false;
  const rows = await tx.select({ id: legends.id, label: legends.label }).from(legends)
    .where(eq(legends.pageId, pageId)).orderBy(asc(legends.position), asc(legends.createdAt));
  const found = recognize(rows.map((r) => r.label));
  if (!found) return false;
  const rev = await nextRev(tx, userId);
  if ('other' in found) {
    await tx.update(pages).set({ cadence: 'daily', scale: true, reminder: 'evening', rev }).where(eq(pages.id, pageId));
    return true;
  }
  const t = templateOf(found.template)!;
  const form = t.forms[found.form];
  await tx.update(pages).set({
    cadence: t.cadence, scale: t.scale, reminder: t.reminder, template: t.id, templateForm: found.form, estimate: t.estimate, rev,
  }).where(eq(pages.id, pageId));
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
    .where(and(isNull(pages.cadence), isNull(pages.template), lte(pages.createdAt, job.startedAt)));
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
