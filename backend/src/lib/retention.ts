/**
 * How long measurement and sync rows are kept (docs/REGISTRE.md): product
 * events 13 months at most, purchase events that name no account the same;
 * offline sync's answers to changes 90 days, its deletion traces 24 months.
 * Rows that belong to an account otherwise go with the account.
 */
import { and, asc, eq, gt, isNull, lt, max, sql } from 'drizzle-orm';
import { db as database } from '../db/index.js';
import { deletions, endedSessions, events, subscriptionEvents, syncMutations, users, deletedAccounts } from '../db/schema.js';
import { holdCodesOf } from './joinAccounts.js';
import { countAccount } from './accountCounts.js';
import { closeSessions } from './closeSessions.js';
import { dropOffersOf } from './offers.js';
import { forgetBuyer } from './purchases.js';
import { rc } from './revenuecat.js';
import type { Tx } from './revs.js';

type Db = typeof database;

/** Product events (`events`): the current month and the 12 before it. */
export const EVENTS_MONTHS = 13;
/**
 * Purchase events with no account (`subscription_events.user_id` null: the
 * account was deleted, the purchase came under an anonymous id, or it was a
 * test event): the same, counted from when they were received.
 */
export const UNLINKED_PURCHASE_EVENTS_MONTHS = 13;
/** Offline sync: the answers to changes a phone sent (a resend older than this is judged afresh). */
export const SYNC_ANSWERS_DAYS = 90;
/** Offline sync: deletion traces, as long as the memory of deleted accounts. */
export const DELETION_TRACES_MONTHS = 24;
/** Ended sessions are remembered as long as a session lasts (routes/auth.ts, SESSION_DAYS). */
export const ENDED_SESSIONS_DAYS = 548;
/**
 * How often the purge runs: hourly, so a row outlives its limit by an hour
 * at most, and a run that failed (the database down at boot) is tried again
 * within the hour.
 */
export const RETENTION_PURGE_EVERY_MS = 60 * 60 * 1000;

/**
 * The first instant kept: the start (UTC) of the month `months - 1` months
 * before the month of `now`. That month and the later ones stay, so at least
 * `months - 1` months are kept and nothing kept is older than `months`.
 */
export function keptSince(now: Date, months: number): Date {
  return new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() - (months - 1), 1));
}

/**
 * When an invisible account is erased (chantier 9, cases 61 and 62), and the
 * date an offer of its trackers says (case 39): the later of its last
 * contact and the end of the last purchase it carried, plus 12 months — 30
 * days when it has not a single point. Never while a purchase it carried
 * runs (null). A 12-month date that does not exist (a 29 February) rolls
 * over to the next day: never earlier.
 */
export function invisibleErasureAt(a: { lastSeenAt: Date; carriedEndedAt: Date | null; carriesRunning: boolean; hasPoint: boolean }): Date | null {
  if (a.carriesRunning) return null;
  const from = a.carriedEndedAt !== null && a.carriedEndedAt > a.lastSeenAt ? a.carriedEndedAt : a.lastSeenAt;
  if (!a.hasPoint) return new Date(from.getTime() + 30 * 24 * 60 * 60 * 1000);
  return new Date(Date.UTC(from.getUTCFullYear() + 1, from.getUTCMonth(), from.getUTCDate(),
    from.getUTCHours(), from.getUTCMinutes(), from.getUTCSeconds(), from.getUTCMilliseconds()));
}

/**
 * Deletes the product events created before their limit, and the purchase
 * events with no account received before theirs. A purchase event of an
 * account is never deleted here, whatever its age. Returns how many rows of
 * each went.
 */
export async function purgeOldRows(db: Db, now: Date): Promise<{ events: number; purchaseEvents: number; syncMutations: number; deletions: number; endedSessions: number; deletedAccounts: number }> {
  const oldEvents = await db.delete(events).where(lt(events.createdAt, keptSince(now, EVENTS_MONTHS)));
  const oldPurchaseEvents = await db.delete(subscriptionEvents).where(and(
    isNull(subscriptionEvents.userId),
    lt(subscriptionEvents.receivedAt, keptSince(now, UNLINKED_PURCHASE_EVENTS_MONTHS)),
  ));
  const oldAnswers = await db.delete(syncMutations)
    .where(lt(syncMutations.createdAt, new Date(now.getTime() - SYNC_ANSWERS_DAYS * 24 * 60 * 60 * 1000)));
  // Before forgetting traces, each account remembers the highest number it
  // forgets: a phone that last synced below it may have missed a deletion,
  // and gets the full copy (routes/sync.ts).
  const traceLimit = keptSince(now, DELETION_TRACES_MONTHS);
  const oldTraces = await db.transaction(async (tx) => {
    const floors = await tx.select({ userId: deletions.userId, rev: max(deletions.rev) }).from(deletions)
      .where(lt(deletions.deletedAt, traceLimit)).groupBy(deletions.userId);
    for (const floor of floors) {
      if (floor.rev !== null) await tx.update(users).set({ syncFloorRev: floor.rev }).where(eq(users.id, floor.userId));
    }
    return tx.delete(deletions).where(lt(deletions.deletedAt, traceLimit));
  });
  const oldEnded = await db.delete(endedSessions)
    .where(lt(endedSessions.endedAt, new Date(now.getTime() - ENDED_SESSIONS_DAYS * 24 * 60 * 60 * 1000)));
  // Deleted accounts are remembered as long as deletion traces (chantier 9).
  const oldDeleted = await db.delete(deletedAccounts).where(lt(deletedAccounts.at, traceLimit));
  return {
    events: oldEvents.count, purchaseEvents: oldPurchaseEvents.count, syncMutations: oldAnswers.count, deletions: oldTraces.count,
    endedSessions: oldEnded.count, deletedAccounts: oldDeleted.count,
  };
}

