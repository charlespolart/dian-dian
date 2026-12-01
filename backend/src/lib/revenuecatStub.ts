/**
 * RevenueCat for the test suites (`REVENUECAT_STUB=on`, never in production:
 * lib/revenuecat.ts `revenueCatMode`). It is a `fetch` that answers the few
 * API v2 paths the server uses, from memory, in the shapes rc-probe.ts read
 * from the real API: the server's real client runs against it, so a suite
 * checks the client the server uses. The smoke suite sets what each
 * customer holds through `POST /api/test/revenuecat` (index.ts), which
 * calls `apply`.
 */

/** A subscription or one-time purchase as a suite describes it. */
export interface StubItem {
  rcId: string;
  kind: 'subscription' | 'purchase';
  store: 'app_store' | 'play_store';
  /** Store transaction ids, the oldest first: the last is the latest. */
  storeIds: string[];
  /** The store's product id (`premium_yearly`). */
  product: string;
  /** End of the period (ms); a subscription only. */
  endsAt?: number | null;
  /** Default: a subscription not past its end, a purchase not refunded. */
  givesAccess?: boolean;
  /** A subscription: renews unless false. */
  renews?: boolean;
  ownership?: 'purchased' | 'family_shared';
  environment?: 'production' | 'sandbox';
  /** A one-time purchase refunded. */
  refunded?: boolean;
  /** Who bought it; default the customer it is set on. */
  originalCustomerId?: string;
  /** When it was bought (ms); default when it was set. */
  startedAt?: number;
}

export type StubMode = 'up' | 'down' | 'forbidden';
export type StubCall =
  | { op: 'transfer'; from: string; to: string; appIds: string[] | null }
  | { op: 'delete'; id: string };

export interface StubState {
  mode: StubMode;
  /** Every answer waits this long (ms): two requests then overlap. */
  delayMs: number;
  /** Whether the key may read products, and apps (project configuration), as the production key may since 2026-12-01. */
  productsReadable: boolean;
  appsReadable: boolean;
  /** Transfers answer 200 and move nothing (RevenueCat with an app id it does not know). */
  transfersIgnored: boolean;
  customers: Record<string, StubItem[]>;
  calls: StubCall[];
}

/** What a suite may send: every field optional, `reset` first. */
export interface StubChange {
  reset?: boolean;
  mode?: StubMode;
  delayMs?: number;
  productsReadable?: boolean;
  appsReadable?: boolean;
  transfersIgnored?: boolean;
  /** These customers hold exactly these items (an empty list: a customer holding nothing). */
  customers?: Record<string, StubItem[]>;
  /** These customers are unknown to RevenueCat. */
  remove?: string[];
}

const APP_IDS: Record<StubItem['store'], string> = { app_store: 'appstub_apple', play_store: 'appstub_google' };
/** A product belongs to one app in RevenueCat: each store has its own (`prod_x` in the App Store's, `prodg_x` in Play's). */
const productId = (item: StubItem) => `${item.store === 'play_store' ? 'prodg' : 'prod'}_${item.product}`;
const premium = { object: 'list', items: [{ object: 'entitlement', id: 'entlstub', lookup_key: 'premium', display_name: 'Premium', state: 'active' }], next_page: null, url: '' };

