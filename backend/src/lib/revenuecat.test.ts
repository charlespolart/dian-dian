import assert from 'node:assert/strict';
import { test } from 'node:test';
import { rc as serverRc, rcStub, revenueCatClient, revenueCatMode, startRevenueCat, type RevenueCat } from './revenuecat.js';
import { createRcStub } from './revenuecatStub.js';

const PROJECT = 'projtest';
const BASE = `https://api.revenuecat.com/v2/projects/${PROJECT}`;
const ACCOUNT = '4bedb450-8ef2-41e9-b475-0800200c9a66';

// Shaped like what rc-probe.ts read from the real API on 2026-11-30.
const premium = { object: 'list', items: [{ object: 'entitlement', id: 'entl1', lookup_key: 'premium', display_name: 'Premium', state: 'active' }], next_page: null, url: '' };
const other = { object: 'list', items: [{ object: 'entitlement', id: 'entl2', lookup_key: 'stickers', display_name: 'Stickers', state: 'active' }], next_page: null, url: '' };
const yearly = {
  object: 'subscription', id: 'sub1', customer_id: ACCOUNT, original_customer_id: ACCOUNT,
  product_id: 'prod1', starts_at: 1764000000000, current_period_starts_at: 1764000000000,
  current_period_ends_at: 1890000000000, ends_at: 1890000000000, gives_access: true,
  pending_payment: false, auto_renewal_status: 'will_renew', status: 'active',
  entitlements: premium, environment: 'production', store: 'app_store',
  store_subscription_identifier: '2000000999', ownership: 'purchased',
  management_url: 'https://apps.apple.com/account/subscriptions', country: 'FR',
};
const lifetime = {
  object: 'purchase', id: 'pur1', customer_id: ACCOUNT, original_customer_id: ACCOUNT,
  product_id: 'prod9', purchased_at: 1764000000000, quantity: 1, status: 'owned',
  entitlements: premium, environment: 'production', store: 'play_store',
  store_purchase_identifier: 'GPA.1234-5678-9012-34567', ownership: 'purchased', country: 'FR',
};
const list = (items: unknown[], next: string | null = null) => ({ object: 'list', items, next_page: next, url: '' });
const error = (type: string) => ({ object: 'error', type, message: type, retryable: false, doc_url: '' });

type Reply = { status: number; body?: unknown } | 'timeout' | 'network';
type Seen = { method: string; url: string; body: unknown; auth: string | null };

/** A fetch that answers from a table of `METHOD url` → reply, and records what it was asked. */
function fakeFetch(routes: Record<string, Reply>) {
  const seen: Seen[] = [];
  const fn = (async (input: string | URL, init?: RequestInit) => {
    const url = String(input);
    const method = init?.method ?? 'GET';
    const headers = new Headers(init?.headers);
    seen.push({ method, url, body: init?.body ? JSON.parse(String(init.body)) : undefined, auth: headers.get('authorization') });
    const reply = routes[`${method} ${url}`] ?? { status: 404, body: error('resource_missing') };
    if (reply === 'network') throw new TypeError('fetch failed');
    if (reply === 'timeout') {
      // A request that never answers. A real one keeps the process alive by
      // its socket; this one does by a timer of its own, until it is cut
      // short. The client's timeout is `AbortSignal.timeout`, whose timer
      // keeps nothing alive: without this, Node 22 — the version the server
      // and the release checks run on — ends the test file with the promise
      // still pending, and every test after it is cancelled.
      return new Promise((_resolve, reject) => {
        // Already cut short: refused at once, as a real fetch is — waiting
        // for an abort that already happened would hang the file (review, M14).
        if (init?.signal?.aborted) { reject(init.signal.reason); return; }
        const alive = setInterval(() => {}, 1000);
        init?.signal?.addEventListener('abort', () => {
          clearInterval(alive);
          reject(init.signal!.reason);
        });
      });
    }
    return new Response(reply.body === undefined ? '' : JSON.stringify(reply.body), { status: reply.status });
  }) as typeof fetch;
  return { fn, seen };
}

