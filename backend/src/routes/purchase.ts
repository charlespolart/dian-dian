import { Router } from 'express';
import { timingSafeEqual } from 'node:crypto';
import { db } from '../db/index.js';
import { deletedAccounts, subscriptions, subscriptionEvents, users } from '../db/schema.js';
import { requireAuth } from '../middleware/auth.js';
import { env } from '../lib/env.js';
import { entitlingSubscription } from '../lib/premium.js';
import { refusesTheRow } from '../lib/pgError.js';
import { countAccount } from '../lib/accountCounts.js';
import { holdPurchase, invisibleAmong, learnRcId, reconcile, relinkCarriers } from '../lib/purchases.js';
import { entitlementAction, parseRcEvent, rcEventAccountIds, subscriptionEventRow, type EntitlementAction, type RcEvent } from '../lib/rcEvent.js';
import { eq, and, inArray, lt, sql } from 'drizzle-orm';

const router = Router();

// ---------------------------------------------------------------------------
// GET /api/purchase/status
// Returns the active premium status for the authenticated user. Read-only —
// the source of truth is updated by RevenueCat via the webhook below.
// ---------------------------------------------------------------------------
router.get('/status', requireAuth, async (req, res) => {
  try {
    // The same answer as everywhere else on the server (lib/premium.ts).
    // Reading only: a period that ran out is closed by RevenueCat's
    // EXPIRATION, not here — closing it on sight could undo a renewal or a
    // grace period that arrives a moment later.
    const sub = await entitlingSubscription(req.userId!);
    if (!sub) {
      res.json({ premium: false });
      return;
    }
    res.json({ premium: true, productId: sub.productId, expiresAt: sub.expiresAt });
  } catch (err) {
    console.error('Purchase status error:', err);
    res.status(500).json({ error: 'Server error' });
  }
});

// ---------------------------------------------------------------------------
// POST /api/purchase/webhook
// RevenueCat → us. Configure the webhook in the RC dashboard
// (Integrations → Webhooks) with this URL and the secret below as the
// Authorization header.
// Docs: https://www.revenuecat.com/docs/integrations/webhooks
//
// Auth: RevenueCat sends the value typed in its dashboard verbatim in the
// `Authorization` header, and that static secret is what is checked here.
// See ~/Documents/Coding/playbook/third-party/revenuecat.md
//
// Every authenticated event is kept as it arrived in `subscription_events`
// (what was bought, at what price, trial or not, why it ended) and applied
// to `subscriptions`, the current state — once: see `keepAndApply`. Reading
// the event is in lib/rcEvent.ts.
//
// RevenueCat retries anything but a 200 (5 times, over about 80 minutes),
// so an event this server can read but has nothing to do with — an account
// it does not know, a type it does not handle — is answered 200, not refused.
//
// Since chantier 9, lot 4 the server also asks RevenueCat (lib/purchases.ts):
// a TRANSFER puts each account of ours it names in step with RevenueCat (the
// event names only the accounts), an event that cannot be read whole asks
// about its account, and after each event the purchase learns its
// RevenueCat id. RevenueCat silent: a transfer moves what it moved before
// lot 4 — an outage is never worse than before.
// ---------------------------------------------------------------------------
/// Constant-time comparison of the `Authorization` header against the
/// configured secret. Fails closed (returns false) when either is missing —
/// which yields a 401 from the handler so RC stops retrying instead of
/// looping on a 5xx until the secret is set.
function verifyAuthorization(header: string | undefined): boolean {
  if (!header) return false;
  const secret = process.env.REVENUECAT_WEBHOOK_SECRET;
  if (!secret) return false;
  const a = Buffer.from(header, 'utf8');
  const b = Buffer.from(secret, 'utf8');
  if (a.length !== b.length) return false; // timingSafeEqual requires equal-length buffers
  return timingSafeEqual(a, b);
}

router.post('/webhook', async (req, res) => {
  if (!process.env.REVENUECAT_WEBHOOK_SECRET) {
    console.error('REVENUECAT_WEBHOOK_SECRET not configured');
  }
  if (!verifyAuthorization(req.headers.authorization)) {
    res.status(401).json({ error: 'Unauthorized' });
    return;
  }

  const event = parseRcEvent(req.body);
  if (!event) {
    res.status(400).json({ error: 'Invalid event' });
    return;
  }

  try {
    // The account the event is about, when it is one of ours and still
    // exists: not an anonymous RevenueCat id (a device not logged in yet),
    // not an account deleted since.
    const userId = await firstExistingAccount(rcEventAccountIds(event));
    const action = entitlementAction(event);
    if (action.kind === 'transfer') {
      await transferEvent(event, action, userId);
    } else {
      await keepAndApply(event, (handle) => applyEntitlement(handle, event, action, userId), userId);
      await afterEvent(action, userId);
    }
    res.json({ ok: true });
  } catch (err) {
    console.error('RC webhook error:', err);
    res.status(500).json({ error: 'Server error' });
  }
});

