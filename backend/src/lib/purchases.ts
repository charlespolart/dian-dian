/**
 * Who holds which purchase (chantier 9, lot 4): the server asks RevenueCat
 * what an account holds and puts our rows in step with it — the
 * reconciliation. The app asks for it after a purchase, a restore, and a
 * purchase the store brought without a gesture; the webhook after a
 * transfer.
 *
 * The rules it keeps (plan, « Après la relecture des choix », 3):
 * - a row is never ended because RevenueCat gives nothing: a row of the
 *   account that RevenueCat no longer gives it is searched by its store ids,
 *   and moved only to an account of ours RevenueCat names, ended only when
 *   RevenueCat finds it and it gives no access any more; not found, no
 *   answer, or a holder that is not one of ours (an anonymous id, an account
 *   long gone) keeps it — no one becomes free by paying;
 * - an account absorbed into this one stands for it (`merged_into`);
 * - every call to RevenueCat comes first, outside any transaction; then one
 *   transaction locks the accounts touched in order and the rows, and checks
 *   each row is as it was read (in SQL, by its `updated_at`); a row changed
 *   meanwhile gets one more pass, then is left;
 * - one row per RevenueCat id: two rows found for one purchase are made one.
 *
 * `decide` is the pure part: what to do from what was read. `reconcile` reads,
 * decides and applies.
 */
import { and, eq, inArray, isNull, or, sql } from 'drizzle-orm';
import { db } from '../db/index.js';
import { accountNotices, deletedAccounts, purchaseCarriers, subscriptions, users } from '../db/schema.js';
import { countAccount } from './accountCounts.js';
import { lockAccounts } from './joinAccounts.js';
import { refusesTheRow } from './pgError.js';
import { entitlingSubscription } from './premium.js';
import { rc, type RcApps, type RcHeld, type RcItem, type RcLookup } from './revenuecat.js';
import { nextRev, type Tx } from './revs.js';
import { broadcast, notifySync } from './ws.js';
import { originAttached } from './offers.js';

type Executor = Tx | typeof db;

/** One of our rows, as read before RevenueCat was asked. */
export interface Row {
  id: string;
  userId: string;
  rcId: string | null;
  originalTransactionId: string;
  latestTransactionId: string | null;
  store: string;
  active: boolean;
  /** Milliseconds; null for a purchase with no end. */
  expiresAt: number | null;
  ownership: string;
  boughtBy: string | null;
  boughtSessionId: string | null;
  /** The account that held it before, and since when (ms) the present one does. */
  previousUserId: string | null;
  heldSince: number | null;
  /** `updated_at` as PostgreSQL wrote it: compared in SQL under the lock. */
  version: string;
  createdAt: string;
}

/** What was read, for one account. */
export interface Facts {
  me: string;
  /** What RevenueCat says the account holds (premium items, given access or not). */
  held: RcItem[];
  /** RevenueCat id → the store id of a subscription's first transaction, when learnt. */
  originals: Map<string, string>;
  /** Every row that may be one of these purchases, and the account's open rows. */
  rows: Row[];
  /** For each open row of the account that RevenueCat does not give it: who holds it. */
  lookups: Map<string, RcLookup>;
  /** RevenueCat customer id → the account of ours it stands for (absorbed accounts resolved), or null. */
  owners: Map<string, string | null>;
  /** Our accounts involved, invisible or attached. */
  kinds: Map<string, 'invisible' | 'attached'>;
  now: Date;
}

export type Op =
  /** Two rows of one purchase: [drop]'s carriers and buyer go to [keep], [drop] goes. */
  | { op: 'merge'; keep: Row; drop: Row; rcId: string }
  /** A purchase the account holds that we never saw. */
  | { op: 'create'; item: RcItem; original: string; product: string; boughtBy: string | null }
  /** The row is the account's, in step with RevenueCat (moved here when it was elsewhere). */
  | { op: 'take'; row: Row; item: RcItem }
  /** The account's row goes to the account of ours RevenueCat says holds it. */
  | { op: 'move'; row: Row; to: string; item: RcItem }
  /** RevenueCat finds the purchase and it gives no access any more. */
  | { op: 'end'; row: Row; item: RcItem; refunded: boolean }
  /** The row stays where it is and learns RevenueCat's id and latest store id. */
  | { op: 'learn'; row: Row; item: RcItem };

export type KeptWhy = 'here' | 'holder_not_ours' | 'not_found' | 'no_answer';

export interface Found {
  rcId: string;
  store: string;
  product: string;
  /** Where the purchase was before: nowhere we knew, here, or on another account of ours of that kind. */
  cameFrom: 'none' | 'here' | 'invisible' | 'attached';
  /** Case 31: the store already had it (moved from elsewhere, bought under another customer, or over an hour ago). */
  alreadyOwned: boolean;
}

export interface Decision {
  ops: Op[];
  kept: { rowId: string; why: KeptWhy }[];
  found: Found[];
}

const HOUR = 60 * 60 * 1000;

/** The product as the store names it, else RevenueCat's id. */
const productOf = (item: RcItem) => item.productStoreId ?? item.productRcId;

/** The row of [rows] that stays when several are one purchase. */
function keeper(rows: Row[], trueOriginal: string | undefined, rcId: string): Row {
  return rows.find((r) => trueOriginal !== undefined && r.originalTransactionId === trueOriginal)
    ?? rows.find((r) => r.rcId === rcId)
    ?? [...rows].sort((a, b) => (a.createdAt < b.createdAt ? -1 : a.createdAt > b.createdAt ? 1 : 0))[0];
}

