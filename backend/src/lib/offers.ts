/**
 * Taking trackers back by the purchase (chantier 9, lot 4, cases 37 to 41).
 *
 * The server remembers which invisible accounts carried each purchase
 * (`purchase_carriers`). When a purchase arrives on another account and its
 * phone has just proved, through the store, that it holds the same store
 * account (a verify after a purchase, a restore or an arrival — never by
 * the webhook nor by « Reprendre mon Premium »), each such invisible account
 * becomes the origin of an offer (`purchase_offers`): a copy of its
 * trackers. Never for a purchase shared by Family Sharing.
 *
 * What is proposed follows the rule of doubles of a join
 * (lib/joinAccounts.ts `toTakeBack`), against the account as it is at that
 * moment: an offer comes back when the origin phone went on after a first
 * copy. An origin that got an identity opens only through its account now
 * (principle 7): its offer says so once and proposes nothing.
 */
import { legendAtSamePlace } from './rhythmLegend.js';
import { and, eq, isNotNull, isNull, sql } from 'drizzle-orm';
import { db } from '../db/index.js';
import { accountNotices, cells, legends, pages, purchaseOffers, syncMutations } from '../db/schema.js';
import { lockAccounts, toTakeBack, trackersOf } from './joinAccounts.js';
import { invisibleAmong } from './purchases.js';
import { erasureAt, erasureFacts } from './retention.js';
import { nextRev, type Tx } from './revs.js';

type Executor = Tx | typeof db;

export interface OfferSummary {
  trackers: number;
  points: number;
  /** Of those, how many bear the name of a tracker the account has (both are kept). */
  sameName: number;
  /** « à reprendre avant le … » (case 39): the earliest erasure of an origin whose purchase is over; null while it runs. */
  deadline: string | null;
  declined: boolean;
}

/**
 * Records the offers of [me]: the invisible accounts, other than it, that
 * carried a purchase it holds now and that runs (not shared by Family
 * Sharing). An offer already made stays as it is (declined or not).
 */
export async function makeOffers(me: string): Promise<void> {
  const rows = await db.execute<{ user_id: string }>(sql`
    select distinct c.user_id from purchase_carriers c
    join subscriptions s on s.id = c.subscription_id
    where s.user_id = ${me} and s.active and (s.expires_at is null or s.expires_at > now())
      and s.ownership <> 'family_shared' and c.user_id <> ${me}`);
  const invisible = await invisibleAmong(db, rows.map((r) => r.user_id));
  if (invisible.size === 0) return;
  await db.insert(purchaseOffers).values([...invisible].map((originUserId) => ({ userId: me, originUserId }))).onConflictDoNothing();
}

/** The offers of [me] whose origin still exists and is invisible. */
async function liveOffers(ex: Executor, me: string): Promise<{ originUserId: string; declinedAt: Date | null }[]> {
  const offers = await ex.select({ originUserId: purchaseOffers.originUserId, declinedAt: purchaseOffers.declinedAt })
    .from(purchaseOffers).where(and(eq(purchaseOffers.userId, me), isNull(purchaseOffers.originAttachedAt)));
  const invisible = await invisibleAmong(ex, offers.map((o) => o.originUserId));
  return offers.filter((o) => invisible.has(o.originUserId));
}

/** When [origin] would be erased (lib/retention.ts); null while a purchase it carried may run. Never asks RevenueCat. */
async function erasureOf(ex: Executor, origin: string): Promise<Date | null> {
  const f = await erasureFacts(ex, origin);
  return f === null ? null : erasureAt(f, 'unknown');
}

