/**
 * What RevenueCat's API v2 really answers, with the server's key (chantier 9,
 * lot 4, task 1). Run once by hand before the reconciliation is written, and
 * again whenever RevenueCat's behaviour is in doubt:
 *
 *   cd backend && npx tsx scripts/rc-probe.ts
 *
 * Reads `REVENUECAT_API_KEY` and `REVENUECAT_PROJECT_ID` (default
 * projf19b75b4) from backend/.env. Prints shapes, enum values and HTTP
 * statuses only: never the key, never a customer's attributes (an e-mail
 * can be there), customer ids cut to their first characters.
 *
 * It writes nothing that exists: the transfer and the deletion it tries
 * name customers that do not exist (`rc-probe-…`), to learn whether the
 * key may do them (404 = allowed, 403 = not).
 */
import 'dotenv/config';

const KEY = process.env.REVENUECAT_API_KEY ?? '';
const PROJECT = process.env.REVENUECAT_PROJECT_ID || 'projf19b75b4';
const BASE = `https://api.revenuecat.com/v2/projects/${PROJECT}`;
const MAX_CUSTOMERS = Number(process.argv[2] ?? 60);

if (!KEY) {
  console.error('REVENUECAT_API_KEY is not set (backend/.env).');
  process.exit(1);
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const short = (id: unknown) => (typeof id === 'string' ? `${id.slice(0, 6)}…` : String(id));

type Answer = { status: number; body: any };
async function call(method: string, path: string, body?: unknown): Promise<Answer> {
  await sleep(160); // 480 requests a minute at most for customer information
  const res = await fetch(path.startsWith('http') ? path : `${BASE}${path}`, {
    method,
    headers: { Authorization: `Bearer ${KEY}`, ...(body ? { 'Content-Type': 'application/json' } : {}) },
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(10_000),
  });
  const text = await res.text();
  let parsed: any = text;
  try { parsed = JSON.parse(text); } catch { /* kept as text */ }
  return { status: res.status, body: parsed };
}

const values = new Map<string, Set<string>>();
const note = (field: string, value: unknown) => {
  if (!values.has(field)) values.set(field, new Set());
  values.get(field)!.add(JSON.stringify(value));
};

/** An object's shape: its keys, nested lists and objects by their keys. */
function shape(o: unknown, depth = 0): unknown {
  if (Array.isArray(o)) return o.length === 0 ? [] : [shape(o[0], depth + 1)];
  if (o === null || typeof o !== 'object') return typeof o;
  if (depth > 3) return '{…}';
  return Object.fromEntries(Object.entries(o).filter(([k]) => k !== 'attributes').map(([k, v]) => [k, shape(v, depth + 1)]));
}

async function main() {
  console.log(`Project ${PROJECT}, key of ${KEY.length} characters.\n`);

  // 1. Customers of the project.
  const customers: any[] = [];
  let next: string | null = `/customers?limit=20`;
  let first: Answer | null = null;
  while (next && customers.length < MAX_CUSTOMERS) {
    const page = await call('GET', next.startsWith('/v2/') ? `https://api.revenuecat.com${next}` : next);
    first ??= page;
    if (page.status !== 200) break;
    customers.push(...(page.body.items ?? []));
    next = page.body.next_page ?? null;
  }
  console.log(`GET /customers → ${first?.status}; ${customers.length} read; list keys ${JSON.stringify(Object.keys(first?.body ?? {}))}`);
  if (customers[0]) console.log(`customer shape: ${JSON.stringify(shape(customers[0]))}`);
  const idKinds = new Map<string, number>();
  for (const c of customers) {
    const kind = /^[0-9a-f-]{36}$/i.test(c.id) ? 'uuid' : String(c.id).startsWith('$RCAnonymousID') ? 'anonymous' : 'other';
    idKinds.set(kind, (idKinds.get(kind) ?? 0) + 1);
  }
  console.log(`customer ids: ${JSON.stringify(Object.fromEntries(idKinds))}\n`);

  // 2. Their subscriptions and purchases, without and with an environment.
  let sub: any = null;
  let purchase: any = null;
  let sandboxSub: any = null;
  let differs = 0;
  for (const c of customers) {
    const id = encodeURIComponent(c.id);
    const subs = await call('GET', `/customers/${id}/subscriptions`);
    const buys = await call('GET', `/customers/${id}/purchases`);
    note('customer subscriptions status', subs.status);
    note('customer purchases status', buys.status);
    for (const s of subs.body?.items ?? []) {
      // A renewed subscription first: its earlier transaction ids are what a search must still find.
      if (!sub || (s.current_period_starts_at > s.starts_at && !(sub.current_period_starts_at > sub.starts_at))) sub = s;
      if (s.environment === 'sandbox') sandboxSub ??= s;
      for (const f of ['environment', 'ownership', 'status', 'store', 'gives_access', 'auto_renewal_status']) note(`subscription.${f}`, s[f]);
      note('subscription.product_id prefix', String(s.product_id).slice(0, 4));
      for (const e of s.entitlements?.items ?? []) note('subscription entitlement lookup_key', e.lookup_key);
      if (s.customer_id !== s.original_customer_id) differs++;
    }
    for (const p of buys.body?.items ?? []) {
      purchase ??= p;
      for (const f of ['environment', 'ownership', 'status', 'store']) note(`purchase.${f}`, p[f]);
      for (const e of p.entitlements?.items ?? []) note('purchase entitlement lookup_key', e.lookup_key);
      if (p.customer_id !== p.original_customer_id) differs++;
    }
    if ((subs.body?.items?.length ?? 0) + (buys.body?.items?.length ?? 0) > 0) {
      const sandbox = await call('GET', `/customers/${id}/subscriptions?environment=sandbox`);
      const production = await call('GET', `/customers/${id}/subscriptions?environment=production`);
      note('subscriptions per env (none/sandbox/production)', [subs.body?.items?.length, sandbox.body?.items?.length, production.body?.items?.length]);
    }
  }
  console.log(`subscriptions/purchases whose customer_id ≠ original_customer_id: ${differs}`);
  if (sub) console.log(`subscription shape: ${JSON.stringify(shape(sub))}`);
  if (purchase) console.log(`purchase shape: ${JSON.stringify(shape(purchase))}`);

  // 3. Searches: by the latest store id, by an earlier one, by nothing known.
  if (sub) {
    const found = await call('GET', `/subscriptions?store_subscription_identifier=${encodeURIComponent(sub.store_subscription_identifier)}`);
    console.log(`\nsearch subscription by its latest store id → ${found.status}, ${found.body?.items?.length} item(s), same id: ${found.body?.items?.[0]?.id === sub.id}, list keys ${JSON.stringify(Object.keys(found.body ?? {}))}`);
    const txs = await call('GET', `/subscriptions/${sub.id}/transactions`);
    console.log(`GET /subscriptions/{id}/transactions → ${txs.status}; ${txs.body?.items?.length ?? '-'} item(s); shape ${JSON.stringify(shape(txs.body?.items?.[0] ?? txs.body))}`);
    const ids = (txs.body?.items ?? []).map((t: any) => t.id).filter(Boolean);
    console.log(`latest store id among the transaction ids: ${ids.includes(sub.store_subscription_identifier)}; renewed: ${sub.current_period_starts_at > sub.starts_at}`);
    const earlier = ids.find((t: string) => t !== sub.store_subscription_identifier);
    if (earlier) {
      const byEarlier = await call('GET', `/subscriptions?store_subscription_identifier=${encodeURIComponent(earlier)}`);
      console.log(`search by an earlier transaction id → ${byEarlier.status}, ${byEarlier.body?.items?.length} item(s), same subscription: ${byEarlier.body?.items?.[0]?.id === sub.id}`);
    } else {
      console.log('no earlier transaction id found on that subscription (one period only?)');
    }
    const product = await call('GET', `/products/${encodeURIComponent(sub.product_id)}`);
    console.log(`GET /products/{id} → ${product.status}; ${product.status === 200 ? `store_identifier ${JSON.stringify(product.body.store_identifier)}, app_id ${short(product.body.app_id)}, type ${product.body.type}` : JSON.stringify(product.body)}`);
  }
  if (sandboxSub) console.log(`a sandbox subscription exists (store ${sandboxSub.store}, gives_access ${sandboxSub.gives_access})`);
  if (purchase) {
    const found = await call('GET', `/purchases?store_purchase_identifier=${encodeURIComponent(purchase.store_purchase_identifier)}`);
    console.log(`search purchase by its store id → ${found.status}, ${found.body?.items?.length} item(s), same id: ${found.body?.items?.[0]?.id === purchase.id}`);
  }
  const none = await call('GET', `/subscriptions?store_subscription_identifier=rc-probe-${Date.now()}`);
  console.log(`search subscription by an unknown id → ${none.status}: ${JSON.stringify(none.body)}`);
  const nonePurchase = await call('GET', `/purchases?store_purchase_identifier=rc-probe-${Date.now()}`);
  console.log(`search purchase by an unknown id → ${nonePurchase.status}: ${JSON.stringify(nonePurchase.body)}`);

  // 4. A customer that does not exist; the apps of the project.
  const ghost = `rc-probe-${Date.now()}`;
  const missing = await call('GET', `/customers/${ghost}`);
  console.log(`\nGET /customers/{unknown} → ${missing.status}: ${JSON.stringify(missing.body)}`);
  const missingSubs = await call('GET', `/customers/${ghost}/subscriptions`);
  console.log(`GET /customers/{unknown}/subscriptions → ${missingSubs.status}: ${JSON.stringify(missingSubs.body)}`);
  const apps = await call('GET', `/apps`);
  console.log(`GET /apps → ${apps.status}; ${apps.status === 200 ? JSON.stringify((apps.body.items ?? []).map((a: any) => ({ id: short(a.id), type: a.type }))) : JSON.stringify(apps.body)}`);

  // 5. What the key may write, on customers that do not exist.
  const transfer = await call('POST', `/customers/${ghost}/actions/transfer`, { target_customer_id: `${ghost}-b` });
  console.log(`\nPOST transfer between two unknown customers → ${transfer.status}: ${JSON.stringify(transfer.body)}`);
  const del = await call('DELETE', `/customers/${ghost}`);
  console.log(`DELETE an unknown customer → ${del.status}: ${JSON.stringify(del.body)}`);
  const bad = await fetch(`${BASE}/customers?limit=1`, { headers: { Authorization: 'Bearer sk_not_a_key' } });
  console.log(`a wrong key → ${bad.status}: ${await bad.text()}`);

  console.log('\nValues seen:');
  for (const [field, set] of values) console.log(`  ${field}: ${[...set].join(', ')}`);
}

main().catch((err) => {
  console.error('Probe failed:', err);
  process.exit(1);
});