/** Whether [row] is in step with [item] (nothing to write). */
function inStep(row: Row, item: RcItem, me: string): boolean {
  return row.userId === me
    && row.active === item.givesAccess
    && row.rcId === item.rcId
    && row.latestTransactionId === item.storeId
    && row.ownership === item.ownership
    && row.expiresAt === (item.endsAt?.getTime() ?? null);
}

/** What to do for [f.me], from what was read. Pure. */
export function decide(f: Facts): Decision {
  const ops: Op[] = [];
  const kept: Decision['kept'] = [];
  const found: Found[] = [];
  const used = new Set<string>();

  const matches = (r: Row, rcId: string, storeIds: (string | undefined)[]) =>
    r.rcId === rcId || storeIds.some((s) => s !== undefined && (r.latestTransactionId === s || r.originalTransactionId === s));

  /** The rows of one purchase, made one: merges for the others, and the row that stays. */
  const oneRow = (rcId: string, storeIds: (string | undefined)[]): Row | null => {
    const mine = f.rows.filter((r) => !used.has(r.id) && matches(r, rcId, storeIds));
    if (mine.length === 0) return null;
    const keep = keeper(mine, f.originals.get(rcId), rcId);
    for (const r of mine) {
      used.add(r.id);
      if (r.id !== keep.id) ops.push({ op: 'merge', keep, drop: r, rcId });
    }
    return keep;
  };

  const ownerOf = (customerId: string) => (f.owners.has(customerId) ? f.owners.get(customerId)! : null);

  // What RevenueCat gives the account.
  for (const item of f.held) {
    const before = f.rows.filter((r) => !used.has(r.id) && matches(r, item.rcId, [item.storeId, f.originals.get(item.rcId)]));
    const row = oneRow(item.rcId, [item.storeId, f.originals.get(item.rcId)]);
    if (!item.givesAccess) {
      if (row !== null && row.userId === f.me && row.active) ops.push({ op: 'end', row, item, refunded: item.status === 'refunded' });
      else if (row !== null && row.rcId === null) ops.push({ op: 'learn', row, item });
      continue;
    }
    let cameFrom: Found['cameFrom'];
    if (row === null) {
      cameFrom = 'none';
      ops.push({
        op: 'create', item,
        original: f.originals.get(item.rcId) ?? item.storeId,
        product: productOf(item),
        boughtBy: ownerOf(item.originalCustomerId),
      });
    } else {
      const here = before.find((r) => r.userId === f.me);
      const holder = here !== undefined ? f.me : row.userId;
      cameFrom = holder === f.me ? 'here' : (f.kinds.get(holder) ?? 'attached');
      // Moved here a moment ago (the TRANSFER webhook comes before a
      // restore's verify): it still says where it was (case 34).
      const previous = here?.previousUserId ?? null;
      if (cameFrom === 'here' && previous !== null && previous !== f.me && f.kinds.has(previous)
          && here!.heldSince !== null && f.now.getTime() - here!.heldSince < HOUR) {
        cameFrom = f.kinds.get(previous)!;
      }
      if (!inStep(row, item, f.me) || before.length > 1) ops.push({ op: 'take', row, item });
    }
    const boughtElsewhere = ownerOf(item.originalCustomerId) !== f.me;
    const old = item.startedAt !== null && f.now.getTime() - item.startedAt.getTime() > HOUR;
    found.push({
      rcId: item.rcId,
      store: item.store,
      product: productOf(item),
      cameFrom,
      alreadyOwned: cameFrom === 'invisible' || cameFrom === 'attached' || boughtElsewhere || old,
    });
  }

  // The account's open rows RevenueCat does not give it.
  for (const r of f.rows) {
    if (used.has(r.id) || r.userId !== f.me || !r.active) continue;
    const answer = f.lookups.get(r.id);
    if (answer === undefined || !answer.ok) {
      used.add(r.id);
      kept.push({ rowId: r.id, why: 'no_answer' });
      continue;
    }
    if (answer.found === null) {
      used.add(r.id);
      kept.push({ rowId: r.id, why: 'not_found' });
      continue;
    }
    const item = answer.found;
    const row = oneRow(item.rcId, [r.latestTransactionId ?? undefined, r.originalTransactionId, item.storeId]) ?? r;
    used.add(r.id);
    if (!item.givesAccess) {
      ops.push({ op: 'end', row, item, refunded: item.status === 'refunded' });
      continue;
    }
    const holder = ownerOf(item.customerId);
    if (holder !== null && holder !== f.me) {
      ops.push({ op: 'move', row, to: holder, item });
      continue;
    }
    kept.push({ rowId: r.id, why: holder === f.me ? 'here' : 'holder_not_ours' });
    if (row.rcId !== item.rcId || ops.some((o) => o.op === 'merge' && o.keep.id === row.id)) ops.push({ op: 'learn', row, item });
  }

  return { ops, kept, found };
}

export interface Double {
  store: string;
  product: string;
  /** Where its buyer cancels it. */
  cancelUrl: string;
}

const STORE_SUBSCRIPTIONS: Record<string, string> = {
  apple: 'https://apps.apple.com/account/subscriptions',
  google: 'https://play.google.com/store/account/subscriptions',
};

/**
 * Case 26: the purchase that is one too many on an account, or null. A
 * subscription next to a lifetime; between two subscriptions, the one that
 * renews first. A lifetime too many cannot be cancelled: nothing is said.
 * A subscription that no longer renews, and a family member's share, are
 * not counted.
 */
