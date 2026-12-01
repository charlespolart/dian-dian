/**
 * Reading a RevenueCat webhook event. Pure functions, no database: the
 * route (`routes/purchase.ts`) decides what to store and what to change
 * from what these return.
 *
 * RevenueCat's fields are read defensively. Only `type`, `id` and
 * `event_timestamp_ms` are on every event; the rest depends on the type
 * (a TRANSFER has no `app_user_id`), new types and fields appear over time,
 * and a value can be null. A field that is missing or of the wrong type is
 * simply absent: it never throws, because a purchase must not fail on what
 * is only measurement.
 * Fields: https://www.revenuecat.com/docs/integrations/webhooks/event-types-and-fields
 */
import type { NewSubscriptionEvent } from '../db/schema.js';

export type RcEvent = Record<string, unknown> & { type: string };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const str = (v: unknown): string | null => (typeof v === 'string' && v !== '' ? v : null);
const num = (v: unknown): number | null => (typeof v === 'number' && Number.isFinite(v) ? v : null);
const bool = (v: unknown): boolean | null => (typeof v === 'boolean' ? v : null);
/** A timestamp in milliseconds; a number no date can hold gives an invalid Date. */
const rawDate = (v: unknown): Date | null => {
  const ms = num(v);
  return ms === null ? null : new Date(ms);
};
/** The same for the kept row, where what cannot be read is simply absent. */
const date = (v: unknown): Date | null => {
  const d = rawDate(v);
  return d === null || Number.isNaN(d.getTime()) ? null : d;
};

/** The `event` of a webhook body, when it is an object with a type. */
export function parseRcEvent(body: unknown): RcEvent | null {
  if (typeof body !== 'object' || body === null) return null;
  const event = (body as { event?: unknown }).event;
  if (typeof event !== 'object' || event === null) return null;
  return str((event as { type?: unknown }).type) === null ? null : (event as RcEvent);
}

/** `value` when it is one of our account ids (a uuid), lower-cased; else null. */
function accountId(value: unknown): string | null {
  const id = str(value);
  return id !== null && UUID.test(id) ? id.toLowerCase() : null;
}

/** The account ids of ours in a list RevenueCat sends (ids and their aliases), once each. */
function accountIds(list: unknown): string[] {
  if (!Array.isArray(list)) return [];
  return [...new Set(list.map(accountId).filter((id): id is string => id !== null))];
}

/**
 * The accounts of ours the event may be about, the likeliest first: its
 * `app_user_id`, or for a TRANSFER (which has none) every account of ours
 * the purchase goes to, in the order RevenueCat gives them. Empty when there
 * is none: one of RevenueCat's anonymous ids (`$RCAnonymousID:…`, a device
 * not logged in yet) or anything else that is not one of our uuids is not an
 * account. Which of them still exists is the caller's question: the event is
 * about the first that does.
 */
export function rcEventAccountIds(event: RcEvent): string[] {
  if (event.type === 'TRANSFER') return accountIds(event.transferred_to);
  const id = accountId(event.app_user_id);
  return id === null ? [] : [id];
}

/**
 * The fields that say who an event is about. None is kept in the payload:
 * the row's `user_id` says it for an account of ours, and goes with the
 * account when it is deleted. Events keep arriving after that (deleting an
 * account does not cancel a store subscription), and a transfer names two
 * accounts: kept as received, those rows would hold an account's ids long
 * after it is gone. Subscriber attributes are free-form and can hold an
 * e-mail address or a name.
 */
const WHO = new Set(['app_user_id', 'original_app_user_id', 'aliases', 'transferred_from', 'transferred_to', 'subscriber_attributes']);

/**
 * The row of `subscription_events` for this event, without its account
 * (looked up by the caller). Null when the event has no id of its own:
 * without it a retried delivery could not be told from a new event.
 * `now` dates an event that carries no timestamp.
 */
export function subscriptionEventRow(event: RcEvent, now: Date): Omit<NewSubscriptionEvent, 'userId'> | null {
  const rcEventId = str(event.id);
  if (rcEventId === null) return null;
  const payload = Object.fromEntries(Object.entries(event).filter(([field]) => !WHO.has(field)));
  return {
    rcEventId,
    type: event.type,
    environment: str(event.environment),
    store: str(event.store),
    productId: str(event.product_id),
    periodType: str(event.period_type),
    priceUsd: num(event.price),
    priceLocal: num(event.price_in_purchased_currency),
    currency: str(event.currency),
    countryCode: str(event.country_code),
    cancelReason: str(event.cancel_reason),
    expirationReason: str(event.expiration_reason),
    isTrialConversion: bool(event.is_trial_conversion),
    originalTransactionId: str(event.original_transaction_id),
    eventAt: date(event.event_timestamp_ms) ?? now,
    purchasedAt: date(event.purchased_at_ms),
    expiresAt: date(event.expiration_at_ms),
    payload,
  };
}

/** What an event does to the `subscriptions` table (the current state). */
export type EntitlementAction =
  /**
   * Set the subscription of this transaction (`txId`, the original) for the
   * event's account. `latestTxId`: the event's own transaction. `bought`: a
   * purchase (not a renewal), which says who bought it.
   */
  | {
    kind: 'upsert'; store: string; productId: string; txId: string; latestTxId: string | null;
    expiresAt: Date | null; ownership: 'purchased' | 'family_shared'; bought: boolean;
  }
  /** The purchase of this transaction is over since `at` (null: when received); `refunded` by the store. */
  | { kind: 'deactivate'; txId: string; latestTxId: string | null; refunded: boolean; at: Date | null }
  /** The subscription of this transaction stays open until `until` (a grace period). */
  | { kind: 'extend'; txId: string; until: Date }
  /**
   * A purchase changed account at RevenueCat: `from` and `to` are the
   * accounts of ours it left and reached (either may be empty, not both).
   * The route asks RevenueCat what each holds; what it cannot settle moves
   * from `from` to the first of `to` as before lot 4 — those of `store`
   * when the transfer names one, all of them otherwise.
   */
  | { kind: 'transfer'; from: string[]; to: string[]; store: string | null }
  /** The event cannot be read whole (a subscription without an end): ask RevenueCat about the account. */
  | { kind: 'ask' }
  | { kind: 'none' };