/**
 * `purgeOldRows`, for a timer: a failure is logged and never thrown (the
 * next run tries again), and a run that deleted rows says how many — two
 * numbers, nothing that names anyone.
 */
export async function runRetentionPurge(db: Db, now: Date, log: Pick<Console, 'log' | 'error'> = console): Promise<void> {
  try {
    const purged = await purgeOldRows(db, now);
    if (purged.events + purged.purchaseEvents + purged.syncMutations + purged.deletions + purged.endedSessions + purged.deletedAccounts > 0) {
      log.log(`Retention purge: ${purged.events} product events, ${purged.purchaseEvents} purchase events without account, ${purged.syncMutations} sync answers, ${purged.deletions} deletion traces, ${purged.endedSessions} ended sessions, ${purged.deletedAccounts} remembered deleted accounts deleted`);
    }
  } catch (err) {
    log.error('Retention purge failed:', err);
  }
}

// ---------------------------------------------------------------------------
// Automatic erasures of invisible accounts (chantier 9, lot 4, cases 61, 62).
// ---------------------------------------------------------------------------

/** What an invisible account's erasure date is made of. */
export interface ErasureFacts {
  invisible: boolean;
  lastSeenAt: Date;
  hasPoint: boolean;
  /** A purchase it carried or holds runs. */
  running: boolean;
  /** When the last purchase it carried or held ended. */
  ended: Date | null;
  /** Purchases it carried whose row went with the account that held them last: only RevenueCat knows. */
  gone: { original: string; rcId: string | null }[];
}

export async function erasureFacts(ex: Tx | Db, userId: string): Promise<ErasureFacts | null> {
  const [row] = await ex.execute<{
    invisible: boolean; last_seen_at: Date | string; has_point: boolean; running: boolean; ended: Date | string | null;
    gone: { original: string; rcId: string | null }[];
  }>(sql`
    select
      (u.email is null and u.password_hash is null and not exists (select 1 from oauth_accounts o where o.user_id = u.id)) as invisible,
      u.last_seen_at,
      exists (select 1 from cells c join pages p on p.id = c.page_id where p.user_id = u.id) as has_point,
      exists (select 1 from subscriptions s
              where (s.user_id = u.id or s.id in (select pc.subscription_id from purchase_carriers pc where pc.user_id = u.id))
                and s.active and (s.expires_at is null or s.expires_at > now())) as running,
      (select max(coalesce(s.ended_at, s.expires_at)) from subscriptions s
       where s.user_id = u.id or s.id in (select pc.subscription_id from purchase_carriers pc where pc.user_id = u.id)) as ended,
      coalesce((select json_agg(json_build_object('original', pc.original_transaction_id, 'rcId', pc.rc_id))
                from purchase_carriers pc where pc.user_id = u.id and pc.subscription_id is null), '[]'::json) as gone
    from users u where u.id = ${userId}`);
  if (!row) return null;
  return {
    invisible: row.invisible,
    lastSeenAt: new Date(row.last_seen_at),
    hasPoint: row.has_point,
    running: row.running,
    ended: row.ended === null ? null : new Date(row.ended),
    gone: row.gone,
  };
}

/** What RevenueCat says of purchases whose row is gone; null when it did not answer for one of them. */
export async function goneVerdict(gone: ErasureFacts['gone']): Promise<{ running: boolean; ended: Date | null } | null> {
  let ended: Date | null = null;
  for (const g of gone) {
    const answer = await rc().lookup([g.original], AbortSignal.timeout(10_000));
    if (!answer.ok) return null;
    if (answer.found === null) continue; // RevenueCat does not know it (any more): nothing runs
    if (answer.found.givesAccess) return { running: true, ended: null };
    const end = answer.found.endsAt;
    if (end !== null && (ended === null || end > ended)) ended = end;
  }
  return { running: false, ended };
}

/**
 * The erasure date from [f] — null while a purchase it carried runs, or
 * while one whose row is gone was not asked about ([gone] 'unknown': the
 * date an offer shows, case 39, never asks RevenueCat).
 */