export function doubleOf(items: RcItem[]): Double | null {
  const counted = items.filter((i) => i.givesAccess && i.ownership !== 'family_shared');
  const lifetimes = counted.filter((i) => i.kind === 'purchase');
  const renewing = counted.filter((i) => i.kind === 'subscription' && i.renews)
    .sort((a, b) => (a.endsAt?.getTime() ?? Infinity) - (b.endsAt?.getTime() ?? Infinity));
  if (renewing.length === 0 || lifetimes.length + renewing.length < 2) return null;
  const extra = renewing[0];
  return {
    store: extra.store,
    product: productOf(extra),
    cancelUrl: extra.managementUrl ?? STORE_SUBSCRIPTIONS[extra.store] ?? STORE_SUBSCRIPTIONS.apple,
  };
}

// ---------------------------------------------------------------------------
// The database.
// ---------------------------------------------------------------------------

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** The accounts among [ids] that are invisible: no address, no password, no Apple or Google. */
export async function invisibleAmong(ex: Executor, ids: string[]): Promise<Set<string>> {
  if (ids.length === 0) return new Set();
  const rows = await ex.select({ id: users.id }).from(users).where(and(
    inArray(users.id, ids),
    isNull(users.email),
    isNull(users.passwordHash),
    sql`not exists (select 1 from oauth_accounts o where o.user_id = ${users.id})`,
  ));
  return new Set(rows.map((r) => r.id));
}

/**
 * Puts the purchase of row [row] on [userId], and remembers [userId] as one
 * of the invisible accounts that carried it. The one place that sets who
 * holds a purchase: the webhook, a transfer, the reconciliation and a join
 * all come through here.
 */
export async function holdPurchase(
  tx: Executor,
  row: { id: string; originalTransactionId: string; rcId: string | null },
  userId: string,
  by: 'webhook' | 'reconcile' | 'join',
): Promise<void> {
  // Who held it before, and since when this account does (case 34, minor 4).
  await tx.execute(sql`
    update ${subscriptions} set
      previous_user_id = case when user_id <> ${userId}::uuid then user_id else previous_user_id end,
      held_since = case when user_id <> ${userId}::uuid then now() else coalesce(held_since, now()) end,
      user_id = ${userId}::uuid,
      changed_by = ${by},
      updated_at = now()
    where id = ${row.id}`);
  if ((await invisibleAmong(tx, [userId])).size === 0) return;
  await tx.insert(purchaseCarriers)
    .values({ userId, originalTransactionId: row.originalTransactionId, subscriptionId: row.id, rcId: row.rcId })
    .onConflictDoUpdate({
      target: [purchaseCarriers.userId, purchaseCarriers.originalTransactionId],
      set: { subscriptionId: row.id, rcId: sql`coalesce(excluded.rc_id, ${purchaseCarriers.rcId})` },
    });
}

/** Carriers of a purchase whose row had gone are linked to its row again. */
export async function relinkCarriers(tx: Executor, row: { id: string; originalTransactionId: string; rcId: string | null }): Promise<void> {
  await tx.update(purchaseCarriers).set({ subscriptionId: row.id }).where(and(
    isNull(purchaseCarriers.subscriptionId),
    row.rcId === null
      ? eq(purchaseCarriers.originalTransactionId, row.originalTransactionId)
      : or(eq(purchaseCarriers.originalTransactionId, row.originalTransactionId), eq(purchaseCarriers.rcId, row.rcId)),
  ));
}

/** Why an account loses Premium: what its notice says (case 43, 44, 47). */
export type Loss =
  | { kind: 'premium_moved'; data: { to: 'invisible' | 'attached'; store: string; canTakeBack: boolean } }
  | { kind: 'premium_ended'; data: { at: string; refunded: boolean } };

/** What the account's phones are told once committed: sync (with the notice's number), and Premium. */
export type Announce = { userId: string; rev?: number; premium: boolean };

/**
 * Premium before and after a transaction's changes (case 49, and the
 * notices of 43, 44, 47). Start it under the lock, before the changes; say
 * each open row an account lost (`lose`); `finish` writes a notice, with a
 * number of the account's counter, for each account that lost one and has
 * no Premium left — once per account — and lists what to announce: the
 * accounts whose Premium changed or that got a notice. A row that ran out
 * before its EXPIRATION arrived still counts as lost then: « Votre Premium
 * a pris fin le … » is said when the store says so.
 */
export class PremiumWatch {
  private losses = new Map<string, Loss>();

  private constructor(private readonly before: Map<string, boolean>) {}

  static async start(ex: Executor, ids: string[]): Promise<PremiumWatch> {
    const before = new Map<string, boolean>();
    for (const id of new Set(ids)) before.set(id, (await entitlingSubscription(id, ex)) !== undefined);
    return new PremiumWatch(before);
  }

  /** [userId] lost an open row, for [why]; the first reason of an account is the one said. */
  lose(userId: string, why: Loss): void {
    if (!this.losses.has(userId)) this.losses.set(userId, why);
    if (!this.before.has(userId)) this.before.set(userId, true);
  }

  async finish(ex: Executor): Promise<{ announce: Announce[]; transitions: { userId: string; before: boolean; after: boolean }[] }> {
    const announce: Announce[] = [];
    const transitions: { userId: string; before: boolean; after: boolean }[] = [];
    for (const [userId, was] of this.before) {
      const [exists] = await ex.select({ id: users.id }).from(users).where(eq(users.id, userId));
      if (!exists) continue;
      const now = (await entitlingSubscription(userId, ex)) !== undefined;
      if (was !== now) transitions.push({ userId, before: was, after: now });
      const loss = this.losses.get(userId);
      if (loss !== undefined && !now) {
        const rev = await nextRev(ex as Tx, userId);
        await ex.insert(accountNotices).values({ userId, rev, kind: loss.kind, count: 0, data: loss.data });
        announce.push({ userId, rev, premium: false });
      } else if (was !== now) {
        announce.push({ userId, premium: now });
      }
    }
    return { announce, transitions };
  }
}