test('the fake request that never answers gives up at once when it is asked already cut short', async () => {
  const { fn } = fakeFetch({ [`GET ${BASE}/x`]: 'timeout' });
  const settled = await Promise.race([
    fn(`${BASE}/x`, { signal: AbortSignal.abort() }).then(() => 'answered', () => 'refused'),
    new Promise((resolve) => setTimeout(() => resolve('still waiting'), 200)),
  ]);
  assert.equal(settled, 'refused');
});

const client = (routes: Record<string, Reply>, timeoutMs = 5000) => {
  const f = fakeFetch(routes);
  return { rc: revenueCatClient({ key: 'sk_test', projectId: PROJECT, fetch: f.fn, timeoutMs }), seen: f.seen };
};

const subs = (id: string, q = '?limit=100') => `GET ${BASE}/customers/${encodeURIComponent(id)}/subscriptions${q}`;
const buys = (id: string, q = '?limit=100') => `GET ${BASE}/customers/${encodeURIComponent(id)}/purchases${q}`;

test('holdings reads the subscriptions and purchases that carry premium, in our terms', async () => {
  const { rc, seen } = client({
    [subs(ACCOUNT)]: { status: 200, body: list([yearly, { ...yearly, id: 'sub2', entitlements: other }]) },
    [buys(ACCOUNT)]: { status: 200, body: list([lifetime]) },
  });
  const answer = await rc.holdings(ACCOUNT);
  assert.deepEqual(answer, {
    ok: true,
    items: [
      {
        rcId: 'sub1', kind: 'subscription', customerId: ACCOUNT, originalCustomerId: ACCOUNT,
        store: 'apple', storeId: '2000000999', productRcId: 'prod1', productStoreId: null, appId: null,
        givesAccess: true, status: 'active', startedAt: new Date(1764000000000), endsAt: new Date(1890000000000), renews: true,
        ownership: 'purchased', environment: 'production', managementUrl: 'https://apps.apple.com/account/subscriptions',
      },
      {
        rcId: 'pur1', kind: 'purchase', customerId: ACCOUNT, originalCustomerId: ACCOUNT,
        store: 'google', storeId: 'GPA.1234-5678-9012-34567', productRcId: 'prod9', productStoreId: null, appId: null,
        givesAccess: true, status: 'owned', startedAt: new Date(1764000000000), endsAt: null, renews: false,
        ownership: 'purchased', environment: 'production', managementUrl: null,
      },
    ],
  });
  // No environment filter: the sandbox counts (Apple's reviewer buys there against production).
  assert.ok(seen.every((s) => !s.url.includes('environment')));
  assert.ok(seen.every((s) => s.auth === 'Bearer sk_test'));
});

test('holdings says what no longer gives access, and how a subscription ends', async () => {
  const { rc } = client({
    [subs(ACCOUNT)]: { status: 200, body: list([
      { ...yearly, gives_access: false, status: 'expired', auto_renewal_status: 'will_not_renew' },
      // In a grace period the period is over but access goes on to `ends_at`.
      { ...yearly, id: 'sub3', status: 'in_grace_period', current_period_ends_at: 1764100000000, ends_at: 1764700000000 },
    ]) },
    [buys(ACCOUNT)]: { status: 200, body: list([{ ...lifetime, status: 'refunded' }, { ...lifetime, id: 'pur2', ownership: 'family_shared' }]) },
  });
  const answer = await rc.holdings(ACCOUNT);
  assert.equal(answer.ok, true);
  if (!answer.ok) return;
  assert.deepEqual(answer.items.map((i) => [i.rcId, i.givesAccess, i.renews, i.endsAt?.getTime() ?? null, i.ownership]), [
    ['sub1', false, false, 1890000000000, 'purchased'],
    ['sub3', true, true, 1764700000000, 'purchased'],
    ['pur1', false, false, null, 'purchased'],
    ['pur2', true, false, null, 'family_shared'],
  ]);
});

