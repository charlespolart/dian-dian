/**
 * Joining two accounts (chantier 9, lot 3): the phone's account is absorbed
 * by the one it proved an identity of (cases 18 to 26), or, in case 77, an
 * account whose address another took over is absorbed by that one.
 *
 * One operation, all or nothing: the trackers of the absorbed account join
 * the other one after its own (an identical one is not added twice, and a
 * phone without a single point adds nothing), its purchases and their
 * events follow, its product events, deletion traces and sync answers
 * follow, its identities follow; the absorbed account is gone, remembered
 * as absorbed (`deleted_accounts.merged_into`), and its sessions end saying
 * why (`joined` or `merged`).
 *
 * The numbers: what moves keeps its edit numbers, so a change still queued
 * under the absorbed account is judged against the same numbers when it
 * arrives under the other one (H25). The account that stays takes a number
 * above both counters (R), stamped on every page, legend and day that
 * moved: its other phones read them at their next sync.
 */
import { legendAtSamePlace } from './rhythmLegend.js';
import { and, asc, eq, inArray, sql } from 'drizzle-orm';
import type { db as database } from '../db/index.js';
import {
  accountNotices, cells, deletedAccounts, deletions, emailCodes, events, legends, oauthAccounts, pages,
  subscriptionEvents, subscriptions, syncMutations, users,
} from '../db/schema.js';
import { closeSessions } from './closeSessions.js';
import { hasActiveSubscription, isUnlimited, maxFreeTrackers } from './premium.js';
import type { Tx } from './revs.js';
import { holdPurchase } from './purchases.js';
import { offersFollow } from './offers.js';
import { purchaseCarriers } from '../db/schema.js';
import { copyOriginOf } from './copies.js';
import { countAccount } from './accountCounts.js';
import { upsellJoined } from './upsell.js';

type Executor = Tx | typeof database;

/** What makes a tracker the same as another: its name, palette, legends in order, and days. */
export type TrackerContent = {
  title: string;
  palette: string | null;
  /** A legend's settings (chantier 5) are there when read from the base. */
  legends: { id?: string; color: string; label: string; position: number; inScale?: boolean; nothing?: boolean; templateSlot?: number | null }[];
  cells: { year: number; month: number; day: number; color: string; comment: string | null }[];
};

/** A tracker's settings (chantier 5), as stored. */
export type TrackerSettings = {
  cadence: string | null;
  scale: boolean | null;
  reminder: string;
  template: string | null;
  templateForm: string | null;
  estimate: boolean;
  fillConfirmedAt: Date | null;
  rhythmLegendId?: string | null;
  /** A Cycle tracker's consent (open points, 2026-12-08): it goes wherever the tracker goes. */
  healthConsentAt?: Date | null;
};

/** `originId`: in an account made from a copy, the tracker of the original this one copies (lot 5). */
export type Tracker = TrackerContent & TrackerSettings & { id: string; position: number; originId: string | null };

const legendsKey = (t: TrackerContent) =>
  JSON.stringify([...t.legends].sort((a, b) => a.position - b.position).map((l) => [l.color.toUpperCase(), l.label]));

const cellsKey = (t: TrackerContent) =>
  JSON.stringify(t.cells
    .map((c) => `${c.year}-${c.month}-${c.day}|${c.color.toUpperCase()}|${c.comment || ''}`)
    .sort());

/**
 * Identical (case 18): the same name, the same palette, the same legends in
 * the same order (colour, label), and the same days with the same colours
 * and comments — an empty comment is no comment. Anything else is two
 * trackers, both kept.
 */
export function sameTracker(a: TrackerContent, b: TrackerContent): boolean {
  return a.title === b.title
    && (a.palette ?? null) === (b.palette ?? null)
    && legendsKey(a) === legendsKey(b)
    && cellsKey(a) === cellsKey(b);
}

/**
 * Case 77: an account at the new address is replaced only when it has
 * nothing to lose — not a single point, not a single purchase. (VIP is a
 * debug/test bypass set by hand: product rules ignore it — Charles.)
 */
export function replaceable(account: { hasPoint: boolean; hasPurchase: boolean }): boolean {
  return !account.hasPoint && !account.hasPurchase;
}