/** Tells the phones of each account, once the transaction is committed (case 49). */
export function announcePremium(list: Announce[]): void {
  for (const a of list) {
    notifySync(a.userId, a.rev);
    broadcast(a.userId, 'premium', { premium: a.premium });
  }
}

const rowColumns = {
  id: subscriptions.id,
  userId: subscriptions.userId,
  rcId: subscriptions.rcId,
  originalTransactionId: subscriptions.originalTransactionId,
  latestTransactionId: subscriptions.latestTransactionId,
  store: subscriptions.store,
  active: subscriptions.active,
  expiresAt: subscriptions.expiresAt,
  ownership: subscriptions.ownership,
  boughtBy: subscriptions.boughtBy,
  boughtSessionId: subscriptions.boughtSessionId,
  previousUserId: subscriptions.previousUserId,
  heldSince: subscriptions.heldSince,
  version: sql<string>`${subscriptions.updatedAt}::text`,
  createdAt: sql<string>`${subscriptions.createdAt}::text`,
};

type DbRow = { [K in keyof typeof rowColumns]: unknown };
const toRow = (r: DbRow): Row => ({
  ...(r as Omit<Row, 'expiresAt' | 'heldSince'>),
  expiresAt: r.expiresAt instanceof Date ? r.expiresAt.getTime() : null,
  heldSince: r.heldSince instanceof Date ? r.heldSince.getTime() : null,
});

async function rowsWhere(ex: Executor, cond: ReturnType<typeof or>): Promise<Row[]> {
  return (await ex.select(rowColumns).from(subscriptions).where(cond)).map(toRow);
}

/** RevenueCat customer ids → the account of ours each stands for now, or null. */
async function ownersOf(ex: Executor, customerIds: string[]): Promise<Map<string, string | null>> {
  const owners = new Map<string, string | null>(customerIds.map((id) => [id, null]));
  const ids = [...new Set(customerIds.filter((id) => UUID.test(id)).map((id) => id.toLowerCase()))];
  if (ids.length === 0) return owners;
  const absorbed = new Map((await ex.select({ userId: deletedAccounts.userId, into: deletedAccounts.mergedInto }).from(deletedAccounts)
    .where(inArray(deletedAccounts.userId, ids))).filter((r) => r.into !== null).map((r) => [r.userId, r.into!]));
  const resolved = ids.map((id) => absorbed.get(id) ?? id);
  const existing = new Set((await ex.select({ id: users.id }).from(users).where(inArray(users.id, resolved))).map((r) => r.id));
  for (const id of customerIds) {
    if (!UUID.test(id)) continue;
    const lower = id.toLowerCase();
    const to = absorbed.get(lower) ?? lower;
    owners.set(id, existing.has(to) ? to : null);
  }
  return owners;
}

async function kindsOf(ex: Executor, ids: string[]): Promise<Map<string, 'invisible' | 'attached'>> {
  const unique = [...new Set(ids)];
  const invisible = await invisibleAmong(ex, unique);
  return new Map(unique.map((id) => [id, invisible.has(id) ? 'invisible' : 'attached']));
}

/** Everything `decide` needs, RevenueCat asked first. Null when RevenueCat did not answer for the account. */
async function gather(me: string, signal: AbortSignal): Promise<Facts | null> {
  const api = rc();
  const held = await api.holdings(me, signal);
  if (!held.ok) return null;
  const items = held.items;

  const byIds = (rcIds: string[], storeIds: string[]) => (rcIds.length === 0 && storeIds.length === 0 ? [] : rowsWhere(db, or(
    rcIds.length > 0 ? inArray(subscriptions.rcId, rcIds) : undefined,
    storeIds.length > 0 ? inArray(subscriptions.latestTransactionId, storeIds) : undefined,
    storeIds.length > 0 ? inArray(subscriptions.originalTransactionId, storeIds) : undefined,
  )));
  const rows = new Map<string, Row>();
  const add = (list: Row[]) => list.forEach((r) => rows.set(r.id, r));
  add(await byIds(items.map((i) => i.rcId), items.map((i) => i.storeId)));
  add(await rowsWhere(db, and(eq(subscriptions.userId, me), eq(subscriptions.active, true))));

  const originals = new Map<string, string>();
  /** A subscription's first transaction: how a row of the webhook is found, and which of two rows stays. */
  const learnOriginal = async (item: RcItem) => {
    if (item.kind !== 'subscription' || originals.has(item.rcId)) return;
    const h = await api.history(item.rcId, signal);
    if (!h.ok) return;
    if (h.original !== null) originals.set(item.rcId, h.original);
    if (item.productStoreId === null && h.productStoreId !== null) item.productStoreId = h.productStoreId;
  };
  const matching = (item: RcItem) => [...rows.values()].filter((r) => r.rcId === item.rcId
    || r.latestTransactionId === item.storeId || r.originalTransactionId === item.storeId);
  for (const item of items) {
    if (matching(item).length !== 1) await learnOriginal(item);
  }
  if (originals.size > 0) add(await byIds([], [...originals.values()]));

  // The account's open rows RevenueCat does not give it: who holds them.
  const lookups = new Map<string, RcLookup>();
  const given = (r: Row) => items.some((i) => r.rcId === i.rcId || r.latestTransactionId === i.storeId
    || r.originalTransactionId === i.storeId || r.originalTransactionId === originals.get(i.rcId));
  for (const r of [...rows.values()]) {
    if (r.userId !== me || !r.active || given(r)) continue;
    const answer = await api.lookup([r.latestTransactionId, r.originalTransactionId], signal);
    lookups.set(r.id, answer);
    if (answer.ok && answer.found !== null) {
      const twins = await byIds([answer.found.rcId], [answer.found.storeId]);
      add(twins);
      if (twins.some((t) => t.id !== r.id)) await learnOriginal(answer.found);
    }
  }
  if (originals.size > 0) add(await byIds([], [...originals.values()]));

  const customers = [
    ...items.flatMap((i) => [i.customerId, i.originalCustomerId]),
    ...[...lookups.values()].flatMap((l) => (l.ok && l.found !== null ? [l.found.customerId, l.found.originalCustomerId] : [])),
    me,
  ];
  const owners = await ownersOf(db, customers);
  // The accounts that held a row before, when they still exist (case 34, minor 4).
  const previous = [...new Set([...rows.values()].map((r) => r.previousUserId).filter((v): v is string => v !== null))];
  const stillThere = previous.length === 0 ? [] : (await db.select({ id: users.id }).from(users).where(inArray(users.id, previous))).map((u) => u.id);
  const kinds = await kindsOf(db, [...[...rows.values()].map((r) => r.userId), ...[...owners.values()].filter((v): v is string => v !== null), ...stillThere]);
  return { me, held: items, originals, rows: [...rows.values()], lookups, owners, kinds, now: new Date() };
}

