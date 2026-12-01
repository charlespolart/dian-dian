import assert from 'node:assert/strict';
import { test } from 'node:test';
import { decide, doubleOf, takeBackPlan, type Facts, type Row } from './purchases.js';
import type { RcItem, RcLookup } from './revenuecat.js';

const ME = 'aaaaaaaa-0000-4000-8000-000000000001';
const OTHER = 'aaaaaaaa-0000-4000-8000-000000000002';
const GONE = 'aaaaaaaa-0000-4000-8000-000000000003'; // absorbed into ME
const NOW = new Date('2026-11-30T12:00:00Z');
const FUTURE = Date.parse('2027-11-30T12:00:00Z');

const item = (over: Partial<RcItem> = {}): RcItem => ({
  rcId: 'sub1', kind: 'subscription', customerId: ME, originalCustomerId: ME,
  store: 'apple', storeId: 'T2', productRcId: 'prod1', productStoreId: 'premium_yearly', appId: null,
  givesAccess: true, status: 'active', startedAt: new Date('2026-11-30T11:59:00Z'), endsAt: new Date(FUTURE), renews: true,
  ownership: 'purchased', environment: 'production', managementUrl: 'https://apps.apple.com/account/subscriptions',
  ...over,
});

const row = (over: Partial<Row> = {}): Row => ({
  id: 'r1', userId: ME, rcId: 'sub1', originalTransactionId: 'T1', latestTransactionId: 'T2', store: 'apple',
  active: true, expiresAt: FUTURE, ownership: 'purchased', boughtBy: ME, boughtSessionId: null, previousUserId: null, heldSince: null,
  version: '2026-11-30 10:00:00.123456+00', createdAt: '2026-11-01 10:00:00+00',
  ...over,
});

const facts = (over: Partial<Facts> = {}): Facts => ({
  me: ME, held: [], originals: new Map(), rows: [], lookups: new Map(),
  owners: new Map([[ME, ME], [OTHER, OTHER], [GONE, ME]]),
  kinds: new Map([[ME, 'invisible'], [OTHER, 'attached']]),
  now: NOW,
  ...over,
});

const found = (f: Partial<RcItem> | null, ok = true): RcLookup => (ok ? { ok: true, found: f === null ? null : item(f) } : { ok: false, reason: 'unreachable' });

test('a purchase RevenueCat gives the account and we never saw is created on it', () => {
  const d = decide(facts({ held: [item({ storeId: 'T5' })], originals: new Map([['sub1', 'T1']]) }));
  assert.deepEqual(d.ops.map((o) => [o.op, o.op === 'create' ? [o.original, o.product, o.boughtBy] : null]), [['create', ['T1', 'premium_yearly', ME]]]);
  assert.deepEqual(d.found, [{ rcId: 'sub1', store: 'apple', product: 'premium_yearly', cameFrom: 'none', alreadyOwned: false }]);
});

test('without its first transaction, a new row keeps the latest id; an unknown product its RevenueCat id', () => {
  const d = decide(facts({ held: [item({ storeId: 'T5', productStoreId: null })] }));
  const op = d.ops[0];
  assert.equal(op.op, 'create');
  if (op.op !== 'create') return;
  assert.deepEqual([op.original, op.product], ['T5', 'prod1']);
});

test('who bought it: our account behind RevenueCat\'s original customer, an absorbed one standing for the one that took it, else nobody', () => {
  const by = (originalCustomerId: string) => {
    const op = decide(facts({ held: [item({ originalCustomerId })] })).ops[0];
    return op.op === 'create' ? op.boughtBy : 'no create';
  };
  assert.equal(by(OTHER), OTHER);
  assert.equal(by(GONE), ME);
  assert.equal(by('$RCAnonymousID:abc'), null);
});

test('a purchase already here and in step with RevenueCat changes nothing', () => {
  const d = decide(facts({ held: [item()], rows: [row()] }));
  assert.deepEqual(d.ops, []);
  assert.deepEqual(d.found.map((f) => f.cameFrom), ['here']);
});

test('a purchase here is brought in step: renewed, back after an end, learnt by its transaction ids', () => {
  const renewed = decide(facts({ held: [item({ storeId: 'T3' })], rows: [row({ expiresAt: Date.parse('2026-12-01T00:00:00Z') })] }));
  assert.deepEqual(renewed.ops.map((o) => o.op), ['take']);
  const back = decide(facts({ held: [item()], rows: [row({ active: false })] }));
  assert.deepEqual(back.ops.map((o) => o.op), ['take']);
  // A row of the webhook, which knows only the store's ids, is found by them and learns RevenueCat's id.
  const byLatest = decide(facts({ held: [item()], rows: [row({ rcId: null })] }));
  assert.deepEqual(byLatest.ops.map((o) => o.op), ['take']);
  const byOriginal = decide(facts({ held: [item({ storeId: 'T9' })], originals: new Map([['sub1', 'T1']]), rows: [row({ rcId: null, latestTransactionId: null })] }));
  assert.deepEqual(byOriginal.ops.map((o) => o.op), ['take']);
  assert.deepEqual(byOriginal.found.map((f) => f.cameFrom), ['here']);
});