/** A phone without a single point: no coloured day in any of its trackers. */
export function hasNoPoint(trackers: TrackerContent[]): boolean {
  return trackers.every((t) => t.cells.length === 0);
}

/**
 * Taking back by the purchase (cases 37, 38): the trackers of the origins to
 * copy into an account that has [account], by the rule of doubles of a join
 * — none identical to one of the account, two identical among them counted
 * once, and an origin without a single point brings nothing. `sameName`:
 * how many bear the name of one of the account (both are kept, and said).
 */
export function toTakeBack<T extends TrackerContent>(origins: T[][], account: TrackerContent[]): { trackers: T[]; sameName: number } {
  const trackers: T[] = [];
  for (const origin of origins) {
    if (hasNoPoint(origin)) continue;
    for (const t of origin) {
      if (account.some((a) => sameTracker(a, t)) || trackers.some((k) => sameTracker(k, t))) continue;
      trackers.push(t);
    }
  }
  return { trackers, sameName: trackers.filter((t) => account.some((a) => a.title === t.title)).length };
}

/** Every tracker of [userId], in its order, with its legends and days. */
export async function trackersOf(ex: Executor, userId: string): Promise<Tracker[]> {
  const rows = await ex.select({
    id: pages.id, title: pages.title, palette: pages.palette, position: pages.position, originId: pages.originId,
    // Its settings (chantier 5): a take-back copies them with it.
    cadence: pages.cadence, scale: pages.scale, reminder: pages.reminder, template: pages.template, templateForm: pages.templateForm,
    estimate: pages.estimate, fillConfirmedAt: pages.fillConfirmedAt, rhythmLegendId: pages.rhythmLegendId,
    healthConsentAt: pages.healthConsentAt,
  }).from(pages).where(eq(pages.userId, userId)).orderBy(asc(pages.position), asc(pages.createdAt));
  if (rows.length === 0) return [];
  const ids = rows.map((r) => r.id);
  const [legendRows, cellRows] = await Promise.all([
    ex.select({
      id: legends.id, pageId: legends.pageId, color: legends.color, label: legends.label, position: legends.position,
      inScale: legends.inScale, nothing: legends.nothing, templateSlot: legends.templateSlot,
    }).from(legends).where(inArray(legends.pageId, ids)),
    ex.select({ pageId: cells.pageId, year: cells.year, month: cells.month, day: cells.day, color: cells.color, comment: cells.comment })
      .from(cells).where(inArray(cells.pageId, ids)),
  ]);
  return rows.map((r) => ({
    ...r,
    legends: legendRows.filter((l) => l.pageId === r.id),
    cells: cellRows.filter((c) => c.pageId === r.id),
  }));
}

/**
 * What the join does with the phone's trackers: those added (in their
 * order), and for each one left out as identical, its twin in the account.
 * Each is compared with the account's trackers only, as they are now.
 * [copy]: the phone's account is a copy returning to its original (lot 5) —
 * every tracker that has an origin is `replayed`: left out, changed or not,
 * its original still there or not; the phone replays on the original what
 * was done to it since the copy, as changes that waited.
 */
export function decide<T extends Tracker>(phone: T[], account: Tracker[], { copy = false } = {}) {
  const replayed = copy ? phone.filter((t) => t.originId !== null) : [];
  if (hasNoPoint(phone)) return { added: [] as T[], twins: [] as string[], replayed, settle: [] as { twin: Tracker; from: T }[] };
  const added: T[] = [];
  const twins: string[] = [];
  // A twin never asked (chantier 5) takes the settings of the phone's tracker that has some.
  const settle: { twin: Tracker; from: T }[] = [];
  for (const t of copy ? phone.filter((p) => p.originId === null) : phone) {
    const twin = account.find((a) => sameTracker(a, t));
    if (twin) {
      twins.push(twin.id);
      if (!asked(twin) && asked(t) && !settle.some((s) => s.twin.id === twin.id)) settle.push({ twin, from: t });
    } else added.push(t);
  }
  return { added, twins, replayed, settle };
}

/** A tracker whose settings were set: answered, or made from a template. */
const asked = (t: TrackerSettings) => t.cadence !== null || t.template !== null;