test('holdings follows the pages RevenueCat gives', async () => {
  const next = `/v2/projects/${PROJECT}/customers/${ACCOUNT}/subscriptions?starting_after=sub1&limit=100`;
  const { rc } = client({
    [subs(ACCOUNT)]: { status: 200, body: list([yearly], next) },
    [`GET https://api.revenuecat.com${next}`]: { status: 200, body: list([{ ...yearly, id: 'sub2' }]) },
    [buys(ACCOUNT)]: { status: 200, body: list([]) },
  });
  const answer = await rc.holdings(ACCOUNT);
  assert.deepEqual(answer.ok && answer.items.map((i) => i.rcId), ['sub1', 'sub2']);
});

test('a customer RevenueCat does not know holds nothing', async () => {
  const { rc } = client({}); // every path answers 404 resource_missing
  assert.deepEqual(await rc.holdings(ACCOUNT), { ok: true, items: [] });
});

test('a refused key, a rate limit, a server error, a network error or a delay change nothing', async () => {
  const cases: Array<[Reply, string]> = [
    [{ status: 401, body: error('authentication_error') }, 'forbidden'],
    [{ status: 403, body: error('authorization_error') }, 'forbidden'],
    [{ status: 429, body: error('rate_limit_error') }, 'unreachable'],
    [{ status: 500, body: error('server_error') }, 'unreachable'],
    [{ status: 503 }, 'unreachable'],
    [{ status: 200, body: 'not json' }, 'unreachable'],
    ['network', 'unreachable'],
    ['timeout', 'unreachable'],
  ];
  for (const [reply, reason] of cases) {
    const { rc } = client({ [subs(ACCOUNT)]: reply, [buys(ACCOUNT)]: { status: 200, body: list([lifetime]) } }, 50);
    assert.deepEqual(await rc.holdings(ACCOUNT), { ok: false, reason }, JSON.stringify(reply));
  }
});

test('a failure on a later page is a failure of the whole answer', async () => {
  const next = `/v2/projects/${PROJECT}/customers/${ACCOUNT}/purchases?starting_after=pur1`;
  const { rc } = client({
    [subs(ACCOUNT)]: { status: 200, body: list([yearly]) },
    [buys(ACCOUNT)]: { status: 200, body: list([lifetime], next) },
    [`GET https://api.revenuecat.com${next}`]: { status: 502 },
  });
  assert.deepEqual(await rc.holdings(ACCOUNT), { ok: false, reason: 'unreachable' });
});

test('the caller can cut a call short', async () => {
  const { rc } = client({ [subs(ACCOUNT)]: 'timeout' }, 5000);
  const started = Date.now();
  const answer = await rc.holdings(ACCOUNT, AbortSignal.timeout(30));
  assert.deepEqual(answer, { ok: false, reason: 'unreachable' });
  assert.ok(Date.now() - started < 2000);
});

const searchSub = (id: string) => `GET ${BASE}/subscriptions?store_subscription_identifier=${encodeURIComponent(id)}`;
const searchBuy = (id: string) => `GET ${BASE}/purchases?store_purchase_identifier=${encodeURIComponent(id)}`;

test('lookup tries each identifier in turn, a subscription before a purchase', async () => {
  const { rc, seen } = client({
    [searchSub('LATEST')]: { status: 200, body: list([]) },
    [searchBuy('LATEST')]: { status: 200, body: list([]) },
    [searchSub('ORIGINAL')]: { status: 200, body: list([{ ...yearly, customer_id: 'someone-else' }]) },
  });
  const answer = await rc.lookup(['LATEST', null, 'ORIGINAL', 'LATEST']);
  assert.equal(answer.ok, true);
  if (!answer.ok) return;
  assert.equal(answer.found?.rcId, 'sub1');
  assert.equal(answer.found?.customerId, 'someone-else');
  assert.deepEqual(seen.map((s) => s.url).filter((u) => !u.includes('/products/')), [
    `${BASE}/subscriptions?store_subscription_identifier=LATEST`,
    `${BASE}/purchases?store_purchase_identifier=LATEST`,
    `${BASE}/subscriptions?store_subscription_identifier=ORIGINAL`,
  ]);
});