test('a purchase RevenueCat gives the account, held by another of ours, moves here and says from what kind of account', () => {
  const d = decide(facts({ held: [item({ originalCustomerId: OTHER, startedAt: new Date('2026-01-01T00:00:00Z') })], rows: [row({ userId: OTHER })] }));
  assert.deepEqual(d.ops.map((o) => [o.op, o.op === 'take' ? o.row.userId : null]), [['take', OTHER]]);
  assert.deepEqual(d.found, [{ rcId: 'sub1', store: 'apple', product: 'premium_yearly', cameFrom: 'attached', alreadyOwned: true }]);
});

test('a purchase the webhook moved here a moment ago still says where it was (case 34; review of lot 4, minor 4)', () => {
  const justMoved = row({ previousUserId: OTHER, heldSince: NOW.getTime() - 60_000 });
  assert.deepEqual(decide(facts({ held: [item()], rows: [justMoved] })).found.map((f) => [f.cameFrom, f.alreadyOwned]), [['attached', true]]);
  const longAgo = row({ previousUserId: OTHER, heldSince: NOW.getTime() - 2 * 60 * 60 * 1000 });
  assert.deepEqual(decide(facts({ held: [item()], rows: [longAgo] })).found.map((f) => f.cameFrom), ['here'], 'held here for hours: here');
  const gone = row({ previousUserId: 'aaaaaaaa-0000-4000-8000-000000000009', heldSince: NOW.getTime() - 60_000 });
  assert.deepEqual(decide(facts({ held: [item()], rows: [gone] })).found.map((f) => f.cameFrom), ['here'], 'an account that no longer exists says nothing');
});

test('already owned (case 31): moved from elsewhere, bought under another customer, or bought more than an hour ago', () => {
  const owned = (over: Partial<RcItem>, rows: Row[] = []) => decide(facts({ held: [item(over)], rows })).found[0].alreadyOwned;
  assert.equal(owned({}), false, 'bought a minute ago by this account');
  assert.equal(owned({}, [row()]), false, 'its webhook came first: still a new purchase');
  assert.equal(owned({ originalCustomerId: '$RCAnonymousID:x' }), true);
  assert.equal(owned({ originalCustomerId: GONE }), false, 'an account absorbed into this one is this one');
  assert.equal(owned({ startedAt: new Date('2026-11-30T10:00:00Z') }), true);
  assert.equal(owned({}, [row({ userId: OTHER })]), true);
});

test('two rows of one purchase are made one: the row with the true original id stays', () => {
  const webhookRow = row({ id: 'r1', rcId: null, originalTransactionId: 'T1', latestTransactionId: 'T1', createdAt: '2026-11-02 00:00:00+00' });
  const restoredRow = row({ id: 'r2', rcId: 'sub1', originalTransactionId: 'T2', latestTransactionId: 'T2', createdAt: '2026-11-01 00:00:00+00' });
  const d = decide(facts({ held: [item({ storeId: 'T2' })], originals: new Map([['sub1', 'T1']]), rows: [restoredRow, webhookRow] }));
  assert.deepEqual(d.ops.map((o) => (o.op === 'merge' ? ['merge', o.keep.id, o.drop.id] : [o.op, 'row' in o ? o.row.id : null])), [['merge', 'r1', 'r2'], ['take', 'r1']]);
});

test('without the true original, the row that knows RevenueCat\'s id stays, else the oldest', () => {
  const a = row({ id: 'a', rcId: null, originalTransactionId: 'T1', createdAt: '2026-11-01 00:00:00+00' });
  const b = row({ id: 'b', rcId: 'sub1', originalTransactionId: 'T2', createdAt: '2026-11-05 00:00:00+00' });
  const c = row({ id: 'c', rcId: null, originalTransactionId: 'T3', latestTransactionId: 'T2', createdAt: '2026-11-03 00:00:00+00' });
  const keepOf = (rows: Row[]) => decide(facts({ held: [item()], rows })).ops.filter((o) => o.op === 'merge').map((o) => (o.op === 'merge' ? o.keep.id : ''));
  assert.deepEqual(keepOf([a, b]), ['b']);
  assert.deepEqual(keepOf([c, a]), ['a']);
});

