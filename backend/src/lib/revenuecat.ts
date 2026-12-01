import { createRcStub, type RcStub, type StubChange } from './revenuecatStub.js';

/**
 * The server's own questions to RevenueCat (chantier 9, lot 4): what a
 * customer holds, who holds a store transaction, moving a customer's
 * purchases to another, forgetting a customer. API v2, secret key, never
 * leaves the server.
 *
 * Every answer says whether RevenueCat answered. `{ok: false}` is "RevenueCat
 * said nothing we can act on": the key is refused (`forbidden`), RevenueCat
 * is down, slow (5 seconds a call) or rate-limiting (`unreachable`), it
 * refused a write (`refused`), or the server has no key (`off`). A caller
 * changes nothing on such an answer: no one loses Premium because
 * RevenueCat did not answer.
 *
 * What rc-probe.ts read from the real API (2026-11-30), on which this rests:
 * an unknown customer is a 404 `resource_missing` (here: holds nothing); a
 * search that finds nothing is a 200 with no items; the search by a store
 * transaction id finds a subscription by an earlier period's id too; items
 * carry their entitlements inline (`lookup_key`); the key reads customers,
 * transfers and deletes; since 2026-12-01 (Charles) it also reads products
 * (the store product id) and apps (a transfer restricted to one store's
 * app) — without that right both stay unknown and the callers do without.
 * Docs: https://www.revenuecat.com/docs/api-v2
 */

/** One subscription or one-time purchase that carries the `premium` entitlement. */
export interface RcItem {
  /** RevenueCat's own id of the subscription or purchase: the same for all its periods. */
  rcId: string;
  kind: 'subscription' | 'purchase';
  /** The customer (one of our account ids, or an anonymous id) that holds it now. */
  customerId: string;
  /** The customer it was bought under. */
  originalCustomerId: string;
  /** `apple`, `google`, or RevenueCat's own name for another store. */
  store: string;
  /** The store's id of its latest transaction (Apple transaction id, Google order id). */
  storeId: string;
  /** RevenueCat's product id (`prod…`). */
  productRcId: string;
  /** The store's product id (`premium_yearly`), when the key may read products. */
  productStoreId: string | null;
  /** The project's app its product belongs to (`app…`), when the key may read products. */
  appId: string | null;
  /** Premium now: a subscription RevenueCat says gives access, a purchase owned. */
  givesAccess: boolean;
  /** RevenueCat's status: `active`, `trialing`, `expired`, `in_grace_period`, … or `owned`, `refunded`. */
  status: string;
  /** When it was first bought (a subscription's start, a purchase's date). */
  startedAt: Date | null;
  /** When access ends; null for a one-time purchase. */
  endsAt: Date | null;
  /** A subscription that will renew. */
  renews: boolean;
  /** `purchased`, or `family_shared` for Apple's Family Sharing. */
  ownership: string;
  /** `production` or `sandbox` (Apple's reviewer buys in the sandbox). */
  environment: string;
  /** Where its buyer manages (cancels) a subscription. */
  managementUrl: string | null;
}

export type RcFailure = { ok: false; reason: 'off' | 'forbidden' | 'unreachable' | 'refused' };
export type RcHoldings = { ok: true; items: RcItem[] } | RcFailure;
export type RcLookup = { ok: true; found: RcItem | null } | RcFailure;
export type RcWrite = { ok: true } | RcFailure;
export type RcHistory = { ok: true; original: string | null; productStoreId: string | null } | RcFailure;
/** The project's app of each store (`apple`, `google`) that has a single one: what a transfer is restricted to. */
export type RcApps = { ok: true; byStore: ReadonlyMap<string, string> } | RcFailure;
/** Anything a customer has, premium or not: what a transfer may move. */
export interface RcHeld {
  /** RevenueCat's id; empty when it gives none. */
  rcId: string;
  store: string;
  /** The app of its product, when known. */
  appId: string | null;
}
export type RcEverything = { ok: true; held: RcHeld[] } | RcFailure;