test('lookup finds a one-time purchase, and a purchase that no longer gives access', async () => {
  const { rc } = client({
    [searchSub('GPA.1')]: { status: 200, body: list([]) },
    [searchBuy('GPA.1')]: { status: 200, body: list([{ ...lifetime, status: 'refunded' }]) },
  });
  const answer = await rc.lookup(['GPA.1']);
  assert.deepEqual(answer.ok && [answer.found?.kind, answer.found?.givesAccess, answer.found?.status], ['purchase', false, 'refunded']);
});

test('lookup that finds nothing says so; one that cannot ask says that instead', async () => {
  const empty = client({ [searchSub('X')]: { status: 200, body: list([]) }, [searchBuy('X')]: { status: 200, body: list([]) } });
  assert.deepEqual(await empty.rc.lookup(['X']), { ok: true, found: null });
  assert.deepEqual(await empty.rc.lookup([]), { ok: true, found: null });
  const down = client({ [searchSub('X')]: { status: 200, body: list([]) }, [searchBuy('X')]: { status: 500 } });
  assert.deepEqual(await down.rc.lookup(['X']), { ok: false, reason: 'unreachable' });
});

test('the store product id is read when the key may, once per product', async () => {
  const product = `GET ${BASE}/products/prod1`;
  const { rc, seen } = client({
    [subs(ACCOUNT)]: { status: 200, body: list([yearly, { ...yearly, id: 'sub2' }]) },
    [buys(ACCOUNT)]: { status: 200, body: list([]) },
    [product]: { status: 200, body: { object: 'product', id: 'prod1', store_identifier: 'premium_yearly', app_id: 'app1', type: 'subscription' } },
  });
  const first = await rc.holdings(ACCOUNT);
  const again = await rc.holdings(ACCOUNT);
  assert.deepEqual(first.ok && first.items.map((i) => i.productStoreId), ['premium_yearly', 'premium_yearly']);
  assert.deepEqual(first.ok && first.items.map((i) => i.appId), ['app1', 'app1'], 'the app of its product');
  assert.deepEqual(again.ok && again.items.map((i) => i.productStoreId), ['premium_yearly', 'premium_yearly']);
  assert.equal(seen.filter((s) => s.url === `${BASE}/products/prod1`).length, 1);
});

test('a key that may not read products leaves the product unknown, and stops asking', async () => {
  const { rc, seen } = client({
    [subs(ACCOUNT)]: { status: 200, body: list([yearly]) },
    [buys(ACCOUNT)]: { status: 200, body: list([lifetime]) },
    [`GET ${BASE}/products/prod1`]: { status: 403, body: error('authorization_error') },
  });
  const answer = await rc.holdings(ACCOUNT);
  assert.deepEqual(answer.ok && answer.items.map((i) => i.productStoreId), [null, null]);
  await rc.holdings(ACCOUNT);
  assert.equal(seen.filter((s) => s.url.includes('/products/')).length, 1);
});

test('transfer asks RevenueCat to move a customer\'s purchases, to some apps only when told', async () => {
  const path = `POST ${BASE}/customers/a/actions/transfer`;
  const { rc, seen } = client({ [path]: { status: 200, body: { source_customer: {}, target_customer: {} } } });
  assert.deepEqual(await rc.transfer('a', 'b'), { ok: true });
  assert.deepEqual(await rc.transfer('a', 'b', ['app1']), { ok: true });
  assert.deepEqual(seen.map((s) => s.body), [{ target_customer_id: 'b' }, { target_customer_id: 'b', app_ids: ['app1'] }]);
});

test('a transfer RevenueCat refuses, or cannot be asked, is said', async () => {
  const path = `POST ${BASE}/customers/a/actions/transfer`;
  assert.deepEqual(await client({ [path]: { status: 400, body: error('parameter_error') } }).rc.transfer('a', 'b'), { ok: false, reason: 'refused' });
  assert.deepEqual(await client({ [path]: { status: 403, body: error('authorization_error') } }).rc.transfer('a', 'b'), { ok: false, reason: 'forbidden' });
  assert.deepEqual(await client({ [path]: { status: 429 } }).rc.transfer('a', 'b'), { ok: false, reason: 'unreachable' });
});