/** What [me] can take back now, or null when nothing. */
export async function offerSummary(ex: Executor, me: string): Promise<OfferSummary | null> {
  const offers = await liveOffers(ex, me);
  if (offers.length === 0) return null;
  const account = await trackersOf(ex, me);
  const origins = await Promise.all(offers.map((o) => trackersOf(ex, o.originUserId)));
  const { trackers, sameName } = toTakeBack(origins, account);
  if (trackers.length === 0) return null;
  const giving = offers.filter((_, i) => origins[i].some((t) => trackers.includes(t)));
  const deadlines = (await Promise.all(giving.map((o) => erasureOf(ex, o.originUserId)))).filter((d): d is Date => d !== null);
  return {
    trackers: trackers.length,
    points: trackers.reduce((n, t) => n + t.cells.length, 0),
    sameName,
    deadline: deadlines.length === 0 ? null : new Date(Math.min(...deadlines.map((d) => d.getTime()))).toISOString(),
    declined: giving.every((o) => o.declinedAt !== null),
  };
}

/** Case 39, second end: an origin of [me] got an identity since, to be said once. */
export async function originMoved(ex: Executor, me: string): Promise<boolean> {
  const [row] = await ex.select({ one: sql`1` }).from(purchaseOffers)
    .where(and(eq(purchaseOffers.userId, me), isNotNull(purchaseOffers.originAttachedAt))).limit(1);
  return row !== undefined;
}

/** « Non, Premium seulement » (case 39): nothing copied; the offer stays for the settings line. */
export async function declineOffers(me: string): Promise<void> {
  await db.update(purchaseOffers).set({ declinedAt: new Date() }).where(and(eq(purchaseOffers.userId, me), isNull(purchaseOffers.declinedAt)));
}

/** The message of an origin that got an identity was said: those offers go. */
export async function forgetMovedOffers(me: string): Promise<void> {
  await db.delete(purchaseOffers).where(and(eq(purchaseOffers.userId, me), isNotNull(purchaseOffers.originAttachedAt)));
}

export interface TakeBackResult {
  taken: number;
  /** For the commit's announcements; absent from a replay. */
  rev?: number;
  told?: { userId: string; rev: number }[];
}

/**
 * « Reprendre mes trackers » (case 38): a copy of what is proposed — trackers,
 * legends, points, under new ids — after the account's own trackers, all
 * or nothing, in one transaction. The same request again (its answer lost)
 * gets the same answer and copies nothing twice. The account's other
 * phones read `trackers_added` once (as for a join); each origin whose
 * trackers were copied reads `purchase_taken` (case 40). Nothing is locked
 * or refused for the free limit: over it, the keep screen opens (case 19).
 */