test('a row here that RevenueCat no longer gives: moved to the account of ours that holds it', () => {
  const d = decide(facts({ rows: [row()], lookups: new Map([['r1', found({ customerId: OTHER })]]) }));
  assert.deepEqual(d.ops.map((o) => [o.op, o.op === 'move' ? o.to : null]), [['move', OTHER]]);
});

test('…kept when it holds it itself, or an account it absorbed does, or the holder is not ours', () => {
  for (const [customerId, why] of [[ME, 'here'], [GONE, 'here'], ['$RCAnonymousID:x', 'holder_not_ours'], ['someone-purged', 'holder_not_ours']] as const) {
    const d = decide(facts({ rows: [row()], lookups: new Map([['r1', found({ customerId })]]) }));
    assert.deepEqual(d.ops.filter((o) => o.op !== 'learn'), [], customerId);
    assert.deepEqual(d.kept, [{ rowId: 'r1', why }], customerId);
  }
});

test('…kept when RevenueCat cannot find it or does not answer: never ended on an absence', () => {
  const missing = decide(facts({ rows: [row()], lookups: new Map([['r1', found(null)]]) }));
  assert.deepEqual([missing.ops, missing.kept], [[], [{ rowId: 'r1', why: 'not_found' }]]);
  const silent = decide(facts({ rows: [row()], lookups: new Map([['r1', found(null, false)]]) }));
  assert.deepEqual([silent.ops, silent.kept], [[], [{ rowId: 'r1', why: 'no_answer' }]]);
  const unasked = decide(facts({ rows: [row()] }));
  assert.deepEqual([unasked.ops, unasked.kept], [[], [{ rowId: 'r1', why: 'no_answer' }]]);
});

test('…ended when RevenueCat finds it and it gives no access any more; a refund is said', () => {
  const expired = decide(facts({ rows: [row()], lookups: new Map([['r1', found({ givesAccess: false, status: 'expired' })]]) }));
  assert.deepEqual(expired.ops.map((o) => (o.op === 'end' ? ['end', o.refunded] : [o.op])), [['end', false]]);
  const refunded = decide(facts({ rows: [row({ rcId: 'pur1' })], lookups: new Map([['r1', found({ rcId: 'pur1', kind: 'purchase', givesAccess: false, status: 'refunded' })]]) }));
  assert.deepEqual(refunded.ops.map((o) => (o.op === 'end' ? ['end', o.refunded] : [o.op])), [['end', true]]);
});

test('a row kept where it is learns RevenueCat\'s id from the search', () => {
  const d = decide(facts({ rows: [row({ rcId: null })], lookups: new Map([['r1', found({ customerId: '$RCAnonymousID:x' })]]) }));
  assert.deepEqual(d.ops.map((o) => o.op), ['learn']);
});

test('a row the search finds under another row\'s RevenueCat id: the two are made one first', () => {
  const mine = row({ id: 'r1', rcId: null, originalTransactionId: 'T1', latestTransactionId: 'T1' });
  const theirs = row({ id: 'r2', userId: OTHER, rcId: 'sub1', originalTransactionId: 'T7', latestTransactionId: 'T7', createdAt: '2026-11-20 00:00:00+00' });
  const d = decide(facts({ rows: [mine, theirs], lookups: new Map([['r1', found({ customerId: OTHER })]]), originals: new Map([['sub1', 'T1']]) }));
  assert.deepEqual(d.ops.map((o) => (o.op === 'merge' ? ['merge', o.keep.id, o.drop.id] : [o.op, o.op === 'move' ? o.to : null])), [['merge', 'r1', 'r2'], ['move', OTHER]]);
});

test('an item here that gives no access ends the row here, and touches nobody else\'s', () => {
  const here = decide(facts({ held: [item({ givesAccess: false, status: 'expired' })], rows: [row()] }));
  assert.deepEqual(here.ops.map((o) => o.op), ['end']);
  assert.deepEqual(here.found, []);
  const elsewhere = decide(facts({ held: [item({ givesAccess: false, status: 'expired' })], rows: [row({ userId: OTHER })] }));
  assert.deepEqual(elsewhere.ops, []);
  const unknown = decide(facts({ held: [item({ givesAccess: false })] }));
  assert.deepEqual(unknown.ops, []);
});