test('deleting a customer RevenueCat does not know is done already', async () => {
  const path = `DELETE ${BASE}/customers/${ACCOUNT}`;
  assert.deepEqual(await client({ [path]: { status: 200, body: { object: 'customer', id: ACCOUNT, deleted_at: 1 } } }).rc.deleteCustomer(ACCOUNT), { ok: true });
  assert.deepEqual(await client({}).rc.deleteCustomer(ACCOUNT), { ok: true });
  assert.deepEqual(await client({ [path]: { status: 403, body: error('authorization_error') } }).rc.deleteCustomer(ACCOUNT), { ok: false, reason: 'forbidden' });
  assert.deepEqual(await client({ [path]: 'network' }).rc.deleteCustomer(ACCOUNT), { ok: false, reason: 'unreachable' });
});

test('revenueCatMode: live with a key, off without, the stub only when asked and never in production', () => {
  assert.equal(revenueCatMode({ key: 'sk_x', stub: false, nodeEnv: 'production' }), 'live');
  assert.equal(revenueCatMode({ key: '', stub: false, nodeEnv: 'production' }), 'off');
  assert.equal(revenueCatMode({ key: 'sk_x', stub: true, nodeEnv: undefined }), 'stub');
  assert.equal(revenueCatMode({ key: '', stub: true, nodeEnv: 'test' }), 'stub');
  assert.throws(() => revenueCatMode({ key: 'sk_x', stub: true, nodeEnv: 'production' }), /REVENUECAT_STUB/);
});

// The stub stands for RevenueCat in the smoke suite: the real client runs
// against it, so what the suite checks is the client the server uses.
const stubbed = () => {
  const stub = createRcStub();
  const rc: RevenueCat = revenueCatClient({ key: 'stub', projectId: PROJECT, fetch: stub.fetch });
  return { stub, rc };
};

test('stub: holdings and lookup by any store id, past or latest', async () => {
  const { stub, rc } = stubbed();
  stub.apply({ customers: { [ACCOUNT]: [
    { rcId: 'sub1', kind: 'subscription', store: 'app_store', storeIds: ['T1', 'T2'], product: 'premium_yearly', endsAt: 1890000000000 },
    { rcId: 'pur1', kind: 'purchase', store: 'play_store', storeIds: ['GPA.1'], product: 'premium_lifetime' },
  ] } });
  const held = await rc.holdings(ACCOUNT);
  assert.deepEqual(held.ok && held.items.map((i) => [i.rcId, i.store, i.storeId, i.givesAccess, i.endsAt?.getTime() ?? null]), [
    ['sub1', 'apple', 'T2', true, 1890000000000],
    ['pur1', 'google', 'GPA.1', true, null],
  ]);
  for (const id of ['T1', 'T2']) {
    const found = await rc.lookup([id]);
    assert.deepEqual(found.ok && [found.found?.rcId, found.found?.customerId], ['sub1', ACCOUNT]);
  }
  const lifetimeFound = await rc.lookup(['GPA.1']);
  assert.equal(lifetimeFound.ok && lifetimeFound.found?.rcId, 'pur1');
  assert.deepEqual(await rc.lookup(['nothing']), { ok: true, found: null });
  assert.deepEqual(await rc.holdings('someone-unknown'), { ok: true, items: [] });
});