/** A row was changed by someone else between the read and the lock. */
class Changed extends Error {
  constructor() {
    super('purchase row changed meanwhile');
  }
}

export type ReconcilePath = 'purchase' | 'restore' | 'arrival' | 'webhook' | 'join' | 'take_back';

export interface ReconcileResult {
  /** False when RevenueCat did not answer for the account: nothing changed. */
  checked: boolean;
  premium: boolean;
  found: Found[];
  ended: { rcId: string | null; refunded: boolean }[];
  double: Double | null;
  /** Premium switched on or off by this reconciliation, per account. */
  transitions: { userId: string; before: boolean; after: boolean }[];
  /** Rows of the account kept because RevenueCat could not find them or did not answer. */
  unresolved: string[];
  /** Already told to the phones (after the commit). */
  announce: Announce[];
}

const NOT_CHECKED: ReconcileResult = { checked: false, premium: false, found: [], ended: [], double: null, transitions: [], unresolved: [], announce: [] };

/** The rows [ops] write, once each. */
function rowsOf(ops: Op[]): Row[] {
  const rows = new Map<string, Row>();
  for (const o of ops) {
    if (o.op === 'merge') {
      rows.set(o.keep.id, o.keep);
      rows.set(o.drop.id, o.drop);
    } else if (o.op !== 'create') {
      rows.set(o.row.id, o.row);
    }
  }
  return [...rows.values()];
}

/**
 * When a purchase RevenueCat says gives no access any more ended: its end
 * when that is past (a subscription that lapsed weeks ago), else now (a
 * refund, or no date) — review of lot 4, minor 5.
 */
function endOf(item: RcItem): Date {
  const now = new Date();
  return item.endsAt !== null && item.endsAt < now ? item.endsAt : now;
}

/** The state of [item] written on a row. */
const stateOf = (item: RcItem) => ({
  active: item.givesAccess,
  expiresAt: item.endsAt,
  latestTransactionId: item.storeId,
  rcId: item.rcId,
  ownership: item.ownership,
  ...(item.productStoreId !== null ? { productId: item.productStoreId } : {}),
  endedAt: item.givesAccess ? null : endOf(item),
  changedBy: 'reconcile',
  updatedAt: new Date(),
});

/**
 * Two rows of one purchase made one: [dropId]'s carriers and buyer go to
 * [keepId], which takes the state of the row updated last, and [dropId] goes.
 */
export async function mergeRows(tx: Tx, keepId: string, dropId: string, rcId: string): Promise<void> {
  const [keep] = await tx.select().from(subscriptions).where(eq(subscriptions.id, keepId));
  const [drop] = await tx.select().from(subscriptions).where(eq(subscriptions.id, dropId));
  if (!keep || !drop) return;
  // The row updated last says the purchase's present state.
  const [latest] = await tx.select({ id: subscriptions.id }).from(subscriptions)
    .where(inArray(subscriptions.id, [keep.id, drop.id])).orderBy(sql`${subscriptions.updatedAt} desc`).limit(1);
  const now = latest.id === drop.id ? drop : keep;
  await tx.execute(sql`
    insert into ${purchaseCarriers} (user_id, original_transaction_id, subscription_id, rc_id, since)
    select user_id, ${keep.originalTransactionId}, ${keep.id}, ${rcId}, since from ${purchaseCarriers} where subscription_id = ${drop.id}
    on conflict do nothing`);
  await tx.delete(purchaseCarriers).where(eq(purchaseCarriers.subscriptionId, drop.id));
  await tx.delete(subscriptions).where(eq(subscriptions.id, drop.id));
  await tx.update(subscriptions).set({
    rcId: rcId,
    active: now.active,
    expiresAt: now.expiresAt,
    productId: now.productId,
    store: now.store,
    latestTransactionId: now.latestTransactionId ?? keep.latestTransactionId ?? drop.latestTransactionId,
    ownership: now.ownership,
    endedAt: now.endedAt,
    boughtBy: keep.boughtBy ?? drop.boughtBy,
    boughtSessionId: keep.boughtSessionId ?? drop.boughtSessionId,
    changedBy: 'reconcile',
    updatedAt: new Date(),
  }).where(eq(subscriptions.id, keep.id));
  await holdPurchase(tx, { id: keep.id, originalTransactionId: keep.originalTransactionId, rcId: rcId }, now.userId, 'reconcile');
}