/// The first of `ids` that is an account, in their order; null when none is.
/// An account absorbed by another (chantier 9, lot 3) stands for that one:
/// RevenueCat may still name it, and its purchase moved there.
async function firstExistingAccount(ids: string[]): Promise<string | null> {
  if (ids.length === 0) return null;
  const absorbed = new Map((await db.select({ userId: deletedAccounts.userId, mergedInto: deletedAccounts.mergedInto }).from(deletedAccounts)
    .where(inArray(deletedAccounts.userId, ids))).filter((r) => r.mergedInto).map((r) => [r.userId, r.mergedInto!]));
  const resolved = ids.map((id) => absorbed.get(id) ?? id);
  const rows = await db.select({ id: users.id }).from(users).where(inArray(users.id, resolved));
  const existing = new Set(rows.map((row) => row.id));
  return resolved.find((id) => existing.has(id)) ?? null;
}

/// The database, or a transaction of it.
type Db = typeof db | Parameters<Parameters<typeof db.transaction>[0]>[0];

/// The database refused the event's row for what it holds; `cause` is why.
class EventNotKept extends Error {
  constructor(readonly cause: unknown) {
    super('RevenueCat event not kept');
  }
}

/// Keeps the event as it arrived and applies it to `subscriptions`, once
/// per event. RevenueCat delivers an event again when our answer did not
/// reach it, under the same id and up to 80 minutes later: other events may
/// have come by then (the purchase restored back, the subscription expired)
/// and applying the old one again would undo them. So the row and its
/// effect go together, in one transaction: an id already kept is an event
/// already applied, and changes nothing; an effect that fails keeps no row,
/// and the delivery RevenueCat retries for our 500 does both again.
///
/// Keeping the event is measurement and must not cost a purchase: when the
/// database refuses the row for what it holds (a character it cannot store,
/// and it would refuse it again), that is logged — "RC webhook: event not
/// recorded", the one complete trace of it — and the event is applied on
/// its own. A failure of the moment (a connection that dropped, a query
/// cancelled) is not that: nothing is applied, the answer is 500, and the
/// delivery RevenueCat retries finds the database back.
///
/// To replay an event by hand (RevenueCat's dashboard can send one again),
/// delete its row first (`rc_event_id`): while the row is there, the event
/// counts as applied.
async function keepAndApply(event: RcEvent, apply: (handle: Db) => Promise<void>, userId: string | null): Promise<void> {
  const row = subscriptionEventRow(event, new Date());
  // No id of its own: nothing tells a second delivery from a new event.
  if (row === null) {
    await apply(db);
    return;
  }

  try {
    await db.transaction(async (tx) => {
      const kept = await tx.insert(subscriptionEvents)
        .values({ ...row, userId })
        .onConflictDoNothing({ target: subscriptionEvents.rcEventId })
        .returning({ id: subscriptionEvents.id })
        .catch((err: unknown) => { throw refusesTheRow(err) ? new EventNotKept(err) : err; });
      if (kept.length === 0) return; // delivered before, and applied then
      await apply(tx);
    });
  } catch (err) {
    if (!(err instanceof EventNotKept)) throw err;
    console.error('RC webhook: event not recorded:', err.cause);
    await apply(db);
  }
}

/** Whether the event of this id was kept already (a delivery RevenueCat sends again). */
async function alreadyKept(event: RcEvent): Promise<boolean> {
  const row = subscriptionEventRow(event, new Date());
  if (row === null) return false;
  const [found] = await db.select({ id: subscriptionEvents.id }).from(subscriptionEvents).where(eq(subscriptionEvents.rcEventId, row.rcEventId));
  return found !== undefined;
}

/**
 * A purchase changed account at RevenueCat (a restore, a purchase made by a
 * store account that already had it). The event names the accounts, not the
 * purchase: each account of ours on either side is put in step with
 * RevenueCat first (outside the event's transaction: it asks RevenueCat).
 * What that leaves unsettled on the accounts it left — RevenueCat could not
 * find it, or did not answer at all — moves to the account it reached as
 * before lot 4 (only the purchases of the store it names), in the event's
 * transaction: a delivery sent again does nothing twice.
 */
async function transferEvent(event: RcEvent, action: Extract<EntitlementAction, { kind: 'transfer' }>, userId: string | null): Promise<void> {
  if (await alreadyKept(event)) return;
  const reached = await existingAccounts(action.to);
  const left = await existingAccounts(action.from);
  const unsettled = new Map<string, string[] | 'all'>();
  for (const id of [...new Set([...reached, ...(userId ? [userId] : [])])]) await reconcile(id, { path: 'webhook' });
  for (const id of left) {
    const result = await reconcile(id, { path: 'webhook' });
    unsettled.set(id, result.checked ? result.unresolved : 'all');
  }
  await keepAndApply(event, async (handle) => {
    // `userId` is the transfer's destination: the first account it lists
    // that exists. Without one there is no one to move the purchases to.
    if (userId === null) return;
    for (const [from, rows] of unsettled) {
      if (rows !== 'all' && rows.length === 0) continue;
      const moving = await handle.select({ id: subscriptions.id, originalTransactionId: subscriptions.originalTransactionId, rcId: subscriptions.rcId })
        .from(subscriptions)
        .where(and(
          eq(subscriptions.userId, from),
          rows === 'all' ? undefined : inArray(subscriptions.id, rows),
          action.store === null ? undefined : eq(subscriptions.store, action.store),
        ));
      for (const row of moving) await holdPurchase(handle, row, userId);
    }
  }, userId);
}