test('stub: a transfer moves the purchases (of some apps when told), a deletion forgets the customer', async () => {
  const { stub, rc } = stubbed();
  stub.apply({ reset: true, customers: { a: [
    { rcId: 'sub1', kind: 'subscription', store: 'app_store', storeIds: ['T1'], product: 'premium_yearly', endsAt: 1890000000000 },
    { rcId: 'pur1', kind: 'purchase', store: 'play_store', storeIds: ['GPA.1'], product: 'premium_lifetime' },
  ] } });
  assert.deepEqual(await rc.transfer('a', 'b', [stub.appIdOf('play_store')]), { ok: true });
  const a = await rc.holdings('a');
  const b = await rc.holdings('b');
  assert.deepEqual(a.ok && a.items.map((i) => i.rcId), ['sub1']);
  assert.deepEqual(b.ok && b.items.map((i) => [i.rcId, i.customerId, i.originalCustomerId]), [['pur1', 'b', 'a']]);
  assert.deepEqual(await rc.transfer('nobody', 'b'), { ok: false, reason: 'refused' });
  assert.deepEqual(await rc.deleteCustomer('b'), { ok: true });
  assert.deepEqual(await rc.holdings('b'), { ok: true, items: [] });
  assert.deepEqual(stub.state().calls, [
    { op: 'transfer', from: 'a', to: 'b', appIds: [stub.appIdOf('play_store')] },
    { op: 'transfer', from: 'nobody', to: 'b', appIds: null },
    { op: 'delete', id: 'b' },
  ]);
});

test('stub: down and forbidden, as RevenueCat can be', async () => {
  const { stub, rc } = stubbed();
  stub.apply({ reset: true, mode: 'down' });
  assert.deepEqual(await rc.holdings(ACCOUNT), { ok: false, reason: 'unreachable' });
  stub.apply({ mode: 'forbidden' });
  assert.deepEqual(await rc.lookup(['T1']), { ok: false, reason: 'forbidden' });
  stub.apply({ mode: 'up' });
  assert.deepEqual(await rc.holdings(ACCOUNT), { ok: true, items: [] });
});

test('stub: sandbox, family sharing, a refund and a stopped renewal are what RevenueCat would show', async () => {
  const { stub, rc } = stubbed();
  stub.apply({ reset: true, customers: { [ACCOUNT]: [
    { rcId: 'sub1', kind: 'subscription', store: 'app_store', storeIds: ['T1'], product: 'premium_yearly', endsAt: 1890000000000, environment: 'sandbox', renews: false },
    { rcId: 'pur1', kind: 'purchase', store: 'app_store', storeIds: ['T9'], product: 'premium_lifetime', ownership: 'family_shared' },
    { rcId: 'pur2', kind: 'purchase', store: 'app_store', storeIds: ['T8'], product: 'premium_lifetime', refunded: true },
  ] } });
  const held = await rc.holdings(ACCOUNT);
  assert.deepEqual(held.ok && held.items.map((i) => [i.rcId, i.environment, i.ownership, i.givesAccess, i.renews]), [
    ['sub1', 'sandbox', 'purchased', true, false],
    ['pur1', 'production', 'family_shared', true, false],
    ['pur2', 'production', 'purchased', false, false],
  ]);
});

test('startRevenueCat: the server asks the stub when it runs with it, nothing without a key', async () => {
  assert.equal(startRevenueCat({ key: '', projectId: PROJECT, stub: false, nodeEnv: 'test' }), 'off');
  assert.equal(rcStub(), null);
  assert.deepEqual(await serverRc().holdings(ACCOUNT), { ok: false, reason: 'off' });
  assert.equal(startRevenueCat({ key: '', projectId: PROJECT, stub: true, nodeEnv: 'test' }), 'stub');
  rcStub()!.apply({ customers: { [ACCOUNT]: [{ rcId: 'pur1', kind: 'purchase', store: 'app_store', storeIds: ['T1'], product: 'premium_lifetime' }] } });
  const held = await serverRc().holdings(ACCOUNT);
  assert.deepEqual(held.ok && held.items.map((i) => i.rcId), ['pur1']);
  assert.throws(() => startRevenueCat({ key: 'sk_x', projectId: PROJECT, stub: true, nodeEnv: 'production' }), /refusing to start/);
});

