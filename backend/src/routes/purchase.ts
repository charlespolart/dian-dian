import { Router } from 'express';
import { timingSafeEqual } from 'node:crypto';
import { db } from '../db/index.js';
import { deletedAccounts, subscriptions, subscriptionEvents, users } from '../db/schema.js';
import { requireAuth } from '../middleware/auth.js';
import { env } from '../lib/env.js';
import { entitlingSubscription } from '../lib/premium.js';
import { refusesTheRow } from '../lib/pgError.js';
import { entitlementAction, parseRcEvent, rcEventAccountIds, subscriptionEventRow, type EntitlementAction, type RcEvent } from '../lib/rcEvent.js';
import { eq, and, inArray, lt } from 'drizzle-orm';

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
// it does not know, a type it does not handle, a transfer, which carries no
// `app_user_id` — is answered 200, not refused.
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
    await keepAndApply(event, userId);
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
async function keepAndApply(event: RcEvent, userId: string | null): Promise<void> {
  const action = entitlementAction(event);
  const row = subscriptionEventRow(event, new Date());
  // No id of its own: nothing tells a second delivery from a new event.
  if (row === null) {
    await applyEntitlement(db, action, userId);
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
      await applyEntitlement(tx, action, userId);
    });
  } catch (err) {
    if (!(err instanceof EventNotKept)) throw err;
    console.error('RC webhook: event not recorded:', err.cause);
    await applyEntitlement(db, action, userId);
  }
}

async function applyEntitlement(handle: Db, action: EntitlementAction, userId: string | null): Promise<void> {
  switch (action.kind) {
    case 'upsert':
      // A purchase with no account of ours behind it has no one to entitle.
      if (userId === null) return;
      await upsertSubscription(handle, {
        userId,
        store: action.store,
        productId: action.productId,
        txId: action.txId,
        expiresAt: action.expiresAt,
        active: true,
      });
      return;
    case 'deactivate':
      await deactivateByTransaction(handle, action.txId);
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
    case 'transfer':
      // `userId` is the transfer's destination: the first account it lists
      // that exists. Without one there is no one to move the purchases to.
      if (userId === null) return;
      await handle.update(subscriptions)
        .set({ userId, updatedAt: new Date() })
        .where(and(
          inArray(subscriptions.userId, action.from),
          action.store === null ? undefined : eq(subscriptions.store, action.store),
        ));
      return;
    case 'none':
      return;
    default: {
      // A new kind of action must be handled here: the compiler says so.
      const unhandled: never = action;
      throw new Error(`Unhandled entitlement action: ${JSON.stringify(unhandled)}`);
    }
  }
}

interface UpsertParams {
  userId: string;
  store: string;
  productId: string;
  txId: string;
  expiresAt: Date | null;
  active: boolean;
}

/// Atomic upsert keyed by original_transaction_id: a subscription is one
/// row from its first purchase to every renewal, so the second event of a
/// transaction updates the row of the first instead of failing on the
/// unique constraint.
async function upsertSubscription(handle: Db, params: UpsertParams): Promise<void> {
  if (!params.txId) return; // can't dedupe without a transaction id

  await handle.insert(subscriptions)
    .values({
      userId: params.userId,
      store: params.store,
      productId: params.productId,
      originalTransactionId: params.txId,
      expiresAt: params.expiresAt,
      active: params.active,
    })
    .onConflictDoUpdate({
      target: subscriptions.originalTransactionId,
      set: {
        // The subscription belongs to the account its latest purchase event
        // names. That is how a purchase restored on another account is
        // caught up when its TRANSFER never got here (lost, sent before this
        // server handled them, or made through a device not logged in).
        userId: params.userId,
        active: params.active,
        productId: params.productId,
        expiresAt: params.expiresAt,
        updatedAt: new Date(),
      },
    });
}

async function deactivateByTransaction(handle: Db, txId: string): Promise<void> {
  if (!txId) return;
  await handle.update(subscriptions)
    .set({ active: false, updatedAt: new Date() })
    .where(eq(subscriptions.originalTransactionId, txId));
}

// `env` is imported to fail fast at startup if env loading regresses; the
// webhook secret itself is read directly from process.env so it can rotate
// without a code change.
void env;

export default router;