export interface RevenueCat {
  /** What `customerId` holds that carries premium (given access or not). Unknown customer: nothing. */
  holdings(customerId: string, signal?: AbortSignal): Promise<RcHoldings>;
  /**
   * The subscription or purchase one of `storeIds` belongs to — tried in
   * their order, the latest transaction first — and who holds it now.
   */
  lookup(storeIds: readonly (string | null | undefined)[], signal?: AbortSignal): Promise<RcLookup>;
  /**
   * A subscription's transactions: the store id of its first one (the
   * original, which the webhook's events name) and the store product of its
   * latest. Nothing for a subscription RevenueCat does not know.
   */
  history(rcId: string, signal?: AbortSignal): Promise<RcHistory>;
  /** The project's app of each store (read once; the key needs « Project configuration: Read »). */
  apps(signal?: AbortSignal): Promise<RcApps>;
  /** Every subscription and purchase of a customer, premium or not (what a transfer would move). */
  everything(customerId: string, signal?: AbortSignal): Promise<RcEverything>;
  /** Moves `from`'s purchases to `to`; only those of `appIds` when given. */
  transfer(from: string, to: string, appIds?: readonly string[], signal?: AbortSignal): Promise<RcWrite>;
  /** Forgets a customer; one RevenueCat does not know is forgotten already. */
  deleteCustomer(customerId: string, signal?: AbortSignal): Promise<RcWrite>;
}

const ENTITLEMENT = 'premium';
/** `auto_renewal_status` values of a subscription that stops at the end of its period. */
const NOT_RENEWING = new Set(['will_not_renew', 'will_pause']);
const HOST = 'https://api.revenuecat.com';

/**
 * How the server talks to RevenueCat: `live` with a key, `off` without (the
 * webhook alone, as before lot 4), `stub` for the test suites
 * (`REVENUECAT_STUB=on`, lib/revenuecatStub.ts). The stub in production
 * would let anyone with the test route grant Premium: the server refuses
 * to start.
 */
export function revenueCatMode(o: { key: string; stub: boolean; nodeEnv: string | undefined }): 'live' | 'off' | 'stub' {
  if (o.stub) {
    if (o.nodeEnv === 'production') throw new Error('REVENUECAT_STUB is on in production: refusing to start');
    return 'stub';
  }
  return o.key ? 'live' : 'off';
}

/** Our name of a store, as `subscriptions.store` keeps it. */
function storeName(rcStore: unknown): string {
  if (rcStore === 'app_store' || rcStore === 'mac_app_store') return 'apple';
  if (rcStore === 'play_store') return 'google';
  return typeof rcStore === 'string' && rcStore !== '' ? rcStore : 'unknown';
}

const str = (v: unknown): string | null => (typeof v === 'string' && v !== '' ? v : null);
const ms = (v: unknown): number | null => (typeof v === 'number' && Number.isFinite(v) ? v : null);

/** Whether a v2 object's inline entitlements include premium. */
function carriesPremium(o: Record<string, unknown>): boolean {
  const items = (o.entitlements as { items?: unknown } | undefined)?.items;
  return Array.isArray(items) && items.some((e) => (e as { lookup_key?: unknown })?.lookup_key === ENTITLEMENT);
}

/** A v2 subscription or purchase, in our terms; null when it is not one or carries no premium. */
type Product = { storeIdentifier: string | null; appId: string | null };