test('history gives a subscription\'s first transaction id and its store product', async () => {
  const path = `GET ${BASE}/subscriptions/sub1/transactions?limit=100`;
  const { rc } = client({ [path]: { status: 200, body: list([
    { object: 'transaction', id: 'T3', product_store_identifier: 'premium_yearly', purchased_at: 1790000000000 },
    { object: 'transaction', id: 'T1', product_store_identifier: 'premium_monthly', purchased_at: 1764000000000 },
    { object: 'transaction', id: 'T2', product_store_identifier: 'premium_yearly', purchased_at: 1770000000000 },
  ]) } });
  // The first purchase is the original; the product is the latest one's.
  assert.deepEqual(await rc.history('sub1'), { ok: true, original: 'T1', productStoreId: 'premium_yearly' });
});

test('history of nothing, or unanswered, says so', async () => {
  assert.deepEqual(await client({ [`GET ${BASE}/subscriptions/sub1/transactions?limit=100`]: { status: 200, body: list([]) } }).rc.history('sub1'), { ok: true, original: null, productStoreId: null });
  assert.deepEqual(await client({}).rc.history('sub1'), { ok: true, original: null, productStoreId: null });
  assert.deepEqual(await client({ [`GET ${BASE}/subscriptions/sub1/transactions?limit=100`]: { status: 500 } }).rc.history('sub1'), { ok: false, reason: 'unreachable' });
});

test('stub: a subscription\'s history is its store ids, the oldest first', async () => {
  const { stub, rc } = stubbed();
  stub.apply({ reset: true, customers: { a: [{ rcId: 'sub1', kind: 'subscription', store: 'app_store', storeIds: ['T1', 'T2'], product: 'premium_yearly', endsAt: 1890000000000 }] } });
  assert.deepEqual(await rc.history('sub1'), { ok: true, original: 'T1', productStoreId: 'premium_yearly' });
});

test('apps: the project\'s single app of each store, read once (the restriction of a transfer)', async () => {
  const path = `GET ${BASE}/apps?limit=100`;
  const { rc, seen } = client({ [path]: { status: 200, body: list([
    { object: 'app', id: 'appT', type: 'test_store' },
    { object: 'app', id: 'appA', type: 'app_store' },
    { object: 'app', id: 'appG', type: 'play_store' },
  ]) } });
  const apps = await rc.apps();
  assert.deepEqual(apps.ok && Object.fromEntries(apps.byStore), { apple: 'appA', google: 'appG' });
  if (apps.ok) (apps.byStore as Map<string, string>).delete('apple'); // a caller's change is its own
  const again = await rc.apps();
  assert.deepEqual(again.ok && Object.fromEntries(again.byStore), { apple: 'appA', google: 'appG' });
  assert.equal(seen.filter((s) => s.url === `${BASE}/apps?limit=100`).length, 1, 'once');
});

test('apps: a store with two apps names none (the restriction would miss one); a list with none is not kept', async () => {
  const path = `GET ${BASE}/apps?limit=100`;
  const two = client({ [path]: { status: 200, body: list([
    { object: 'app', id: 'appA', type: 'app_store' },
    { object: 'app', id: 'appM', type: 'mac_app_store' },
    { object: 'app', id: 'appG', type: 'play_store' },
  ]) } });
  const apps = await two.rc.apps();
  assert.deepEqual(apps.ok && Object.fromEntries(apps.byStore), { google: 'appG' });
  const none = client({ [path]: { status: 200, body: list([{ object: 'app', id: 'appT', type: 'test_store' }]) } });
  await none.rc.apps();
  await none.rc.apps();
  assert.equal(none.seen.filter((s) => s.url === `${BASE}/apps?limit=100`).length, 2, 'asked again');
});