test('the purchase that is one too many (case 26)', () => {
  const lifetime = item({ rcId: 'pur1', kind: 'purchase', endsAt: null, renews: false, productStoreId: 'premium_lifetime', managementUrl: null, store: 'google' });
  const monthly = item({ rcId: 'sub2', productStoreId: 'premium_monthly', endsAt: new Date('2026-12-15T00:00:00Z') });
  const yearly = item({ rcId: 'sub1', endsAt: new Date(FUTURE) });
  assert.deepEqual(doubleOf([lifetime, yearly]), { store: 'apple', product: 'premium_yearly', cancelUrl: 'https://apps.apple.com/account/subscriptions' });
  assert.deepEqual(doubleOf([yearly, monthly])?.product, 'premium_monthly', 'between two subscriptions, the one renewing first');
  assert.equal(doubleOf([lifetime, { ...lifetime, rcId: 'pur2' }]), null, 'a lifetime too many cannot be cancelled');
  assert.equal(doubleOf([yearly]), null);
  assert.equal(doubleOf([lifetime, { ...yearly, renews: false }]), null, 'a subscription that no longer renews is over soon');
  assert.equal(doubleOf([lifetime, { ...yearly, ownership: 'family_shared' }]), null, 'a family member\'s share is not theirs to cancel');
  assert.equal(doubleOf([lifetime, { ...yearly, givesAccess: false }]), null);
  // A Google subscription without its link gets the store's page.
  assert.equal(doubleOf([lifetime, { ...monthly, store: 'google', managementUrl: null }])?.cancelUrl, 'https://play.google.com/store/account/subscriptions');
});

// « Reprendre mon Premium » (case 44): what the transfer may take from the account holding the purchase
// (focused review of 8249de3).
const apple = item({ rcId: 'pur1', kind: 'purchase', store: 'apple', storeId: 'TA', appId: 'appA', ownership: 'purchased' });
const own = (rcId: string, store: string, appId: string | null) => ({ rcId, store, appId });
const appsOk = { ok: true as const, byStore: new Map([['apple', 'appA'], ['google', 'appG']]) };

test('take back: restricted to the purchase\'s app; the holder\'s purchase in the other store stays', () => {
  assert.deepEqual(takeBackPlan(apple, [own('pur1', 'apple', 'appA'), own('pur9', 'google', 'appG')], appsOk), { refuse: false, appIds: ['appA'] });
});

test('take back: refused when the holder has another purchase in that app, or one whose app is unknown in that store', () => {
  assert.deepEqual(takeBackPlan(apple, [own('pur1', 'apple', 'appA'), own('sub2', 'apple', 'appA')], appsOk), { refuse: true });
  assert.deepEqual(takeBackPlan(apple, [own('pur1', 'apple', 'appA'), own('sub2', 'apple', null)], appsOk), { refuse: true });
  assert.deepEqual(takeBackPlan(apple, [own('pur1', 'apple', 'appA'), own('', 'unknown', null)], appsOk), { refuse: true }, 'an object RevenueCat gives without store');
});

test('take back: without the apps (a key that may not read them), only when the holder holds nothing else at all', () => {
  const forbidden = { ok: false as const, reason: 'forbidden' as const };
  const plain = { ...apple, appId: null };
  assert.deepEqual(takeBackPlan(plain, [own('pur1', 'apple', null), own('pur9', 'google', null)], forbidden), { refuse: true });
  assert.deepEqual(takeBackPlan(plain, [own('pur1', 'apple', null)], forbidden), { refuse: false });
  assert.deepEqual(takeBackPlan(plain, [own('pur1', 'apple', null)], { ok: false, reason: 'off' }), { refuse: false });
});

test('take back: RevenueCat silent on the apps refuses (never a wider transfer for a failure of the moment)', () => {
  assert.deepEqual(takeBackPlan(apple, [own('pur1', 'apple', 'appA')], { ok: false, reason: 'unreachable' }), { refuse: true });
});

test('take back: the purchase\'s own app first; a store with no single app falls back to the old rule', () => {
  const twoApple = { ok: true as const, byStore: new Map([['google', 'appG']]) };
  assert.deepEqual(takeBackPlan(apple, [own('pur1', 'apple', 'appA')], twoApple), { refuse: false, appIds: ['appA'] }, 'its product names its app');
  const plain = { ...apple, appId: null };
  assert.deepEqual(takeBackPlan(plain, [own('pur1', 'apple', null), own('pur9', 'google', 'appG')], twoApple), { refuse: true }, 'no app known for it: nothing else at all');
});

test('take back: never a purchase shared by Family Sharing', () => {
  assert.deepEqual(takeBackPlan({ ...apple, ownership: 'family_shared' }, [own('pur1', 'apple', 'appA')], appsOk), { refuse: true });
});

test('take back: the holder\'s purchase in another app of the same store (a Mac app) stays, the transfer being restricted', () => {
  assert.deepEqual(takeBackPlan(apple, [own('pur1', 'apple', 'appA'), own('pur5', 'apple', 'appM')], appsOk), { refuse: false, appIds: ['appA'] });
});
