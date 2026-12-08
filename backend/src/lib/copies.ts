/**
 * The copy of an account a phone holds, sent to the server to become an
 * account (chantier 9, lot 5; spec cases 85, 86, 61 and « Règles, Session »).
 *
 * A copy knows the account it comes from. The server never makes an account
 * of one without saying first what became of that account ([copyFate]):
 * still an invisible account → a provisional account, whose trackers
 * remember the tracker each comes from (`pages.origin_id`) so that a return
 * to the original replays what was done since instead of doubling it
 * (lib/joinAccounts.ts, `copy`); attached → the person signs in (unless they
 * asked to go on apart, case 55); deleted on request → refused, never
 * revived; erased by the server, or never known → the account comes back,
 * under its id and key when the phone still has them.
 */
import { ownSubject } from './rhythmLegend.js';
import { eq } from 'drizzle-orm';
import { z } from 'zod';
import { text } from './textLength.js';
import type { db as database } from '../db/index.js';
import { accountKeys, cells, deletedAccounts, legends, oauthAccounts, pages, users } from '../db/schema.js';
import { date, hex, id, palette } from '../sync/mutations.js';
import { accountKind } from './accountKind.js';
import { consentDate } from './consent.js';
import { daysInMonth } from './dates.js';
import { hashToken } from './jwt.js';
import { maxFreeTrackers } from './premium.js';
import type { Tx } from './revs.js';
import { onlyKnownTemplate } from './recognize.js';

type Executor = Tx | typeof database;

/** An original not opened for this long no longer holds its copy provisional. */
export const COPY_IDLE_DAYS = 30;

export type CopyFate =
  | { state: 'invisible'; id: string; idle: boolean }
  | { state: 'attached' }
  | { state: 'deleted'; at: Date }
  | { state: 'purged' }
  | { state: 'unknown' };

/**
 * What became of the account [accountId] a copy comes from. Followed
 * through the accounts that absorbed it: joined by the key, the invisible
 * account that stays (`id`); joined to an account with an identity,
 * `attached`. `unknown`: never known here, or its 24-month trace has gone —
 * treated as erased by the server (spec). Asking is not a contact.
 */
export async function copyFate(ex: Executor, accountId: string): Promise<CopyFate> {
  let current = accountId;
  for (let hop = 0; hop < 8; hop++) {
    const [user] = await ex.select().from(users).where(eq(users.id, current)).limit(1);
    if (user) {
      const providers = (await ex.select({ provider: oauthAccounts.provider }).from(oauthAccounts).where(eq(oauthAccounts.userId, current))).map((r) => r.provider);
      if (accountKind(user, providers).kind === 'attached') return { state: 'attached' };
      return { state: 'invisible', id: current, idle: user.lastSeenAt.getTime() < Date.now() - COPY_IDLE_DAYS * 24 * 60 * 60 * 1000 };
    }
    const [gone] = await ex.select().from(deletedAccounts).where(eq(deletedAccounts.userId, current)).limit(1);
    if (!gone) return { state: 'unknown' }; // its trace has gone too (24 months): as erased by the server
    if (gone.reason === 'purged') return { state: 'purged' };
    if (gone.mergedInto) {
      current = gone.mergedInto;
      continue;
    }
    return { state: 'deleted', at: gone.at };
  }
  return { state: 'unknown' };
}

/** The account [copyOf] is today — itself, or the one that absorbed it — or null when it is gone. */
export async function copyOriginOf(ex: Executor, copyOf: string | null): Promise<string | null> {
  let current = copyOf;
  for (let hop = 0; current !== null && hop < 8; hop++) {
    const [user] = await ex.select({ id: users.id }).from(users).where(eq(users.id, current)).limit(1);
    if (user) return current;
    const [gone] = await ex.select({ mergedInto: deletedAccounts.mergedInto }).from(deletedAccounts).where(eq(deletedAccounts.userId, current)).limit(1);
    current = gone?.mergedInto ?? null;
  }
  return null;
}

// A day as the phone sends it: [year, month, day, colour, comment], and when
// it was last changed (ms) — the free tier keeps the most active trackers
// open, by these dates.
const day = [date.year, date.month, date.day, hex, text({ max: 200 }).nullable()] as const;
const copyCell = z.union([z.tuple([...day]), z.tuple([...day, z.number().int().min(0)])]);

const copyPage = z.object({
  id,
  /** The tracker of the original it is a copy of. */
  origin: id.optional(),
  title: text({ min: 1, max: 35 }),
  palette: palette.nullable().optional(),
  keepFree: z.boolean().optional(),
  // Its settings (chantier 5), as the phone has them: they go with it.
  cadence: z.enum(['daily', 'occasional']).optional(),
  scale: z.boolean().optional(),
  reminder: z.enum(['none', 'morning', 'evening']).optional(),
  template: z.string().max(30).optional(),
  templateForm: z.enum(['new', 'old']).optional(),
  estimate: z.boolean().optional(),
  fillConfirmed: z.boolean().optional(),
  rhythmLegendId: id.nullable().optional(),
  // A Cycle tracker's consent and its date (open points, 2026-12-08).
  healthConsent: z.literal(true).optional(),
  healthConsentAt: z.iso.datetime({ offset: true }).optional(),
  legends: z.array(z.object({
    id, color: hex, label: text({ min: 1, max: 30 }),
    inScale: z.boolean().optional(), nothing: z.boolean().optional(), templateSlot: z.number().int().min(0).max(11).optional(),
  }).strict()).max(12),
  cells: z.array(copyCell).max(37_000),
}).strict().transform(onlyKnownTemplate);