const NONE: EntitlementAction = { kind: 'none' };
/** A cancellation dated up to this long after its event is over now (a refund). */
const REFUND_SLACK_MS = 60_000;

function storeName(rcStore: unknown): string {
  if (rcStore === 'APP_STORE' || rcStore === 'MAC_APP_STORE') return 'apple';
  if (rcStore === 'PLAY_STORE') return 'google';
  return str(rcStore)?.toLowerCase() ?? 'unknown';
}

export function entitlementAction(event: RcEvent): EntitlementAction {
  // Someone restored a purchase on another account: RevenueCat moved the
  // entitlement, and so do we — when both ends are accounts of ours. A
  // transfer to an anonymous id (a device not logged in) is left alone:
  // taking premium away on that would cut off a customer who paid.
  //
  // Some transfers name a store ("Store of the transferred purchases" is
  // all RevenueCat's documentation says of the field, marked "sometimes").
  // Our reading: a restore goes through one store account, so only the
  // purchases of that store move, and an account that also bought in the
  // other store keeps what it bought there. If that reading is wrong, a
  // subscription is caught up at its next renewal (it follows the account
  // its events name); a lifetime bought in the other store would stay on
  // the account it left.
  //
  // Since lot 4 the route asks RevenueCat what each account holds, so a
  // transfer with an account of ours on one side only counts too: a
  // purchase that arrives from an anonymous id (a device not logged in) is
  // found on the account it reached (PRICING, « Trouvé pendant le chantier
  // 0 », point 2).
  if (event.type === 'TRANSFER') {
    const to = accountIds(event.transferred_to);
    const ours = accountIds(event.transferred_from);
    const from = ours.filter((id) => !to.includes(id));
    if (to.length === 0 && from.length === 0) return NONE;
    if (from.length === 0 && ours.length > 0) return NONE; // to itself
    return { kind: 'transfer', from, to, store: str(event.store) === null ? null : storeName(event.store) };
  }

  // A subscription is keyed by its original transaction; without one there
  // is nothing to set or to end.
  const txId = str(event.original_transaction_id) ?? str(event.transaction_id);
  if (txId === null) return NONE;
  const latestTxId = str(event.transaction_id);
  const sentAt = date(event.event_timestamp_ms);

  switch (event.type) {
    case 'INITIAL_PURCHASE':
    case 'RENEWAL':
    case 'NON_RENEWING_PURCHASE':
    case 'PRODUCT_CHANGE':
    case 'UNCANCELLATION':
    case 'SUBSCRIPTION_EXTENDED': {
      // Absent means a purchase with no end — for a non-renewing purchase
      // (a lifetime) only. A subscription event without its end cannot be
      // read whole: RevenueCat is asked instead of giving Premium for ever
      // (PRICING, « Trouvé pendant le chantier 0 », point 4). A value that is
      // there but that no date can hold stays an invalid date, the write
      // refuses it and the event is answered 500 — never a lifetime given by
      // mistake.
      const expiresAt = rawDate(event.expiration_at_ms);
      if (expiresAt === null && event.type !== 'NON_RENEWING_PURCHASE') return { kind: 'ask' };
      return {
        kind: 'upsert',
        store: storeName(event.store),
        productId: str(event.product_id) ?? '',
        txId,
        latestTxId,
        expiresAt,
        ownership: event.is_family_share === true ? 'family_shared' : 'purchased',
        bought: event.type === 'INITIAL_PURCHASE' || event.type === 'NON_RENEWING_PURCHASE',
      };
    }

    case 'EXPIRATION':
      return { kind: 'deactivate', txId, latestTxId, refunded: false, at: date(event.expiration_at_ms) ?? sentAt };

    // A cancellation only stops the renewal: access ends at the EXPIRATION
    // that follows — a billing error included, whose grace period may run on
    // (review of lot 4, I3). Over now: one with no end at all (a lifetime),
    // and a refund (`CUSTOMER_SUPPORT`) whose end is already past (RevenueCat
    // dates it a moment around the event) — nothing says an EXPIRATION
    // follows a refund (PRICING, point 3).
    case 'CANCELLATION': {
      const end = date(event.expiration_at_ms);
      const now = sentAt?.getTime() ?? Date.now();
      const refunded = event.cancel_reason === 'CUSTOMER_SUPPORT';
      if (end !== null && (!refunded || end.getTime() > now + REFUND_SLACK_MS)) return NONE;
      return { kind: 'deactivate', txId, latestTxId, refunded, at: end ?? sentAt };
    }

    // A payment failed. With a grace period (set in the store), the customer
    // keeps access until its end while the store retries; without one the
    // period paid for simply runs out. Either way access is not cut here:
    // an EXPIRATION says when it is over.
    case 'BILLING_ISSUE': {
      const until = rawDate(event.grace_period_expiration_at_ms);
      return until === null ? NONE : { kind: 'extend', txId, until };
    }

    // SUBSCRIPTION_PAUSED: the period paid for runs to its end, the pause
    // starts at an EXPIRATION. SUBSCRIBER_ALIAS, TEST and any type this code
    // does not know change nothing.
    default:
      return NONE;
  }
}