function toItem(o: unknown, kind: RcItem['kind'], products: Map<string, Product>): RcItem | null {
  if (typeof o !== 'object' || o === null) return null;
  const r = o as Record<string, unknown>;
  const rcId = str(r.id);
  const storeId = str(kind === 'subscription' ? r.store_subscription_identifier : r.store_purchase_identifier);
  if (rcId === null || storeId === null || !carriesPremium(r)) return null;
  const productRcId = str(r.product_id) ?? '';
  const status = str(r.status) ?? 'unknown';
  // A period that ran out with access going on (a grace period) ends at
  // `ends_at`: the later of the two is when access ends.
  const ends = kind === 'subscription'
    ? [ms(r.current_period_ends_at), ms(r.ends_at)].filter((v): v is number => v !== null)
    : [];
  const customerId = str(r.customer_id) ?? '';
  return {
    rcId,
    kind,
    customerId,
    originalCustomerId: str(r.original_customer_id) ?? customerId,
    store: storeName(r.store),
    storeId,
    productRcId,
    productStoreId: products.get(productRcId)?.storeIdentifier ?? null,
    appId: products.get(productRcId)?.appId ?? null,
    givesAccess: kind === 'subscription' ? r.gives_access === true : status === 'owned',
    status,
    startedAt: (() => {
      const at = ms(kind === 'subscription' ? r.starts_at : r.purchased_at);
      return at === null ? null : new Date(at);
    })(),
    endsAt: ends.length === 0 ? null : new Date(Math.max(...ends)),
    renews: kind === 'subscription' && r.gives_access === true && !NOT_RENEWING.has(String(r.auto_renewal_status)),
    ownership: str(r.ownership) ?? 'purchased',
    environment: str(r.environment) ?? 'production',
    managementUrl: str(r.management_url),
  };
}

type Got = { ok: true; status: number; body: unknown } | RcFailure;