export type JoinSummary = {
  phone: { trackers: number; points: number; premium: boolean };
  account: { trackers: number; points: number };
  /** Trackers of the phone that will be added. */
  added: number;
  /** Trackers of the phone left out, identical to one of the account. */
  identical: number;
  /** Trackers of a copy returning to its original, left to the phone's replay (lot 5). */
  replayed: number;
  /** Trackers added that bear the name of one of the account. */
  sameName: number;
  /** The phone has trackers but no point: none is kept. */
  emptyNotKept: boolean;
  /** Once joined, the account is free and has more than 3 trackers. */
  overFree: boolean;
  /** The account's theme or language differs from the phone's. */
  settingsDiffer: boolean;
};

/** « Ce compte existe déjà »: what is on each side, and what the join will do. Changes nothing. */
export async function summarize(ex: Executor, phoneUserId: string, accountUserId: string, { copy = false } = {}): Promise<JoinSummary> {
  const [phone, account, [phoneUser], [accountUser]] = await Promise.all([
    trackersOf(ex, phoneUserId),
    trackersOf(ex, accountUserId),
    ex.select({ theme: users.theme, language: users.language, copyOf: users.copyOf }).from(users).where(eq(users.id, phoneUserId)).limit(1),
    ex.select({ theme: users.theme, language: users.language }).from(users).where(eq(users.id, accountUserId)).limit(1),
  ]);
  const { added, twins, replayed } = decide(phone, account, { copy: copy && await copyReturns(ex, phoneUser?.copyOf ?? null, accountUserId) });
  const phonePremium = await hasActiveSubscription(phoneUserId);
  const unlimited = phonePremium || await isUnlimited(accountUserId);
  const points = (ts: Tracker[]) => ts.reduce((n, t) => n + t.cells.length, 0);
  return {
    phone: { trackers: phone.length, points: points(phone), premium: phonePremium },
    account: { trackers: account.length, points: points(account) },
    added: added.length,
    identical: twins.length,
    replayed: replayed.length,
    sameName: added.filter((t) => account.some((a) => a.title === t.title)).length,
    emptyNotKept: phone.length > 0 && hasNoPoint(phone),
    overFree: !unlimited && account.length + added.length > maxFreeTrackers,
    settingsDiffer: !!phoneUser && !!accountUser && (phoneUser.theme !== accountUser.theme || (phoneUser.language ?? null) !== (accountUser.language ?? null)),
  };
}

/** Whether an account made from a copy of [copyOf] is returning to its original, [into] — as it is today. */
async function copyReturns(ex: Executor, copyOf: string | null, into: string): Promise<boolean> {
  return copyOf !== null && (await copyOriginOf(ex, copyOf)) === into;
}

/**
 * Locks the rows of both accounts, in the order of their ids, so that two
 * joins never wait on each other in a circle, and a write to either
 * account either comes before the join (and moves with it) or after (and
 * finds the absorbed account gone). Returns the rows found.
 */
export async function lockAccounts(tx: Tx, ids: string[]) {
  await holdCodesOf(tx, ids);
  return tx.select().from(users).where(inArray(users.id, ids)).orderBy(asc(users.id)).for('update');
}

/**
 * The e-mail codes that name [ids] (the account a code opened, kept for its
 * replay), held before the accounts: a code's check holds its row, then the
 * account; a deletion — or a join, which deletes the account that goes —
 * would otherwise hold the account, then wait for that row in the cascade
 * (review of the out-of-lot batch: an older lock cycle).
 */
export async function holdCodesOf(tx: Tx, ids: string[]): Promise<void> {
  if (ids.length === 0) return;
  await tx.select({ address: emailCodes.address }).from(emailCodes).where(inArray(emailCodes.userId, ids)).orderBy(asc(emailCodes.address)).for('update');
}

export type JoinResult = {
  /** Trackers added to the account that stays. */
  added: number;
  /** Trackers of a copy left to the phone's replay (lot 5). */
  replayed: number;
  /** Its number after the join (R). */
  rev: number;
  /** The notice its other phones read (`trackers_added`), when trackers were added. */
  noticeId: string | null;
  /** Closes the absorbed account's live channels: call once committed. */
  afterCommit: () => void;
};

