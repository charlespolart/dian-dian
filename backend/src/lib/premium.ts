import { and, eq, gt, isNull, or, sql } from 'drizzle-orm';
import { db } from '../db/index.js';
import { cells, pages, subscriptions, users } from '../db/schema.js';
import { activityWindow } from './activityWindow.js';
import { lockedPageIdsFor } from './trackerLock.js';

/** Free accounts own at most this many trackers (the app shows the same number). */
export const maxFreeTrackers = 3;

/**
 * The subscription that makes the account premium right now: open, and not
 * past its end (a lifetime purchase has none). An account can hold several
 * rows — a period that ran out and whose EXPIRATION is yet to come, next to
 * a purchase that is valid — so the expiry is part of the query, never a
 * check on whichever row comes first. The one that lasts longest wins.
 * [ex]: a transaction, to read what it wrote (lib/purchases.ts).
 */
export async function entitlingSubscription(userId: string, ex: Pick<typeof db, 'select'> = db) {
  const [sub] = await ex.select()
    .from(subscriptions)
    .where(and(
      eq(subscriptions.userId, userId),
      eq(subscriptions.active, true),
      or(isNull(subscriptions.expiresAt), gt(subscriptions.expiresAt, new Date())),
    ))
    .orderBy(sql`${subscriptions.expiresAt} desc nulls first`)
    .limit(1);
  return sub;
}

export async function hasActiveSubscription(userId: string): Promise<boolean> {
  return (await entitlingSubscription(userId)) !== undefined;
}

/** VIP (manual flag, never counted as a customer) or an active subscription: no free-tier limits. */
export async function isUnlimited(userId: string): Promise<boolean> {
  const [u] = await db.select({ vip: users.vip }).from(users).where(eq(users.id, userId)).limit(1);
  if (u?.vip) return true;
  return hasActiveSubscription(userId);
}

export type PageActivity = { recentCells: number; lastCellAt: Date | null };

/**
 * Per page, all years: its days filled among the last 90 (today and the 89
 * before), by their own date — never by when they were written, so a past
 * day coloured today does not count and the number never passes 90, as the
 * keep screen says (« … jours remplis sur les 90 derniers ») — and the last
 * cell date. The phone's copy counts the same, on the same UTC date
 * (`activityWindow`, `LocalStore.load`).
 */
export async function pageActivity(userId: string, now = new Date()): Promise<Map<string, PageActivity>> {
  const day = sql`(${cells.year} * 10000 + ${cells.month} * 100 + ${cells.day})`;
  const { from, to } = activityWindow(now);
  const rows = await db.select({
    pageId: cells.pageId,
    recent: sql<number>`count(*) filter (where ${cells.color} is not null and ${day} between ${from} and ${to})`,
    last: sql<Date | string | null>`max(${cells.updatedAt})`,
  })
    .from(cells)
    .innerJoin(pages, eq(pages.id, cells.pageId))
    .where(eq(pages.userId, userId))
    .groupBy(cells.pageId);
  return new Map(rows.map((r) => [r.pageId, {
    recentCells: Number(r.recent ?? 0),
    lastCellAt: r.last ? new Date(r.last) : null,
  }]));
}

/**
 * Pages the free tier locks for this account (empty for VIP / subscribers
 * and for accounts at or under the limit — the common case, one query).
 */
export async function lockedPageIds(userId: string): Promise<Set<string>> {
  const rows = await db.select({ id: pages.id, createdAt: pages.createdAt, keepFree: pages.keepFree })
    .from(pages)
    .where(eq(pages.userId, userId));
  if (rows.length <= maxFreeTrackers) return new Set();
  if (await isUnlimited(userId)) return new Set();
  const activity = await pageActivity(userId);
  return lockedPageIdsFor(rows.map((r) => ({
    id: r.id,
    createdAt: r.createdAt,
    keepFree: r.keepFree,
    recentCells: activity.get(r.id)?.recentCells ?? 0,
    lastCellAt: activity.get(r.id)?.lastCellAt ?? null,
  })), maxFreeTrackers);
}