export function revenueCatClient(o: {
  key: string;
  projectId: string;
  fetch?: typeof fetch;
  /** Per call; a caller's own signal can cut it shorter. */
  timeoutMs?: number;
}): RevenueCat {
  const doFetch = o.fetch ?? fetch;
  const timeoutMs = o.timeoutMs ?? 5000;
  const base = `${HOST}/v2/projects/${encodeURIComponent(o.projectId)}`;
  /** Products learnt (store id, app), and whether the key may read products at all. */
  const products = new Map<string, Product>();
  let productsForbidden = false;

  async function call(method: string, url: string, signal: AbortSignal | undefined, body?: unknown): Promise<Got> {
    const timeout = AbortSignal.timeout(timeoutMs);
    try {
      const res = await doFetch(url, {
        method,
        headers: { Authorization: `Bearer ${o.key}`, ...(body === undefined ? {} : { 'Content-Type': 'application/json' }) },
        body: body === undefined ? undefined : JSON.stringify(body),
        signal: signal ? AbortSignal.any([timeout, signal]) : timeout,
      });
      const text = await res.text();
      if (res.status === 401 || res.status === 403) return { ok: false, reason: 'forbidden' };
      if (res.status === 429 || res.status >= 500) return { ok: false, reason: 'unreachable' };
      let parsed: unknown = null;
      if (text !== '') {
        try {
          parsed = JSON.parse(text);
        } catch {
          return { ok: false, reason: 'unreachable' }; // not RevenueCat's answer (a proxy page)
        }
      }
      if (res.ok && (typeof parsed !== 'object' || parsed === null)) return { ok: false, reason: 'unreachable' };
      return { ok: true, status: res.status, body: parsed };
    } catch {
      return { ok: false, reason: 'unreachable' }; // network, timeout, cut short by the caller
    }
  }

  /**
   * Every item of a list, its pages followed; null for a 404. A list cut
   * short (a later page missing, more pages than are read) is no answer:
   * a caller may decide on what is NOT in it (review of 8249de3, minor 3).
   */
  async function every(url: string, signal: AbortSignal | undefined): Promise<{ ok: true; items: unknown[] | null } | RcFailure> {
    const items: unknown[] = [];
    let next: string | null = url;
    for (let page = 0; next !== null; page++) {
      if (page === 50) return { ok: false, reason: 'unreachable' };
      const got = await call('GET', next, signal);
      if (!got.ok) return got;
      if (got.status === 404) return page === 0 ? { ok: true, items: null } : { ok: false, reason: 'unreachable' };
      if (got.status !== 200) return { ok: false, reason: 'unreachable' };
      const list = got.body as { items?: unknown; next_page?: unknown };
      if (!Array.isArray(list.items)) return { ok: false, reason: 'unreachable' };
      items.push(...list.items);
      const nextPage = str(list.next_page);
      next = nextPage === null ? null : nextPage.startsWith('http') ? nextPage : `${HOST}${nextPage}`;
    }
    return { ok: true, items };
  }

  /** Learns the store product ids of these RevenueCat products, when the key may. */
  async function learnProducts(raw: unknown[], signal: AbortSignal | undefined): Promise<void> {
    const ids = new Set(raw.map((r) => str((r as { product_id?: unknown })?.product_id)).filter((id): id is string => id !== null));
    for (const id of ids) {
      if (productsForbidden || products.has(id)) continue;
      const got = await call('GET', `${base}/products/${encodeURIComponent(id)}`, signal);
      if (!got.ok) {
        if (got.reason === 'forbidden') productsForbidden = true;
        continue; // the product stays unknown; nothing else depends on it
      }
      if (got.status !== 200) continue;
      const body = got.body as { store_identifier?: unknown; app_id?: unknown };
      products.set(id, { storeIdentifier: str(body.store_identifier), appId: str(body.app_id) });
    }
  }

  /** A customer's subscriptions and purchases as RevenueCat gives them, their products learnt. */
  async function lists(customerId: string, signal: AbortSignal | undefined): Promise<{ ok: true; subs: unknown[]; buys: unknown[] } | RcFailure> {
    const id = encodeURIComponent(customerId);
    const subs = await every(`${base}/customers/${id}/subscriptions?limit=100`, signal);
    if (!subs.ok) return subs;
    const buys = await every(`${base}/customers/${id}/purchases?limit=100`, signal);
    if (!buys.ok) return buys;
    await learnProducts([...(subs.items ?? []), ...(buys.items ?? [])], signal);
    return { ok: true, subs: subs.items ?? [], buys: buys.items ?? [] };
  }

  async function holdings(customerId: string, signal?: AbortSignal): Promise<RcHoldings> {
    const got = await lists(customerId, signal);
    if (!got.ok) return got;
    const items = [
      ...got.subs.map((s) => toItem(s, 'subscription', products)),
      ...got.buys.map((p) => toItem(p, 'purchase', products)),
    ].filter((i): i is RcItem => i !== null);
    return { ok: true, items };
  }

  async function everything(customerId: string, signal?: AbortSignal): Promise<RcEverything> {
    const got = await lists(customerId, signal);
    if (!got.ok) return got;
    const held = [...got.subs, ...got.buys].map((o) => {
      const r = (typeof o === 'object' && o !== null ? o : {}) as Record<string, unknown>;
      const product = str(r.product_id);
      return { rcId: str(r.id) ?? '', store: storeName(r.store), appId: (product === null ? null : products.get(product)?.appId) ?? null };
    });
    return { ok: true, held };
  }

  async function search(kind: RcItem['kind'], storeId: string, signal?: AbortSignal): Promise<RcLookup> {
    const url = kind === 'subscription'
      ? `${base}/subscriptions?store_subscription_identifier=${encodeURIComponent(storeId)}`
      : `${base}/purchases?store_purchase_identifier=${encodeURIComponent(storeId)}`;
    const got = await every(url, signal);
    if (!got.ok) return got;
    await learnProducts(got.items ?? [], signal);
    const found = (got.items ?? []).map((r) => toItem(r, kind, products)).find((i) => i !== null) ?? null;
    return { ok: true, found };
  }

  async function lookup(storeIds: readonly (string | null | undefined)[], signal?: AbortSignal): Promise<RcLookup> {
    const tried = new Set<string>();
    for (const storeId of storeIds) {
      if (!storeId || tried.has(storeId)) continue;
      tried.add(storeId);
      for (const kind of ['subscription', 'purchase'] as const) {
        const answer = await search(kind, storeId, signal);
        if (!answer.ok || answer.found !== null) return answer;
      }
    }
    return { ok: true, found: null };
  }

  async function history(rcId: string, signal?: AbortSignal): Promise<RcHistory> {
    const got = await every(`${base}/subscriptions/${encodeURIComponent(rcId)}/transactions?limit=100`, signal);
    if (!got.ok) return got;
    const txs = (got.items ?? [])
      .map((t) => t as { id?: unknown; purchased_at?: unknown; product_store_identifier?: unknown })
      .filter((t) => str(t.id) !== null)
      .sort((a, b) => (ms(a.purchased_at) ?? 0) - (ms(b.purchased_at) ?? 0));
    if (txs.length === 0) return { ok: true, original: null, productStoreId: null };
    return { ok: true, original: str(txs[0].id), productStoreId: str(txs[txs.length - 1].product_store_identifier) };
  }

  /**
   * A store with two apps (an App Store app and a Mac one) names none: a
   * transfer restricted to one of them would miss a purchase of the other.
   * Kept once read, unless it named no app at all (asked again).
   */
  let appsKnown: ReadonlyMap<string, string> | null = null;
  async function apps(signal?: AbortSignal): Promise<RcApps> {
    if (appsKnown !== null) return { ok: true, byStore: new Map(appsKnown) };
    const got = await every(`${base}/apps?limit=100`, signal);
    if (!got.ok) return got;
    const seen = new Map<string, string[]>();
    for (const a of got.items ?? []) {
      const app = a as { id?: unknown; type?: unknown };
      const id = str(app.id);
      const store = app.type === 'app_store' || app.type === 'mac_app_store' ? 'apple' : app.type === 'play_store' ? 'google' : null;
      if (id !== null && store !== null) seen.set(store, [...(seen.get(store) ?? []), id]);
    }
    const byStore = new Map([...seen].filter(([, ids]) => ids.length === 1).map(([store, ids]) => [store, ids[0]] as [string, string]));
    if (byStore.size > 0) appsKnown = byStore;
    return { ok: true, byStore: new Map(byStore) };
  }

  async function transfer(from: string, to: string, appIds?: readonly string[], signal?: AbortSignal): Promise<RcWrite> {
    const body = appIds === undefined ? { target_customer_id: to } : { target_customer_id: to, app_ids: [...appIds] };
    const got = await call('POST', `${base}/customers/${encodeURIComponent(from)}/actions/transfer`, signal, body);
    if (!got.ok) return got;
    return got.status >= 200 && got.status < 300 ? { ok: true } : { ok: false, reason: 'refused' };
  }

  async function deleteCustomer(customerId: string, signal?: AbortSignal): Promise<RcWrite> {
    const got = await call('DELETE', `${base}/customers/${encodeURIComponent(customerId)}`, signal);
    if (!got.ok) return got;
    if (got.status === 404 || (got.status >= 200 && got.status < 300)) return { ok: true };
    return { ok: false, reason: 'refused' };
  }

  return { holdings, lookup, history, apps, everything, transfer, deleteCustomer };
}