async function applyOp(tx: Tx, o: Op, me: string, path: ReconcilePath, sessionId: string | null): Promise<void> {
  switch (o.op) {
    case 'merge':
      await mergeRows(tx, o.keep.id, o.drop.id, o.rcId);
      return;
    case 'create': {
      const [made] = await tx.insert(subscriptions).values({
        userId: me,
        store: o.item.store,
        productId: o.product,
        originalTransactionId: o.original,
        ...stateOf(o.item),
        boughtBy: o.boughtBy,
        boughtSessionId: path === 'purchase' && o.boughtBy === me ? sessionId : null,
      }).onConflictDoNothing().returning({ id: subscriptions.id });
      if (!made) throw new Changed(); // made meanwhile, by the webhook or another reconciliation
      const row = { id: made.id, originalTransactionId: o.original, rcId: o.item.rcId };
      await relinkCarriers(tx, row);
      await holdPurchase(tx, row, me, 'reconcile');
      return;
    }
    case 'take': {
      await tx.update(subscriptions).set({
        ...stateOf(o.item),
        ...(path === 'purchase' && sessionId !== null && o.row.boughtBy === me && o.row.boughtSessionId === null ? { boughtSessionId: sessionId } : {}),
      }).where(eq(subscriptions.id, o.row.id));
      await holdPurchase(tx, { id: o.row.id, originalTransactionId: o.row.originalTransactionId, rcId: o.item.rcId }, me, 'reconcile');
      return;
    }
    case 'move':
      await tx.update(subscriptions).set(stateOf(o.item)).where(eq(subscriptions.id, o.row.id));
      await holdPurchase(tx, { id: o.row.id, originalTransactionId: o.row.originalTransactionId, rcId: o.item.rcId }, o.to, 'reconcile');
      return;
    case 'end':
      await tx.update(subscriptions).set({
        active: false, endedAt: endOf(o.item), rcId: o.item.rcId, latestTransactionId: o.item.storeId, changedBy: 'reconcile', updatedAt: new Date(),
      }).where(eq(subscriptions.id, o.row.id));
      return;
    case 'learn':
      await tx.update(subscriptions).set({ rcId: o.item.rcId, latestTransactionId: o.item.storeId, changedBy: 'reconcile', updatedAt: new Date() })
        .where(eq(subscriptions.id, o.row.id));
      return;
    default: {
      const unhandled: never = o;
      throw new Error(`Unhandled purchase op: ${JSON.stringify(unhandled)}`);
    }
  }
}

/**
 * Applies [d] for [me] in one transaction. [lastPass]: a row changed since it
 * was read is left (its ops skipped) instead of starting over.
 */
async function apply(me: string, f: Facts, d: Decision, path: ReconcilePath, sessionId: string | null, lastPass: boolean): Promise<ReconcileResult | null> {
  return db.transaction(async (tx) => {
    const destinations = d.ops.flatMap((o) => (o.op === 'move' ? [o.to] : []));
    const touched = [...new Set([me, ...rowsOf(d.ops).map((r) => r.userId), ...destinations])];
    const locked = await lockAccounts(tx, touched);
    if (!locked.some((u) => u.id === me)) return null; // the account is gone
    const present = new Set(locked.map((u) => u.id));

    // Each row as it was read, else it changed: one more pass, then left.
    const changed = new Set<string>();
    for (const r of rowsOf(d.ops)) {
      const [same] = await tx.select({ id: subscriptions.id }).from(subscriptions)
        .where(and(eq(subscriptions.id, r.id), eq(subscriptions.userId, r.userId), sql`${subscriptions.updatedAt} = ${r.version}::timestamptz`))
        .for('update');
      if (!same) changed.add(r.id);
    }
    if (changed.size > 0 && !lastPass) throw new Changed();
    const ops = d.ops.filter((o) => (o.op === 'create' || rowsOf([o]).every((r) => !changed.has(r.id)))
      && (o.op !== 'move' || present.has(o.to)));

    const watch = await PremiumWatch.start(tx, touched.filter((id) => present.has(id)));
    const kindOf = (id: string) => f.kinds.get(id) ?? 'attached';
    /** The open row an op takes from an account, said to it once committed (cases 43, 44, 47). */
    const noteLoss = (o: Op) => {
      if (o.op === 'take' && o.row.userId !== me && o.row.active) {
        watch.lose(o.row.userId, { kind: 'premium_moved', data: { to: kindOf(me), store: o.row.store, canTakeBack: kindOf(o.row.userId) === 'attached' && o.row.boughtBy === o.row.userId } });
      } else if (o.op === 'move' && o.row.active) {
        watch.lose(me, { kind: 'premium_moved', data: { to: kindOf(o.to), store: o.row.store, canTakeBack: kindOf(me) === 'attached' && o.row.boughtBy === me } });
      } else if (o.op === 'end' && o.row.active) {
        watch.lose(o.row.userId, { kind: 'premium_ended', data: { at: endOf(o.item).toISOString(), refunded: o.refunded } });
      }
    };
    for (const o of ops) {
      if (!lastPass) {
        await applyOp(tx, o, me, path, sessionId);
        noteLoss(o);
        continue;
      }
      // Last pass: an op that meets a change made meanwhile is left.
      try {
        await tx.transaction(async (sp) => applyOp(sp as Tx, o, me, path, sessionId));
        noteLoss(o);
      } catch (err) {
        if (!(err instanceof Changed) && !refusesTheRow(err) && !isUniqueViolation(err)) throw err;
        console.warn(`Purchase reconcile: op ${o.op} left after a change meanwhile`);
      }
    }
    const { announce, transitions } = await watch.finish(tx);

    const unresolved = d.kept.filter((k) => k.why === 'not_found' || k.why === 'no_answer').length;
    if (unresolved > 0) {
      for (const k of d.kept) if (k.why === 'not_found' || k.why === 'no_answer') console.warn(`Purchase reconcile: row ${k.rowId} kept (${k.why})`);
      await countAccount(tx, 'purchase.kept_unresolved', new Date(), unresolved);
    }

    return {
      checked: true,
      premium: (await entitlingSubscription(me, tx)) !== undefined,
      found: d.found,
      ended: ops.flatMap((o) => (o.op === 'end' && o.row.userId === me ? [{ rcId: o.item.rcId, refunded: o.refunded }] : [])),
      double: doubleOf(f.held),
      transitions,
      announce,
      unresolved: d.kept.filter((k) => k.why === 'not_found' || k.why === 'no_answer').map((k) => k.rowId),
    };
  });
}