/** The accounts among [ids] that exist, in their order. */
async function existingAccounts(ids: string[]): Promise<string[]> {
  if (ids.length === 0) return [];
  const rows = await db.select({ id: users.id }).from(users).where(inArray(users.id, ids));
  const existing = new Set(rows.map((r) => r.id));
  return ids.filter((id) => existing.has(id));
}

/**
 * After the event is applied, best effort (a failure is logged, the event
 * stays applied): the purchase learns its RevenueCat id, and an event that
 * could not be read whole asks RevenueCat about its account.
 */
async function afterEvent(action: EntitlementAction, userId: string | null): Promise<void> {
  try {
    if (action.kind === 'ask') {
      if (userId !== null) await reconcile(userId, { path: 'webhook' });
      return;
    }
    if (action.kind === 'upsert' || action.kind === 'deactivate') await learnRcId(action.txId, action.latestTxId);
  } catch (err) {
    console.error('RC webhook: asking RevenueCat after the event failed:', err);
  }
}

async function applyEntitlement(handle: Db, event: RcEvent, action: EntitlementAction, userId: string | null): Promise<void> {
  switch (action.kind) {
    case 'upsert':
      await upsertSubscription(handle, event, action, userId);
      return;
    case 'deactivate':
      await handle.update(subscriptions)
        .set({
          active: false,
          endedAt: action.at ?? new Date(),
          latestTransactionId: action.latestTxId ?? sql`${subscriptions.latestTransactionId}`,
          updatedAt: new Date(),
        })
        .where(eq(subscriptions.originalTransactionId, action.txId));
      return;
    case 'extend':
      // Only ever later, and never on a purchase with no end (a lifetime's
      // `expires_at` is null, which `lt` does not match). A subscription an
      // EXPIRATION has closed stays closed: nothing here reopens it.
      await handle.update(subscriptions)
        .set({ expiresAt: action.until, updatedAt: new Date() })
        .where(and(
          eq(subscriptions.originalTransactionId, action.txId),
          lt(subscriptions.expiresAt, action.until),
        ));
      return;
    case 'transfer': // handled before (transferEvent)
    case 'ask': // after the event (afterEvent)
    case 'none':
      return;
    default: {
      // A new kind of action must be handled here: the compiler says so.
      const unhandled: never = action;
      throw new Error(`Unhandled entitlement action: ${JSON.stringify(unhandled)}`);
    }
  }
}

/// Keyed by original_transaction_id: a subscription is one row from its
/// first purchase to every renewal, so the second event of a transaction
/// updates the row of the first instead of failing on the unique
/// constraint.
///
/// The subscription belongs to the account its latest purchase event names.
/// That is how a purchase restored on another account is caught up when its
/// TRANSFER never got here (lost, sent before this server handled them, or
/// made through a device not logged in). An event that names no account of
/// ours updates the row it has and never makes one: there is no one to give
/// it to. A purchase (not a renewal) says who bought it; an invisible account
/// that holds it is remembered as one of its carriers (lib/purchases.ts).
async function upsertSubscription(handle: Db, event: RcEvent, a: Extract<EntitlementAction, { kind: 'upsert' }>, userId: string | null): Promise<void> {
  const state = {
    active: true,
    productId: a.productId,
    expiresAt: a.expiresAt,
    ownership: a.ownership,
    endedAt: null,
    updatedAt: new Date(),
  };
  if (userId === null) {
    await handle.update(subscriptions)
      .set({ ...state, ...(a.latestTxId !== null ? { latestTransactionId: a.latestTxId } : {}) })
      .where(eq(subscriptions.originalTransactionId, a.txId));
    return;
  }
  const [row] = await handle.insert(subscriptions)
    .values({
      userId,
      store: a.store,
      originalTransactionId: a.txId,
      latestTransactionId: a.latestTxId ?? a.txId,
      boughtBy: a.bought ? userId : null,
      ...state,
    })
    .onConflictDoUpdate({
      target: subscriptions.originalTransactionId,
      set: {
        ...state,
        latestTransactionId: sql`coalesce(excluded.latest_transaction_id, ${subscriptions.latestTransactionId})`,
        boughtBy: sql`coalesce(${subscriptions.boughtBy}, excluded.bought_by)`,
      },
    })
    .returning({ id: subscriptions.id, originalTransactionId: subscriptions.originalTransactionId, rcId: subscriptions.rcId, inserted: sql<boolean>`xmax = 0` });
  if (row.inserted) await relinkCarriers(handle, row);
  await holdPurchase(handle, row, userId);
  if (event.type === 'INITIAL_PURCHASE' && (await invisibleAmong(handle, [userId])).size > 0) {
    await countAccount(handle, 'purchase.by_invisible');
  }
}

// `env` is imported to fail fast at startup if env loading regresses; the
// webhook secret itself is read directly from process.env so it can rotate
// without a code change.
void env;

export default router;