/**
 * Joins [from] into [into], inside [tx] (see the top of this file).
 * [reason] is how the absorbed account's sessions end, and why it is
 * remembered; [originSessionId] is the session that caused it, which
 * says the result itself and skips the notice.
 */
export async function joinAccounts(
  tx: Tx,
  { from, into, reason, originSessionId = null, provingSessionId = null, copy = false }: {
    /** `keys_merged`: two invisible accounts joined by the key (lot 5). */
    from: string; into: string; reason: 'joined' | 'merged' | 'keys_merged'; originSessionId?: string | null;
    /** The session that proved the identity (a join): the buyer of a purchase stays known only from it (case 44). */
    provingSessionId?: string | null;
    /** The phone replays its copies of the original's trackers itself (lot 5): honoured only for a copy of [into]. */
    copy?: boolean;
  },
): Promise<JoinResult> {
  const locked = await lockAccounts(tx, [from, into]);
  const absorbed = locked.find((u) => u.id === from);
  const staying = locked.find((u) => u.id === into);
  if (!absorbed || !staying) throw new Error('joinAccounts: an account is missing');

  const [phone, account] = await Promise.all([trackersOf(tx, from), trackersOf(tx, into)]);
  const { added, twins, replayed, settle } = decide(phone, account, { copy: copy && await copyReturns(tx, absorbed.copyOf, into) });
  if (replayed.length > 0) await countAccount(tx, 'account.copy.replayed');

  // A number above both counters: everything that moved is new to the
  // other phones, and every later number is above everything that moved.
  const rev = Math.max(absorbed.rev, staying.rev) + 1;
  // The Premium pop-up's memory follows too (chantier 6): neither account's
  // pop-ups come again, nor do its refusals or its objection go.
  await tx.update(users).set({ rev, ...upsellJoined(staying, absorbed) }).where(eq(users.id, into));

  // The account's twin of a tracker left out as identical carries the
  // join's number: a deletion of it queued elsewhere is set aside (H21)
  // rather than deleting what the phone brought.
  if (twins.length > 0) await tx.update(pages).set({ contentRev: rev, rev }).where(inArray(pages.id, twins));
  for (const { twin, from: t } of settle) {
    await tx.update(pages).set({
      cadence: t.cadence, scale: t.scale, reminder: t.reminder, template: t.template, templateForm: t.templateForm,
      estimate: t.estimate, fillConfirmedAt: t.fillConfirmedAt,
      // The consent comes with the template it was given for.
      healthConsentAt: t.healthConsentAt ?? null,
    }).where(eq(pages.id, twin.id));
    // Identical legends, in the same order: each colour takes its own.
    const theirs = [...t.legends].sort((a, b) => a.position - b.position);
    const mine = await tx.select({ id: legends.id }).from(legends).where(eq(legends.pageId, twin.id)).orderBy(asc(legends.position), asc(legends.createdAt));
    for (const [i, row] of mine.entries()) {
      const l = theirs[i];
      if (!l) break;
      await tx.update(legends).set({ inScale: l.inScale ?? true, nothing: l.nothing ?? false, templateSlot: l.templateSlot ?? null, rev }).where(eq(legends.id, row.id));
    }
    // The rhythm's subject: the twin's legend at the same place (chantier 5, lot 2).
    const subject = legendAtSamePlace(t.rhythmLegendId ?? null,
      theirs.map((l, i) => ({ id: l.id ?? '', position: i })), mine.map((l, i) => ({ id: l.id, position: i })));
    await tx.update(pages).set({ rhythmLegendId: subject }).where(eq(pages.id, twin.id));
  }

  if (added.length > 0) {
    const last = account.reduce((max, t) => Math.max(max, t.position), -1);
    for (const [i, t] of added.entries()) {
      // After the account's own; no free-tier choice carried over, no
      // client id that could collide with one of the account's.
      // …and no original: a tracker in another account is no copy any more (lot 5).
      await tx.update(pages).set({ userId: into, position: last + 1 + i, rev, keepFree: false, clientId: null, originId: null }).where(eq(pages.id, t.id));
    }
    const ids = added.map((t) => t.id);
    await tx.update(legends).set({ rev }).where(inArray(legends.pageId, ids));
    await tx.update(cells).set({ rev }).where(inArray(cells.pageId, ids));
  }

  // What follows the account that stays (rule « Rejoindre »): deletion
  // traces with their numbers (a tracker deleted there stays refused),
  // stored sync answers (a change whose answer was lost gets it again),
  // purchases and their events, product events unless the account that
  // stays objected to them, and identities (case 77).
  await tx.update(deletions).set({ userId: into }).where(eq(deletions.userId, from));
  await tx.execute(sql`
    insert into ${syncMutations} (id, user_id, result, created_at)
    select id, ${into}, result, created_at from ${syncMutations} where user_id = ${from}
    on conflict do nothing`);
  // Purchases follow through the one helper that sets a holder (lib/purchases.ts).
  // Who bought one: the account that stays, for a join only when the
  // identity was proved from the session that reported the purchase (case
  // 44); for a merge (case 77) the absorbed account was attached already.
  const bought = await tx.select({ id: subscriptions.id, originalTransactionId: subscriptions.originalTransactionId, rcId: subscriptions.rcId })
    .from(subscriptions).where(eq(subscriptions.userId, from));
  for (const row of bought) await holdPurchase(tx, row, into, 'join');
  await tx.update(subscriptions)
    .set({ boughtBy: reason === 'joined' ? sql`case when ${subscriptions.boughtSessionId} = ${provingSessionId}::uuid then ${into}::uuid else null end` : into })
    .where(eq(subscriptions.boughtBy, from));
  await tx.update(subscriptionEvents).set({ userId: into }).where(eq(subscriptionEvents.userId, from));
  // Offers to take trackers back follow too (chantier 9, lot 4). Joined by
  // the key, the account that stays is invisible too: it inherits what the
  // other carried (never erased while such a purchase runs, case 61) and
  // the offers of the trackers it now holds.
  if (reason === 'keys_merged') {
    await tx.execute(sql`
      insert into ${purchaseCarriers} (user_id, original_transaction_id, subscription_id, rc_id, since)
      select ${into}, original_transaction_id, subscription_id, rc_id, since from ${purchaseCarriers} where user_id = ${from}
      on conflict do nothing`);
  }
  await offersFollow(tx, from, into, { originStays: reason === 'keys_merged' });
  if (!staying.eventsOptOut) await tx.update(events).set({ userId: into }).where(eq(events.userId, from));
  // Linked here now: an address change undone takes back what came with it (case 77).
  await tx.update(oauthAccounts).set({ userId: into, createdAt: sql`now()` }).where(eq(oauthAccounts.userId, from));

  // The absorbed account: its sessions told why, then gone, remembered as
  // absorbed by [into] — and so is any account it had absorbed itself.
  const closing = await closeSessions(tx, from, { reason });
  await tx.update(deletedAccounts).set({ mergedInto: into }).where(eq(deletedAccounts.mergedInto, from));
  await tx.delete(users).where(eq(users.id, from));
  await tx.insert(deletedAccounts).values({ userId: from, reason, mergedInto: into }).onConflictDoNothing();

  let noticeId: string | null = null;
  if (added.length > 0) {
    const [notice] = await tx.insert(accountNotices)
      .values({ userId: into, rev, kind: 'trackers_added', count: added.length, originSessionId })
      .returning({ id: accountNotices.id });
    noticeId = notice.id;
  }
  return { added: added.length, replayed: replayed.length, rev, noticeId, afterCommit: closing.afterCommit };
}

/**
 * The accounts among [ids] absorbed, directly or not, into [into]: a phone
 * still holding their copy sends its queue under [into] (H25).
 */
export async function absorbedInto(ex: Executor, ids: string[], into: string): Promise<string[]> {
  if (ids.length === 0) return [];
  const rows = await ex.select({ userId: deletedAccounts.userId }).from(deletedAccounts)
    .where(and(inArray(deletedAccounts.userId, ids), eq(deletedAccounts.mergedInto, into)));
  return rows.map((r) => r.userId);
}