function isUniqueViolation(err: unknown): boolean {
  const code = (err as { code?: unknown; cause?: { code?: unknown } })?.code ?? (err as { cause?: { code?: unknown } })?.cause?.code;
  return code === '23505';
}

/**
 * Puts the purchases of [userId] in step with RevenueCat (see the top of
 * this file). Nothing changes when RevenueCat does not answer
 * (`checked: false`). A whole reconciliation is capped near 10 seconds.
 */
export async function reconcile(
  userId: string,
  { path, sessionId = null, signal }: { path: ReconcilePath; sessionId?: string | null; signal?: AbortSignal },
): Promise<ReconcileResult> {
  const deadline = signal ? AbortSignal.any([signal, AbortSignal.timeout(10_000)]) : AbortSignal.timeout(10_000);
  for (let pass = 0; pass < 2; pass++) {
    const f = await gather(userId, deadline);
    if (f === null) return NOT_CHECKED;
    try {
      const result = await apply(userId, f, decide(f), path, sessionId, pass === 1);
      if (result === null) return NOT_CHECKED;
      announcePremium(result.announce);
      return result;
    } catch (err) {
      if (err instanceof Changed || (pass === 0 && isUniqueViolation(err))) continue;
      throw err;
    }
  }
  return NOT_CHECKED;
}

/**
 * After a webhook event (best effort): RevenueCat's id of the purchase of
 * [original], learnt by its store ids. A second row already holding that id
 * is the same purchase: the two are made one, and the row of [original]
 * stays — the event's original id is the true one.
 */
export async function learnRcId(original: string, latest: string | null, { dryRun = false } = {}): Promise<'known' | 'learnt' | 'merged' | 'not_found' | 'no_answer'> {
  const [known] = await db.select({ rcId: subscriptions.rcId }).from(subscriptions).where(eq(subscriptions.originalTransactionId, original));
  if (!known || known.rcId !== null) return 'known';
  const answer = await rc().lookup([latest, original], AbortSignal.timeout(10_000));
  if (!answer.ok) return 'no_answer';
  if (answer.found === null) return 'not_found';
  if (dryRun) return 'learnt';
  const rcId = answer.found.rcId;
  return db.transaction(async (tx) => {
    const holders = await tx.select({ userId: subscriptions.userId }).from(subscriptions)
      .where(or(eq(subscriptions.originalTransactionId, original), eq(subscriptions.rcId, rcId)));
    await lockAccounts(tx, [...new Set(holders.map((h) => h.userId))]);
    const [row] = await tx.select({ id: subscriptions.id, rcId: subscriptions.rcId }).from(subscriptions)
      .where(eq(subscriptions.originalTransactionId, original)).for('update');
    if (!row || row.rcId !== null) return 'known';
    const [twin] = await tx.select({ id: subscriptions.id }).from(subscriptions)
      .where(and(eq(subscriptions.rcId, rcId), sql`${subscriptions.id} <> ${row.id}`)).for('update');
    if (twin) {
      await mergeRows(tx, row.id, twin.id, rcId);
      return 'merged';
    }
    await tx.update(subscriptions).set({ rcId }).where(eq(subscriptions.id, row.id));
    return 'learnt';
  });
}

/**
 * The account [userId] gets an identity (attached, case 14): it carries
 * nothing for anyone any more — its trackers open only through it now
 * (principle 7) — and a purchase it bought stays its own only when the
 * identity was set from the session that reported the purchase (case 44:
 * a phone opened by the key proves nothing about who paid).
 */
export async function onIdentity(tx: Tx, userId: string, sessionId: string | null): Promise<void> {
  await tx.delete(purchaseCarriers).where(eq(purchaseCarriers.userId, userId));
  await originAttached(tx, userId); // its trackers open only through it now (case 39)
  await tx.update(subscriptions).set({ boughtBy: null })
    .where(and(eq(subscriptions.boughtBy, userId), sql`${subscriptions.boughtSessionId} is distinct from ${sessionId}::uuid`));
}