export function createRcStub() {
  // The production key reads products and apps since 2026-12-01: so does the stub, unless told otherwise.
  const state: StubState = { mode: 'up', delayMs: 0, productsReadable: true, appsReadable: true, transfersIgnored: false, customers: {}, calls: [] };

  /** The item as RevenueCat's API v2 shows it. */
  function render(item: StubItem, customerId: string): Record<string, unknown> {
    const common = {
      id: item.rcId,
      customer_id: customerId,
      original_customer_id: item.originalCustomerId ?? customerId,
      product_id: productId(item),
      entitlements: premium,
      environment: item.environment ?? 'production',
      store: item.store,
      ownership: item.ownership ?? 'purchased',
      country: 'FR',
    };
    const latest = item.storeIds[item.storeIds.length - 1];
    const startedAt = item.startedAt ?? Date.now();
    if (item.kind === 'purchase') {
      return { object: 'purchase', ...common, purchased_at: startedAt, quantity: 1, status: item.refunded ? 'refunded' : 'owned', store_purchase_identifier: latest };
    }
    const endsAt = item.endsAt ?? null;
    const givesAccess = item.givesAccess ?? (endsAt === null || endsAt > Date.now());
    return {
      object: 'subscription', ...common,
      starts_at: startedAt, current_period_starts_at: startedAt,
      current_period_ends_at: endsAt, ends_at: endsAt,
      gives_access: givesAccess, pending_payment: false,
      auto_renewal_status: item.renews === false ? 'will_not_renew' : 'will_renew',
      status: givesAccess ? 'active' : 'expired',
      store_subscription_identifier: latest,
      management_url: item.store === 'app_store' ? 'https://apps.apple.com/account/subscriptions' : 'https://play.google.com/store/account/subscriptions',
    };
  }

  const json = (status: number, body: unknown) => new Response(JSON.stringify(body), { status });
  const list = (items: unknown[]) => json(200, { object: 'list', items, next_page: null, url: '' });
  const missing = () => json(404, { object: 'error', type: 'resource_missing', message: 'Could not find customer ID associated with this project', retryable: false });

  /** The customer holding the item with this store id, and the item. */
  function holderOf(kind: StubItem['kind'], storeId: string): Array<[string, StubItem]> {
    return Object.entries(state.customers).flatMap(([id, items]) =>
      items.filter((i) => i.kind === kind && i.storeIds.includes(storeId)).map((i) => [id, i] as [string, StubItem]));
  }

  const stubFetch = (async (input: string | URL, init?: RequestInit) => {
    const url = new URL(String(input));
    const method = init?.method ?? 'GET';
    if (state.delayMs > 0) await new Promise((resolve) => setTimeout(resolve, state.delayMs));
    if (state.mode === 'down') return json(503, { object: 'error', type: 'server_error', message: 'down', retryable: true });
    if (state.mode === 'forbidden') return json(403, { object: 'error', type: 'authorization_error', message: 'forbidden', retryable: false });
    const path = url.pathname.replace(/^\/v2\/projects\/[^/]+/, '');
    const parts = path.split('/').filter(Boolean).map(decodeURIComponent);

    if (method === 'GET' && parts[0] === 'customers' && parts.length === 3) {
      const items = state.customers[parts[1]];
      if (items === undefined) return missing();
      const kind = parts[2] === 'subscriptions' ? 'subscription' : 'purchase';
      return list(items.filter((i) => i.kind === kind).map((i) => render(i, parts[1])));
    }
    if (method === 'GET' && parts.length === 1 && (parts[0] === 'subscriptions' || parts[0] === 'purchases')) {
      const kind = parts[0] === 'subscriptions' ? 'subscription' : 'purchase';
      const storeId = url.searchParams.get(kind === 'subscription' ? 'store_subscription_identifier' : 'store_purchase_identifier') ?? '';
      return list(holderOf(kind, storeId).map(([id, i]) => render(i, id)));
    }
    if (method === 'GET' && parts[0] === 'subscriptions' && parts[2] === 'transactions' && parts.length === 3) {
      const held = Object.values(state.customers).flat().find((i) => i.kind === 'subscription' && i.rcId === parts[1]);
      if (held === undefined) return json(404, { object: 'error', type: 'resource_missing', message: 'Could not find subscription', retryable: false });
      const startedAt = held.startedAt ?? Date.now();
      return list(held.storeIds.map((id, n) => ({ object: 'transaction', id, product_store_identifier: held.product, purchased_at: startedAt + n * 1000 })));
    }
    if (method === 'GET' && parts[0] === 'apps' && parts.length === 1) {
      if (!state.appsReadable) return json(403, { object: 'error', type: 'authorization_error', message: 'The API key needs at least the project_configuration:apps:read permission defined', retryable: false });
      return list([{ object: 'app', id: 'appstub_test', type: 'test_store' }, ...Object.entries(APP_IDS).map(([type, id]) => ({ object: 'app', id, type }))]);
    }
    if (method === 'GET' && parts[0] === 'products' && parts.length === 2) {
      if (!state.productsReadable) return json(403, { object: 'error', type: 'authorization_error', message: 'The API key needs at least the project_configuration:products:read permission defined', retryable: false });
      const play = parts[1].startsWith('prodg_');
      return json(200, { object: 'product', id: parts[1], store_identifier: parts[1].replace(/^prodg?_/, ''), app_id: play ? APP_IDS.play_store : APP_IDS.app_store, type: 'subscription' });
    }
    if (method === 'POST' && parts[0] === 'customers' && parts[2] === 'actions' && parts[3] === 'transfer') {
      const body = JSON.parse(String(init?.body ?? '{}')) as { target_customer_id?: string; app_ids?: string[] };
      const from = parts[1];
      const to = body.target_customer_id ?? '';
      const appIds = body.app_ids ?? null;
      state.calls.push({ op: 'transfer', from, to, appIds });
      const items = state.customers[from];
      if (items === undefined) {
        return json(400, { object: 'error', type: 'parameter_error', param: 'source_customer_id', message: 'Could not find source_customer_id customer.', retryable: false });
      }
      const moves = (i: StubItem) => !state.transfersIgnored && (appIds === null || appIds.includes(APP_IDS[i.store]));
      const moving = items.filter(moves).map((i) => ({ ...i, originalCustomerId: i.originalCustomerId ?? from }));
      state.customers[from] = items.filter((i) => !moves(i));
      state.customers[to] = [...(state.customers[to] ?? []), ...moving];
      return json(200, { source_customer: { object: 'customer', id: from }, target_customer: { object: 'customer', id: to } });
    }
    if (method === 'DELETE' && parts[0] === 'customers' && parts.length === 2) {
      state.calls.push({ op: 'delete', id: parts[1] });
      if (state.customers[parts[1]] === undefined) return missing();
      delete state.customers[parts[1]];
      return json(200, { object: 'customer', id: parts[1], deleted_at: Date.now() });
    }
    return json(404, { object: 'error', type: 'resource_missing', message: `stub: no ${method} ${url.pathname}`, retryable: false });
  }) as typeof fetch;

  function apply(change: StubChange): StubState {
    if (change.reset) {
      state.mode = 'up';
      state.delayMs = 0;
      state.productsReadable = true;
      state.appsReadable = true;
      state.transfersIgnored = false;
      state.customers = {};
      state.calls = [];
    }
    if (change.mode !== undefined) state.mode = change.mode;
    if (change.delayMs !== undefined) state.delayMs = change.delayMs;
    if (change.productsReadable !== undefined) state.productsReadable = change.productsReadable;
    if (change.appsReadable !== undefined) state.appsReadable = change.appsReadable;
    if (change.transfersIgnored !== undefined) state.transfersIgnored = change.transfersIgnored;
    const now = Date.now();
    for (const [id, items] of Object.entries(change.customers ?? {})) state.customers[id] = items.map((i) => ({ startedAt: now, ...i, storeIds: [...i.storeIds] }));
    for (const id of change.remove ?? []) delete state.customers[id];
    return snapshot();
  }

  const snapshot = (): StubState => JSON.parse(JSON.stringify(state)) as StubState;

  return {
    fetch: stubFetch,
    apply,
    state: snapshot,
    /** The app id RevenueCat gives this store's app in the stub. */
    appIdOf: (store: StubItem['store']) => APP_IDS[store],
  };
}

export type RcStub = ReturnType<typeof createRcStub>;