/** The server without a key: every question is unanswered, nothing changes. */
export const revenueCatOff: RevenueCat = {
  holdings: async () => ({ ok: false, reason: 'off' }),
  lookup: async () => ({ ok: false, reason: 'off' }),
  history: async () => ({ ok: false, reason: 'off' }),
  apps: async () => ({ ok: false, reason: 'off' }),
  everything: async () => ({ ok: false, reason: 'off' }),
  transfer: async () => ({ ok: false, reason: 'off' }),
  deleteCustomer: async () => ({ ok: false, reason: 'off' }),
};

let current: RevenueCat = revenueCatOff;
let currentStub: RcStub | null = null;

/**
 * Sets the server's RevenueCat at start (index.ts, and the scripts that ask
 * RevenueCat): the real one with a key, none without, the stub when asked.
 * Throws for the stub in production.
 */
export function startRevenueCat(o: { key: string; projectId: string; stub: boolean; nodeEnv: string | undefined }): 'live' | 'off' | 'stub' {
  const mode = revenueCatMode(o);
  currentStub = mode === 'stub' ? createRcStub() : null;
  current = mode === 'live'
    ? revenueCatClient({ key: o.key, projectId: o.projectId })
    : currentStub !== null
      ? revenueCatClient({ key: 'stub', projectId: o.projectId, fetch: currentStub.fetch })
      : revenueCatOff;
  return mode;
}

/** The server's RevenueCat. */
export const rc = (): RevenueCat => current;

/** The stub, when the server runs with it (the test route sets it). */
export const rcStub = (): RcStub | null => currentStub;
export type { StubChange };