/**
 * After a join is committed: RevenueCat moves the absorbed account's
 * purchases too (case 25). Whether they followed: false only when the
 * absorbed account carried one and RevenueCat did not move it — the app
 * then syncs its purchases under the account it arrives on. Until then the
 * trace of the join keeps the purchase where it is (`merged_into`).
 */
export async function followPurchases(from: string, into: string, carried: boolean): Promise<boolean> {
  const moved = await rc().transfer(from, into);
  if (!moved.ok) console.warn(`RevenueCat transfer after a join failed (${moved.reason})`);
  return moved.ok || !carried;
}

/** What a « Reprendre mon Premium » transfer may take: refused, or the apps it is restricted to (none: everything). */
export type TakeBackPlan = { refuse: true } | { refuse: false; appIds?: string[] };

const STORES = new Set(['apple', 'google']);

/**
 * Whether RevenueCat may move [item] back, and how, so that the account
 * holding it loses nothing of its own (plan, point 7; review of 8249de3).
 * The transfer is restricted to the purchase's app (its product's, else the
 * store's single app) and refused when [held] has anything else that could
 * be in that app — premium or not, its app unknown and its store the same or
 * unknown. Without an app (a key that may not read them, a store with two
 * apps) a transfer moves everything: it is asked only when the holder has
 * nothing else at all. RevenueCat silent on the apps refuses: a failure of
 * the moment never widens a transfer. A copy shared by Family Sharing is
 * never moved.
 */
export function takeBackPlan(item: RcItem, held: readonly RcHeld[], apps: RcApps): TakeBackPlan {
  if (item.ownership !== 'purchased') return { refuse: true };
  if (!apps.ok && apps.reason !== 'forbidden' && apps.reason !== 'off') return { refuse: true };
  const others = held.filter((h) => h.rcId !== item.rcId);
  const appId = item.appId ?? (apps.ok ? apps.byStore.get(item.store) : undefined);
  if (appId === undefined) return others.length > 0 ? { refuse: true } : { refuse: false };
  const elsewhere = (h: RcHeld) => (h.appId !== null ? h.appId !== appId : STORES.has(h.store) && h.store !== item.store);
  return others.some((h) => !elsewhere(h)) ? { refuse: true } : { refuse: false, appIds: [appId] };
}

let unrestrictedSaid = false;

/**
 * « Reprendre mon Premium » (case 44): RevenueCat moves the purchase of
 * [row] back to [me] from whoever holds it ([takeBackPlan] says how), then
 * [me] is reconciled (no offer: this proves nothing to the store). Taken
 * back only once RevenueCat shows it on [me]: a transfer that moved nothing
 * is no success. `ok: false`: RevenueCat refused, did not answer, the holder
 * has more, or it did not move — the app says how to take it back by a
 * restore.
 */
export async function takeBackPremium(me: string, row: { latestTransactionId: string | null; originalTransactionId: string }): Promise<{ ok: true; premium: boolean } | { ok: false }> {
  const api = rc();
  const signal = AbortSignal.timeout(10_000);
  const storeIds = [row.latestTransactionId, row.originalTransactionId];
  const found = await api.lookup(storeIds, signal);
  if (!found.ok || found.found === null) return { ok: false };
  const item = found.found;
  if (item.customerId !== me) {
    const held = await api.everything(item.customerId, signal);
    if (!held.ok) return { ok: false };
    const plan = takeBackPlan(item, held.held, await api.apps(signal));
    if (plan.refuse) return { ok: false };
    if (plan.appIds === undefined && !unrestrictedSaid) {
      unrestrictedSaid = true;
      console.warn('take-back: transfer without an app restriction (the apps are unknown; the holder holds nothing else)');
    }
    const moved = await api.transfer(item.customerId, me, plan.appIds, signal);
    if (!moved.ok) return { ok: false };
    const after = await api.lookup(storeIds, signal);
    if (!after.ok || after.found?.customerId !== me) return { ok: false };
  }
  const result = await reconcile(me, { path: 'take_back' });
  await countAccount(db, 'account.taken_back');
  return { ok: true, premium: result.checked ? result.premium : (await entitlingSubscription(me)) !== undefined };
}

/** Case 35: the store of an open purchase [me] bought that another account holds now, or null. */
export async function boughtElsewhere(me: string): Promise<{ store: string } | null> {
  const [row] = await db.select({ store: subscriptions.store }).from(subscriptions)
    .where(and(eq(subscriptions.boughtBy, me), sql`${subscriptions.userId} <> ${me}`, eq(subscriptions.active, true)))
    .orderBy(sql`${subscriptions.updatedAt} desc`).limit(1);
  return row ?? null;
}

/**
 * The session that reported a purchase [me] bought (case 44), kept whatever
 * order things came in: the webhook may have put the row in step before the
 * phone's verify, so that no op ran (review of lot 4, I2). Only purchases
 * the store did not have before ([rcIds]: found, not `alreadyOwned`), bought
 * under [me], with no session yet.
 */
export async function rememberBuyerSession(me: string, sessionId: string, rcIds: string[]): Promise<void> {
  if (rcIds.length === 0) return;
  await db.update(subscriptions).set({ boughtSessionId: sessionId })
    .where(and(inArray(subscriptions.rcId, rcIds), eq(subscriptions.boughtBy, me), eq(subscriptions.userId, me), isNull(subscriptions.boughtSessionId)));
}

/**
 * An account deleted or erased is no buyer any more of a purchase another
 * account holds (review of lot 4, minor 9): its id goes with it.
 */
export async function forgetBuyer(tx: Tx, userId: string): Promise<void> {
  await tx.update(subscriptions).set({ boughtBy: null }).where(eq(subscriptions.boughtBy, userId));
}