export function erasureAt(f: ErasureFacts, gone: { running: boolean; ended: Date | null } | 'unknown'): Date | null {
  if (f.running) return null;
  if (f.gone.length > 0 && (gone === 'unknown' || gone.running)) return null;
  const goneEnded = gone === 'unknown' ? null : gone.ended;
  const ended = f.ended !== null && (goneEnded === null || f.ended > goneEnded) ? f.ended : goneEnded;
  return invisibleErasureAt({ lastSeenAt: f.lastSeenAt, carriedEndedAt: ended, carriesRunning: false, hasPoint: f.hasPoint });
}

/** Candidates are read by batches of this many. */
const ERASURE_BATCH = 50;
/** A run stops after this long; the next one goes on (the candidates come in the order of their id). */
const ERASURE_RUN_MS = 5 * 60 * 1000;

/**
 * Erases the invisible accounts whose date has come (cases 61, 62): the
 * later of their last contact and the end of the last purchase they
 * carried, plus 12 months (30 days without a point) — never while such a
 * purchase runs, on them or elsewhere, nor while RevenueCat cannot say
 * whether one whose row is gone does. Each account is checked again under
 * the lock of its row, then erased in its own transaction: its sessions end
 * saying `purged` (the phone keeps its copy), the offers of its trackers
 * go, it is remembered as `purged`, counted (`account.purged.12m` /
 * `.30d`), and RevenueCat forgets its customer. An account with an identity
 * is never chosen.
 *
 * Candidates: invisible accounts whose last contact is older than 12
 * months, or than 30 days without a point (the date can only be later),
 * read by their id so that each is looked at once a run, however many are
 * not due yet (review of lot 4, I1).
 */
export async function eraseInvisibleAccounts(now: Date, { batch = ERASURE_BATCH, budgetMs = ERASURE_RUN_MS } = {}): Promise<{ erased: number; looked: number }> {
  const db = database;
  const stopAt = Date.now() + budgetMs;
  let erased = 0;
  let looked = 0;
  let after: string | null = null;
  while (Date.now() < stopAt) {
    const rows: { id: string }[] = await db.select({ id: users.id }).from(users)
      .where(and(
        isNull(users.email),
        isNull(users.passwordHash),
        sql`not exists (select 1 from oauth_accounts o where o.user_id = ${users.id})`,
        sql`(${users.lastSeenAt} < ${now.toISOString()}::timestamptz - interval '12 months'
             or (${users.lastSeenAt} < ${now.toISOString()}::timestamptz - interval '30 days'
                 and not exists (select 1 from cells c join pages p on p.id = c.page_id where p.user_id = ${users.id})))`,
        after === null ? undefined : gt(users.id, after),
      ))
      .orderBy(asc(users.id))
      .limit(batch);
    if (rows.length === 0) break;
    after = rows[rows.length - 1].id;
    for (const { id } of rows) {
      looked++;
      const f = await erasureFacts(db, id);
      if (!f || !f.invisible || f.running) continue;
      const verdict = f.gone.length === 0 ? { running: false, ended: null } : await goneVerdict(f.gone);
      if (verdict === null) continue; // RevenueCat silent: kept for this pass
      const at = erasureAt(f, verdict);
      if (at === null || at > now) continue;
      if (await eraseOne(id, verdict, now)) erased++;
    }
  }
  return { erased, looked };
}

async function eraseOne(id: string, verdict: { running: boolean; ended: Date | null }, now: Date): Promise<boolean> {
  const done = await database.transaction(async (tx) => {
    await holdCodesOf(tx, [id]); // before the account (lock order: lib/joinAccounts.ts)
    const [locked] = await tx.select({ id: users.id }).from(users).where(eq(users.id, id)).for('update');
    if (!locked) return null;
    // Checked again under the lock: the app may have spoken since, a purchase come back, an identity been given.
    const f = await erasureFacts(tx, id);
    if (!f || !f.invisible) return null;
    const at = erasureAt(f, verdict);
    if (at === null || at > now) return null;
    const closing = await closeSessions(tx, id, { reason: 'purged' });
    await dropOffersOf(tx, id);
    await forgetBuyer(tx, id);
    await tx.delete(users).where(eq(users.id, id));
    await tx.insert(deletedAccounts).values({ userId: id, reason: 'purged' }).onConflictDoNothing();
    await countAccount(tx, f.hasPoint ? 'account.purged.12m' : 'account.purged.30d', now);
    return closing;
  });
  if (done === null) return false;
  done.afterCommit();
  const forgotten = await rc().deleteCustomer(id);
  if (!forgotten.ok && forgotten.reason !== 'off') console.warn(`RevenueCat customer of an erased account not deleted (${forgotten.reason})`);
  return true;
}

/** The erasures, for a timer: a failure is logged and never thrown; a run that erased says how many. */
export async function runInvisibleErasures(now: Date, log: Pick<Console, 'log' | 'error'> = console): Promise<void> {
  try {
    const { erased } = await eraseInvisibleAccounts(now);
    if (erased > 0) log.log(`Invisible accounts erased: ${erased}`);
  } catch (err) {
    log.error('Invisible account erasure failed:', err);
  }
}