test('everything: every subscription and purchase of a customer, premium or not, with or without a store id', async () => {
  const promo = { object: 'purchase', id: 'pur7', customer_id: ACCOUNT, product_id: 'prod7', status: 'owned', store: 'promotional', entitlements: premium };
  const { rc } = client({
    [subs(ACCOUNT)]: { status: 200, body: list([yearly, { ...yearly, id: 'sub2', entitlements: other }]) },
    [buys(ACCOUNT)]: { status: 200, body: list([lifetime, promo]) },
    [`GET ${BASE}/products/prod1`]: { status: 200, body: { object: 'product', id: 'prod1', store_identifier: 'premium_yearly', app_id: 'appA', type: 'subscription' } },
  });
  assert.deepEqual(await rc.everything(ACCOUNT), { ok: true, held: [
    { rcId: 'sub1', store: 'apple', appId: 'appA' },
    { rcId: 'sub2', store: 'apple', appId: 'appA' },
    { rcId: 'pur1', store: 'google', appId: null },
    { rcId: 'pur7', store: 'promotional', appId: null },
  ] });
  assert.deepEqual(await client({}).rc.everything(ACCOUNT), { ok: true, held: [] }, 'a customer RevenueCat does not know');
  assert.deepEqual(await client({ [subs(ACCOUNT)]: { status: 503 } }).rc.everything(ACCOUNT), { ok: false, reason: 'unreachable' });
});

test('a list cut short is no answer: a later page missing, or more pages than are read', async () => {
  const next = `/v2/projects/${PROJECT}/customers/${ACCOUNT}/purchases?starting_after=pur1`;
  const missing = client({
    [subs(ACCOUNT)]: { status: 200, body: list([yearly]) },
    [buys(ACCOUNT)]: { status: 200, body: list([lifetime], next) },
  });
  assert.deepEqual(await missing.rc.holdings(ACCOUNT), { ok: false, reason: 'unreachable' });
  const endless = client({
    [subs(ACCOUNT)]: { status: 200, body: list([yearly], `/v2/projects/${PROJECT}/customers/${ACCOUNT}/subscriptions?limit=100`) },
    [buys(ACCOUNT)]: { status: 200, body: list([]) },
  });
  assert.deepEqual(await endless.rc.holdings(ACCOUNT), { ok: false, reason: 'unreachable' });
});

test('apps a key may not read, or unanswered, are said', async () => {
  assert.deepEqual(await client({ [`GET ${BASE}/apps?limit=100`]: { status: 403, body: error('authorization_error') } }).rc.apps(), { ok: false, reason: 'forbidden' });
  assert.deepEqual(await client({ [`GET ${BASE}/apps?limit=100`]: { status: 503 } }).rc.apps(), { ok: false, reason: 'unreachable' });
});

test('stub: the apps of its two stores, and each store\'s own product, as the key reads them since 2026-12-01', async () => {
  const { stub, rc } = stubbed();
  stub.apply({ reset: true, customers: { a: [
    { rcId: 'pur1', kind: 'purchase', store: 'play_store', storeIds: ['GPA.1'], product: 'premium_lifetime' },
    { rcId: 'pur2', kind: 'purchase', store: 'app_store', storeIds: ['T1'], product: 'premium_lifetime' },
  ] } });
  const apps = await rc.apps();
  assert.deepEqual(apps.ok && Object.fromEntries(apps.byStore), { apple: stub.appIdOf('app_store'), google: stub.appIdOf('play_store') });
  const held = await rc.holdings('a');
  assert.deepEqual(held.ok && held.items.map((i) => [i.productStoreId, i.appId]), [['premium_lifetime', 'appstub_google'], ['premium_lifetime', 'appstub_apple']]);
});

test('stub: apps and products readable apart; a transfer it ignores answers as one RevenueCat does', async () => {
  const { stub, rc } = stubbed();
  stub.apply({ reset: true, appsReadable: false, customers: { a: [{ rcId: 'pur1', kind: 'purchase', store: 'app_store', storeIds: ['T1'], product: 'premium_lifetime' }] } });
  assert.deepEqual(await rc.apps(), { ok: false, reason: 'forbidden' });
  const held = await rc.holdings('a');
  assert.equal(held.ok && held.items[0].productStoreId, 'premium_lifetime', 'products still readable');
  stub.apply({ transfersIgnored: true });
  assert.deepEqual(await rc.transfer('a', 'b', ['appstub_apple']), { ok: true });
  assert.deepEqual(stub.state().customers.a.map((i) => i.rcId), ['pur1'], 'nothing moved');
  assert.deepEqual(stub.apply({ reset: true }).transfersIgnored, false);
});