export async function takeBackTrackers(me: string, requestId: string, sessionId: string | null): Promise<TakeBackResult> {
  return db.transaction(async (tx) => {
    const offers = await liveOffers(tx, me);
    await lockAccounts(tx, [me, ...offers.map((o) => o.originUserId)]);
    const [done] = await tx.select({ result: syncMutations.result }).from(syncMutations)
      .where(and(eq(syncMutations.userId, me), eq(syncMutations.id, requestId)));
    if (done) return { taken: (done.result as { taken: number }).taken };

    const account = await trackersOf(tx, me);
    const origins = await Promise.all(offers.map((o) => trackersOf(tx, o.originUserId)));
    const { trackers } = toTakeBack(origins, account);
    const result: TakeBackResult = { taken: trackers.length };
    if (trackers.length > 0) {
      const rev = await nextRev(tx, me);
      const last = account.reduce((m, t) => Math.max(m, t.position), -1);
      for (const [i, t] of trackers.entries()) {
        const [page] = await tx.insert(pages).values({
          userId: me, title: t.title, palette: t.palette, position: last + 1 + i,
          rev, editRev: rev, contentRev: rev, legendsOrderRev: rev, keepFree: false,
          cadence: t.cadence, scale: t.scale, reminder: t.reminder, template: t.template, templateForm: t.templateForm,
          estimate: t.estimate, fillConfirmedAt: t.fillConfirmedAt, healthConsentAt: t.healthConsentAt ?? null,
        }).returning({ id: pages.id });
        if (t.legends.length > 0) {
          const made = await tx.insert(legends).values(t.legends.map((l) => ({
            pageId: page.id, color: l.color, label: l.label, position: l.position, rev, editRev: rev,
            inScale: l.inScale ?? true, nothing: l.nothing ?? false, templateSlot: l.templateSlot ?? null,
          }))).returning({ id: legends.id, position: legends.position });
          // The rhythm's subject: the new legend at its place (chantier 5, lot 2).
          const subject = legendAtSamePlace(t.rhythmLegendId ?? null, t.legends.map((l) => ({ id: l.id ?? '', position: l.position })), made);
          if (subject !== null) await tx.update(pages).set({ rhythmLegendId: subject }).where(eq(pages.id, page.id));
        }
        if (t.cells.length > 0) {
          await tx.insert(cells).values(t.cells.map((c) => ({ pageId: page.id, year: c.year, month: c.month, day: c.day, color: c.color, comment: c.comment, rev, editRev: rev })));
        }
      }
      await tx.insert(accountNotices).values({ userId: me, rev, kind: 'trackers_added', count: trackers.length, originSessionId: sessionId });
      result.rev = rev;
      result.told = [];
      for (const [i, o] of offers.entries()) {
        if (!origins[i].some((t) => trackers.includes(t))) continue;
        const originRev = await nextRev(tx, o.originUserId);
        const [link] = await tx.execute<{ store: string }>(sql`
          select s.store from purchase_carriers pc join subscriptions s on s.id = pc.subscription_id
          where pc.user_id = ${o.originUserId} order by (s.user_id = ${me}) desc, s.updated_at desc limit 1`);
        await tx.insert(accountNotices).values({ userId: o.originUserId, rev: originRev, kind: 'purchase_taken', count: 0, data: { store: link?.store ?? null } });
        result.told.push({ userId: o.originUserId, rev: originRev });
      }
    }
    await tx.insert(syncMutations).values({ id: requestId, userId: me, result: { taken: result.taken } });
    return result;
  });
}

/** An account deleted or erased: the offers of its trackers go with it. */
export async function dropOffersOf(tx: Tx, origin: string): Promise<void> {
  await tx.delete(purchaseOffers).where(eq(purchaseOffers.originUserId, origin));
}

/** The origin [origin] got an identity (attached, or absorbed by a join): its offers say so once. */
export async function originAttached(tx: Tx, origin: string): Promise<void> {
  await tx.update(purchaseOffers).set({ originAttachedAt: new Date() })
    .where(and(eq(purchaseOffers.originUserId, origin), isNull(purchaseOffers.originAttachedAt)));
}

/**
 * A join: the offers of [from] follow [into] (none twice, none of its own
 * trackers). [from] as an origin got an identity — or, joined by the key
 * into another invisible account ([originStays], lot 5), its trackers are
 * in [into] now: the offers of them name [into].
 */
export async function offersFollow(tx: Tx, from: string, into: string, { originStays = false } = {}): Promise<void> {
  await tx.execute(sql`
    insert into ${purchaseOffers} (user_id, origin_user_id, made_at, declined_at, origin_attached_at)
    select ${into}, origin_user_id, made_at, declined_at, origin_attached_at from ${purchaseOffers}
    where user_id = ${from} and origin_user_id <> ${into}
    on conflict do nothing`);
  await tx.delete(purchaseOffers).where(eq(purchaseOffers.userId, from));
  await tx.delete(purchaseOffers).where(and(eq(purchaseOffers.userId, into), eq(purchaseOffers.originUserId, from)));
  if (!originStays) {
    await originAttached(tx, from);
    return;
  }
  await tx.execute(sql`
    insert into ${purchaseOffers} (user_id, origin_user_id, made_at, declined_at, origin_attached_at)
    select user_id, ${into}, made_at, declined_at, origin_attached_at from ${purchaseOffers}
    where origin_user_id = ${from} and user_id <> ${into}
    on conflict do nothing`);
  await tx.delete(purchaseOffers).where(eq(purchaseOffers.originUserId, from));
}