const copySchema = z.object({
  /** The account to make: its id and key, chosen by the phone. */
  id,
  key: z.string().regex(/^[A-Za-z0-9_-]{43}$/),
  /** The account the copy comes from. */
  origin: id,
  /** « Continuer sans compte avec les trackers de cet appareil » (case 55). */
  asked: z.boolean().optional(),
  pages: z.array(copyPage).max(500),
  settings: z.object({
    theme: text({ min: 1, max: 50 }).optional(),
    language: text({ max: 10 }).nullable().optional(),
    cursor: z.object({ id: text({ min: 1, max: 50 }), enabled: z.boolean() }).strict().optional(),
  }).strict().optional(),
}).strict();

export type Copy = z.infer<typeof copySchema>;

/** A copy as a phone sent it, without the days that do not exist — or why not: a day or an id twice, a field unknown. */
export function parseCopy(raw: unknown): { ok: true; copy: Copy } | { ok: false } {
  const read = copySchema.safeParse(raw);
  if (!read.success) return { ok: false };
  const copy = read.data;
  const ids = new Set<string>();
  let kept = 0;
  for (const page of copy.pages) {
    for (const one of [page.id, ...page.legends.map((l) => l.id)]) {
      if (ids.has(one)) return { ok: false };
      ids.add(one);
    }
    // A day that does not exist (« 30 février »: the sync takes any day up
    // to 31, so an account may hold one, unseen on the grid) is left out —
    // never a reason to refuse the whole copy, which would leave that phone
    // without an account for ever (review of lot 5, I7).
    page.cells = page.cells.filter(([year, month, dayOfMonth]) => dayOfMonth <= daysInMonth(month, year));
    const days = new Set<string>();
    for (const [year, month, dayOfMonth] of page.cells) {
      const key = `${year}-${month}-${dayOfMonth}`;
      if (days.has(key)) return { ok: false };
      days.add(key);
    }
    // The free choice names three trackers at most (pages.keep): the first that asked.
    page.keepFree = page.keepFree === true && kept++ < maxFreeTrackers;
  }
  return { ok: true, copy };
}

/**
 * Makes the account of [copy], inside [tx]: its key, its trackers in the
 * order sent, their legends and days — every element born at number 1.
 * [copyOf]: the original a provisional account remembers, with each
 * tracker's own; null for an account that comes back or has no original.
 * Throws PostgreSQL's 23505 when an id is taken.
 */
export async function receiveCopy(tx: Tx, copy: Copy, { copyOf }: { copyOf: string | null }): Promise<typeof users.$inferSelect> {
  const settings = copy.settings ?? {};
  const [user] = await tx.insert(users).values({
    id: copy.id, email: null, rev: 1, copyOf,
    ...(settings.theme !== undefined ? { theme: settings.theme } : {}),
    ...(settings.language !== undefined ? { language: settings.language } : {}),
    ...(settings.cursor !== undefined ? { cursorId: settings.cursor.id, cursorEnabled: settings.cursor.enabled } : {}),
  }).returning();
  await tx.insert(accountKeys).values({ userId: copy.id, keyHash: hashToken(copy.key) });
  if (copy.pages.length === 0) return user;
  const now = new Date();
  await tx.insert(pages).values(copy.pages.map((p, position) => ({
    id: p.id, userId: copy.id, title: p.title, position, palette: p.palette ? JSON.stringify(p.palette) : null,
    keepFree: p.keepFree === true, originId: copyOf === null ? null : p.origin ?? null, rev: 1, editRev: 1, contentRev: 1,
    cadence: p.cadence ?? null, scale: p.scale ?? null, reminder: p.reminder ?? 'evening', template: p.template ?? null,
    templateForm: p.templateForm ?? null, estimate: p.estimate ?? false, fillConfirmedAt: p.fillConfirmed ? now : null,
    healthConsentAt: consentDate(p.healthConsent, p.healthConsentAt, now),
    rhythmLegendId: ownSubject(p.rhythmLegendId, p.legends.map((l) => l.id)),
  })));
  const legendRows = copy.pages.flatMap((p) => p.legends.map((l, position) => ({
    id: l.id, pageId: p.id, color: l.color, label: l.label, position, rev: 1, editRev: 1,
    inScale: l.inScale ?? true, nothing: l.nothing ?? false, templateSlot: l.templateSlot ?? null,
  })));
  if (legendRows.length > 0) await tx.insert(legends).values(legendRows);
  const cellRows = copy.pages.flatMap((p) => p.cells.map(([year, month, dayOfMonth, color, comment, updatedAt]) => ({
    pageId: p.id, year, month, day: dayOfMonth, color, comment: comment || null,
    updatedAt: updatedAt === undefined ? now : new Date(Math.min(updatedAt, now.getTime())), rev: 1, editRev: 1,
  })));
  for (let i = 0; i < cellRows.length; i += 2000) await tx.insert(cells).values(cellRows.slice(i, i + 2000));
  return user;
}
