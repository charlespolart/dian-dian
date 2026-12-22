/**
 * End-to-end smoke test against a RUNNING backend (default http://localhost:3001).
 * Registers a throwaway user, exercises the data routes (including the new
 * bootstrap / stats / reorder endpoints and the month validation fix), then
 * deletes the account. Exits non-zero on the first failed assertion.
 *
 * Run: cd backend && npx tsx scripts/smoke.ts
 *      SMOKE_BASE=https://diandian.overridedev.com npx tsx scripts/smoke.ts
 *
 * The RevenueCat webhook checks post made-up purchase events, and read and
 * write the database directly. They only run when the server under test AND
 * the database of DATABASE_URL are on this machine (localhost), and after
 * checking that this database is the server's; against anything else they
 * are skipped. They need the server's REVENUECAT_WEBHOOK_SECRET in this
 * process too:
 *      REVENUECAT_WEBHOOK_SECRET=local-smoke npm run dev
 *      REVENUECAT_WEBHOOK_SECRET=local-smoke npx tsx scripts/smoke.ts
 *
 * Two switches are checked against a second server, on the same database:
 * SMOKE_RESTORE_OFF_BASE (started with RESTORE_KEYS=off) and
 * SMOKE_RESTORE_INVISIBLE_OFF_BASE (started with RESTORE_KEYS_INVISIBLE=off).
 */
import 'dotenv/config';
import assert from 'node:assert/strict';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import postgres from 'postgres';
import WebSocket from 'ws';
import { envFlag } from '../src/lib/envFlag.js';
import { isLoopbackDatabase, isLoopbackUrl } from '../src/lib/loopback.js';
import { APP_HOST, CONTACT_EMAIL, LANDING_ORIGIN } from '../src/lib/siteHosts.js';
import { softwareRestoreKey, type SoftwareRestoreKey } from '../src/lib/softwareRestoreKey.js';

const BASE = process.env.SMOKE_BASE ?? 'http://localhost:3001';
// What no route shows (the raw purchase events, the columns of a product
// event) is read straight from the database, and made-up purchases are
// posted to the webhook: only when the server and the database are both on
// this machine. Decided from where they are, not from which variables are
// set: a production address in SMOKE_BASE or in DATABASE_URL turns it off.
const local = isLoopbackUrl(BASE) && isLoopbackDatabase(process.env.DATABASE_URL);
const sql = local ? postgres(process.env.DATABASE_URL!, { max: 1 }) : null;
/** Its own connection: it looks while `sql`'s one may be held by a transaction left open (`holdOpen`). */
const lockProbe = local ? postgres(process.env.DATABASE_URL!, { max: 1 }) : null;
const webhookSecret = local ? process.env.REVENUECAT_WEBHOOK_SECRET : undefined;
// The version this checkout would run; only compared against the server when
// the server IS this checkout (local dev, CI) — not when SMOKE_BASE points at prod.
const localVersion = (JSON.parse(readFileSync(new URL('../package.json', import.meta.url), 'utf8')) as { version: string }).version;
const password = 'Smoke-password-123';
let access = '';
let refresh = '';

// eslint-disable-next-line @typescript-eslint/no-explicit-any
type Json = any;

async function call(method: string, path: string, body?: unknown, auth = true): Promise<{ status: number; json: Json }> {
  const res = await fetch(`${BASE}${path}`, {
    method,
    headers: {
      'Content-Type': 'application/json',
      ...(auth && access ? { Authorization: `Bearer ${access}` } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let json: Json = null;
  try { json = JSON.parse(text); } catch { /* non-JSON body */ }
  return { status: res.status, json };
}

/** A network address of its own, so that per-address limits never meet between runs. */
const someNet = () => `10.${Math.floor(Math.random() * 250)}.${Math.floor(Math.random() * 250)}.${Math.floor(Math.random() * 250)}`;

/** A POST without a session, from [from] (a fresh address by default). */
async function postJson(path: string, body: unknown, headers: Record<string, string> = {}, from = someNet()): Promise<{ status: number; json: Json }> {
  const res = await fetch(`${BASE}${path}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': from, ...headers },
    body: JSON.stringify(body),
  });
  const text = await res.text();
  let json: Json = null;
  try { json = JSON.parse(text); } catch { /* non-JSON body */ }
  return { status: res.status, json };
}

/**
 * An invisible account, made as the app makes it (chantier 9). Since lot 2
 * no account is created by address and password: the suite's accounts are
 * invisible unless the address is the point.
 */
async function newInvisible(): Promise<{ id: string; key: string; json: Json }> {
  const id = randomUUID();
  const key = randomBytes(32).toString('base64url');
  const r = await postJson('/api/auth/invisible', { id, key });
  assert.equal(r.status, 201, `invisible: ${JSON.stringify(r.json)}`);
  return { id, key, json: r.json };
}

/** Local only: writes the code the server would have e-mailed to [address]. */
async function knownCode(address: string, code: string): Promise<void> {
  const { codeDigest } = await import('../src/lib/codeDigest.js');
  await sql!`insert into email_codes (address, code_digest, attempts, expires_at)
    values (${address}, ${codeDigest(address, code)}, 0, now() + interval '10 minutes')
    on conflict (address) do update set code_digest = excluded.code_digest, attempts = 0, expires_at = excluded.expires_at,
      used_at = null, request_id = null, user_id = null, session_id = null, created = null, password_notice = null`;
}

/** Local only: signs in to [address] by code (the account is created when it has none). */
async function codeSignIn(address: string): Promise<Json> {
  await knownCode(address, '123456');
  const r = await postJson('/api/auth/email/verify', { email: address, code: '123456', requestId: randomUUID() });
  assert.ok(r.status === 200 || r.status === 201, `verify: ${JSON.stringify(r.json)}`);
  return r.json;
}

/**
 * Local only: a transaction held open until released — a closing that has
 * not committed yet. Returns the release, which commits it.
 */
async function holdOpen(work: (tx: postgres.Sql) => Promise<void>): Promise<() => Promise<void>> {
  let release = () => {};
  const gate = new Promise<void>((resolve) => { release = resolve; });
  let ready = () => {};
  const isReady = new Promise<void>((resolve) => { ready = resolve; });
  const done = sql!.begin(async (held) => {
    await work(held as unknown as postgres.Sql);
    ready();
    await gate;
  });
  await isReady;
  return async () => { release(); await done; };
}

/**
 * Local only: until [waiting] requests of the server under test wait for a
 * row lock (at most 10 s): the moment a held closing may commit, on a fast machine as
 * on a slow one (review of the out-of-lot batch, M12). Without a fix the
 * request may never wait: then the check after it says what went wrong.
 */
async function untilALockWaits(waiting = 1): Promise<void> {
  for (const end = Date.now() + 10_000; Date.now() < end;) {
    const [{ n }] = await lockProbe!`select count(*)::int as n from pg_stat_activity where wait_event_type = 'Lock' and datname = current_database()`;
    if (n >= waiting) return;
    await new Promise((resolve) => setTimeout(resolve, 25));
  }
}

/** Local only: gives [address]'s account a password, as an account of today has. */
async function givePassword(address: string, pwd: string): Promise<void> {
  const argon2 = (await import('argon2')).default;
  await sql!`update users set password_hash = ${await argon2.hash(pwd, { type: argon2.argon2id })} where email = ${address}`;
}

/**
 * The restore key an Android makes for [session] (chantier 9, lot 6): the
 * phone that holds it — [phone] when one is given (it then replaces the key
 * that phone held).
 */
async function restoreKeyOf(session: { accessToken: string; refreshToken: string }, phone: SoftwareRestoreKey = softwareRestoreKey()): Promise<SoftwareRestoreKey> {
  const headers = { Authorization: `Bearer ${session.accessToken}`, 'X-Device': 'android' };
  const asked = await postJson('/api/auth/restore-key/options', {}, headers);
  assert.equal(asked.status, 200, `restore-key/options: ${JSON.stringify(asked.json)}`);
  const made = await postJson('/api/auth/restore-key', { response: JSON.parse(phone.create(JSON.stringify(asked.json.options))), refreshToken: session.refreshToken }, headers);
  assert.deepEqual([made.status, made.json], [200, { ok: true }], 'restore-key');
  return phone;
}

/** What a phone without a session gets when it asks to be opened by the restore key it holds. */
async function restoreBy(phone: SoftwareRestoreKey, extra: Record<string, unknown> = {}): Promise<{ status: number; json: Json }> {
  const asked = await postJson('/api/auth/restore/options', {}, { 'X-Device': 'android' });
  assert.equal(asked.status, 200, `restore/options: ${JSON.stringify(asked.json)}`);
  const response = phone.get(JSON.stringify(asked.json.options));
  assert.ok(response, 'the phone holds a key');
  return postJson('/api/auth/restore', { response: JSON.parse(response), requestId: randomUUID(), ...extra }, { 'X-Device': 'android' });
}

/** Posts one RevenueCat event to the webhook; `authorization: null` sends none. */
async function webhook(event: Record<string, unknown>, authorization: string | null = webhookSecret ?? null): Promise<number> {
  const res = await fetch(`${BASE}/api/purchase/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...(authorization ? { Authorization: authorization } : {}) },
    body: JSON.stringify({ api_version: '1.0', event }),
  });
  return res.status;
}

async function main() {
  // --- health reports the running version (deploy-prod.sh waits on it) ----
  let r = await call('GET', '/api/health', undefined, false);
  assert.equal(r.status, 200);
  assert.equal(r.json.ok, true);
  assert.equal(typeof r.json.version, 'string', 'health reports a version');
  if (!process.env.SMOKE_BASE) assert.equal(r.json.version, localVersion, 'health version matches package.json');

  // --- the suite's account: an invisible one (chantier 9) -------------------
  const main = await newInvisible();
  r = { status: 201, json: main.json };
  access = r.json.accessToken; refresh = r.json.refreshToken;
  const userId: string = r.json.userId;
  assert.equal(userId, main.id, 'the account is created under the id the phone chose');
  if (sql) {
    // The database read below must be the one the server writes to.
    const [registered] = await sql`select 1 from users where id = ${userId}`;
    assert.ok(registered, 'DATABASE_URL is not the database of the server under test: the account just registered is not in it');
  }

  // --- refresh returns the profile (new) and still the tokens (legacy) ----
  r = await call('POST', '/api/auth/refresh', { refreshToken: refresh }, false);
  assert.equal(r.status, 200, `refresh: ${JSON.stringify(r.json)}`);
  assert.ok(r.json.accessToken && r.json.refreshToken, 'refresh returns a token pair');
  assert.equal(r.json.userId, userId, 'refresh returns userId');
  assert.equal(typeof r.json.premium, 'boolean', 'refresh returns premium');
  assert.equal(typeof r.json.vip, 'boolean', 'refresh returns vip');
  assert.equal(r.json.email, null, 'refresh returns the address: none for an invisible account');
  access = r.json.accessToken; refresh = r.json.refreshToken;

  // --- a session lasts (chantier 10): 18 months, renewed at each use; a ---
  // --- renewal survives a lost answer; a refusal says why -------------------
  {
    const renew = (token: string) => call('POST', '/api/auth/refresh', { refreshToken: token }, false);
    if (sql) {
      const [t] = await sql`select extract(epoch from expires_at - now())::int as left from refresh_tokens where user_id = ${userId} order by created_at desc limit 1`;
      assert.ok(Math.abs(t.left - 548 * 24 * 3600) < 120, `a session lasts 548 days (${t.left} s left)`);
    }
    const r1 = refresh;
    const lost = await renew(r1); // its answer is lost on the way
    assert.equal(lost.status, 200);
    const again = await renew(r1); // the phone tries again with the token it still has
    assert.equal(again.status, 200, `a renewal whose answer was lost can be made again: ${JSON.stringify(again.json)}`);
    assert.notEqual(again.json.refreshToken, lost.json.refreshToken, 'with a new token');
    const unused = await renew(lost.json.refreshToken);
    assert.equal(unused.status, 401, 'the token that never arrived no longer works');
    const r3 = again.json.refreshToken;
    const used = await renew(r3);
    assert.equal(used.status, 200, 'the new one works');
    const stale = await renew(r1);
    assert.equal(stale.status, 401, 'once its successor has served, the old token is refused');
    assert.equal(stale.json.code, 'invalid', '"invalid", never "session_revoked", which means logged out from another device');
    const garbage = await renew('not-a-token');
    assert.equal(garbage.json.code, 'invalid');
    access = used.json.accessToken; refresh = used.json.refreshToken;
  }

  // --- a session has an id, carried by its access tokens and checked at ----
  // --- every request (chantier 9, lot 1) -------------------------------------
  {
    const sidOf = (jwt: string) => JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString()).sid as string | undefined;
    const sid = sidOf(access);
    assert.match(sid ?? '', /^[0-9a-f-]{36}$/, 'the access token names its session');
    const renewed = await call('POST', '/api/auth/refresh', { refreshToken: refresh }, false);
    assert.equal(sidOf(renewed.json.accessToken), sid, 'a renewal keeps the session');
    access = renewed.json.accessToken; refresh = renewed.json.refreshToken;
    if (sql) {
      const [{ n }] = await sql`select count(*)::int as n from sessions where id = ${sid as string}`;
      assert.equal(n, 1, 'one row per session');
    }

    // Logging out closes the whole session: a token left before it (its
    // successor never served) no longer renews anything.
    const other = await postJson('/api/auth/key', { id: main.id, key: main.key });
    const before = other.json.refreshToken as string;
    const after = await call('POST', '/api/auth/refresh', { refreshToken: before }, false);
    const out = await fetch(`${BASE}/api/auth/logout`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${after.json.accessToken}` },
      body: JSON.stringify({ refreshToken: after.json.refreshToken }),
    });
    assert.equal(out.status, 200);
    const left = await call('POST', '/api/auth/refresh', { refreshToken: before }, false);
    assert.equal(left.status, 401, 'the token before the logout renews nothing');
    const gone = await fetch(`${BASE}/api/auth/me`, { headers: { Authorization: `Bearer ${after.json.accessToken}` } });
    assert.equal(gone.status, 401, 'and its access token no longer opens anything, though it has not expired');

    if (sql && process.env.JWT_SECRET) {
      // An access token without a session id (issued before the update) is
      // still accepted until it expires (15 minutes).
      const { SignJWT } = await import('jose');
      const legacy = await new SignJWT({ sub: userId }).setProtectedHeader({ alg: 'HS256' }).setIssuedAt().setExpirationTime('15m')
        .sign(new TextEncoder().encode(process.env.JWT_SECRET));
      const me = await fetch(`${BASE}/api/auth/me`, { headers: { Authorization: `Bearer ${legacy}` } });
      assert.equal(me.status, 200, 'a token without a session id still works');
    }
  }

  // --- no default page since 1.2.0: the app creates the first tracker -------
  r = await call('GET', '/api/pages');
  assert.equal(r.status, 200);
  assert.deepEqual(r.json, [], 'no default page at register');
  r = await call('GET', '/api/bootstrap');
  assert.equal(r.json.activated, false, 'activated: no cell yet');
  r = await call('POST', '/api/pages', { title: 'First', position: 0 });
  assert.equal(r.status, 201);
  const pageId: string = r.json.id;

  // --- second page + single-request reorder --------------------------------
  r = await call('POST', '/api/pages', { title: 'Second', position: 1 });
  assert.equal(r.status, 201);
  const page2: string = r.json.id;
  r = await call('PUT', '/api/pages/reorder', { ids: [page2, pageId] });
  assert.equal(r.status, 200, `reorder: ${JSON.stringify(r.json)}`);
  r = await call('GET', '/api/pages');
  assert.deepEqual(r.json.map((p: Json) => p.id), [page2, pageId], 'reorder applied');

  // --- December is saveable; invalid dates are rejected --------------------
  r = await call('PUT', `/api/cells/${pageId}`, { year: 2026, month: 12, day: 31, color: '#FF0000' });
  assert.equal(r.status, 200, `december: ${JSON.stringify(r.json)}`);
  assert.equal(typeof r.json.createdAt, 'string', 'cells carry createdAt (backend 1.2.0)');
  r = await call('PUT', `/api/cells/${pageId}`, { year: 2026, month: 2, day: 30, color: '#FF0000' });
  assert.equal(r.status, 400, 'feb 30 rejected');
  r = await call('PUT', `/api/cells/${pageId}`, { year: 2024, month: 2, day: 29, color: '#00FF00', comment: 'leap' });
  assert.equal(r.status, 200, 'leap day 2024 accepted');
  r = await call('PUT', `/api/cells/${pageId}`, { year: 2025, month: 2, day: 29, color: '#00FF00' });
  assert.equal(r.status, 400, 'feb 29 2025 rejected');
  r = await call('PUT', `/api/cells/${pageId}`, { year: 2026, month: 13, day: 1, color: '#FF0000' });
  assert.equal(r.status, 400, 'month 13 rejected');
  r = await call('PUT', `/api/cells/${pageId}`, { year: 2026, month: 0, day: 1, color: '#FF0000' });
  assert.equal(r.status, 400, 'month 0 rejected');
  r = await call('DELETE', `/api/cells/${pageId}`, { year: 2026, month: 12, day: 30 });
  assert.equal(r.status, 200, 'delete december (no-op) accepted');

  // --- legend ---------------------------------------------------------------
  r = await call('POST', `/api/legends/${pageId}`, { color: '#FF0000', label: 'Red', position: 0 });
  assert.equal(r.status, 201);

  // --- bootstrap --------------------------------------------------------------
  r = await call('GET', '/api/bootstrap?year=2026');
  assert.equal(r.status, 200, `bootstrap: ${JSON.stringify(r.json)}`);
  assert.equal(r.json.year, 2026);
  assert.equal(r.json.activated, true, 'activated once a cell exists');
  assert.deepEqual(r.json.pages.map((p: Json) => p.id), [page2, pageId], 'bootstrap pages in position order');
  assert.equal(r.json.pages[1].palette, null, 'palette parsed (null)');
  assert.deepEqual(r.json.cells[pageId], [[12, 31, '#FF0000']], 'compact cells for 2026');
  assert.deepEqual(r.json.cells[page2], [], 'empty page present in cells');
  assert.equal(r.json.legends[pageId].length, 1, 'legends grouped by page');
  assert.equal(r.json.legends[pageId][0].label, 'Red');
  assert.deepEqual(r.json.legends[page2], [], 'empty page present in legends');
  r = await call('GET', '/api/bootstrap?year=2024');
  assert.deepEqual(r.json.cells[pageId], [[2, 29, '#00FF00', 'leap']], 'comment as 4th element');
  r = await call('GET', '/api/bootstrap');
  assert.equal(r.json.year, new Date().getFullYear(), 'bootstrap defaults to the current year');
  r = await call('GET', '/api/bootstrap?year=abc');
  assert.equal(r.json.year, new Date().getFullYear(), 'bootstrap ignores a garbage year');

  // --- stats/days ---------------------------------------------------------
  r = await call('GET', '/api/stats/days');
  assert.equal(r.status, 200, `stats/days: ${JSON.stringify(r.json)}`);
  assert.deepEqual(
    [...r.json[pageId]].sort((a: number[], b: number[]) => a[0] - b[0]),
    [[2024, 2, 29], [2026, 12, 31]],
    'all-time dates per page',
  );

  // --- legacy endpoints unchanged ---------------------------------------
  r = await call('GET', `/api/cells/${pageId}?year=2026`);
  assert.equal(r.status, 200);
  assert.equal(r.json.length, 1);
  assert.equal(r.json[0].month, 12);
  assert.equal(r.json[0].pageId, pageId, 'legacy cell payload keeps pageId');
  r = await call('GET', `/api/legends/${pageId}`);
  assert.equal(r.json.length, 1);

  // --- version numbers (chantier 10): every write of today's routes takes a ---
  // --- number from the account's counter; every deletion leaves a trace -----
  // Today's routes are what apps 1.4.0 use: their writes must count as
  // changes for the offline rule ("the server wins").
  if (sql) {
    const userRev = async () => (await sql`select rev::int as rev from users where id = ${userId}`)[0].rev as number;
    const userCols = async () => (await sql`
      select rev::int, pages_order_rev::int, keep_free_rev::int, theme_rev::int, language_rev::int, cursor_rev::int
      from users where id = ${userId}`)[0];
    const pageCols = async (id: string) => (await sql`
      select rev::int, edit_rev::int, content_rev::int, legends_order_rev::int from pages where id = ${id}`)[0];
    const cellCols = async (id: string, y: number, m: number, d: number) => (await sql`
      select rev::int, edit_rev::int from cells where page_id = ${id} and year = ${y} and month = ${m} and day = ${d}`)[0];
    const legendCols = async (id: string) => (await sql`select rev::int, edit_rev::int from legends where id = ${id}`)[0];
    const trace = async (kind: string, key: string) => (await sql`
      select page_id, rev::int from deletions where user_id = ${userId} and kind = ${kind} and key = ${key}`)[0];

    // A tracker of its own, removed at the end: the rest of the suite keeps its two.
    let before = await userRev();
    r = await call('POST', '/api/pages', { title: 'Revs', position: 2, legends: [{ color: '#123456', label: 'L0' }] });
    assert.equal(r.status, 201, `revs page: ${JSON.stringify(r.json)}`);
    const revPage: string = r.json.id;
    const firstLegend: string = r.json.legends[0].id;
    let now = await userRev();
    assert.equal(now, before + 1, 'creating a tracker takes one number');
    assert.deepEqual(await pageCols(revPage), { rev: now, edit_rev: now, content_rev: now, legends_order_rev: 0 }, 'a new tracker carries its number');
    assert.deepEqual(await legendCols(firstLegend), { rev: now, edit_rev: now }, 'and so do the legends created with it');

    before = now;
    r = await call('PUT', `/api/cells/${revPage}`, { year: 2026, month: 3, day: 1, color: '#123456', comment: 'x' });
    assert.equal(r.status, 200);
    now = await userRev();
    assert.equal(now, before + 1, 'colouring a day takes one number');
    assert.deepEqual(await cellCols(revPage, 2026, 3, 1), { rev: now, edit_rev: now }, 'the day carries it');
    assert.equal((await pageCols(revPage)).content_rev, now, 'and so does the content of its tracker');
    assert.equal((await pageCols(revPage)).rev, now, 'the tracker row changed (its content number)');
    assert.equal((await pageCols(revPage)).edit_rev, before, 'but its own edit number did not');

    r = await call('DELETE', `/api/cells/${revPage}`, { year: 2026, month: 3, day: 1 });
    now = await userRev();
    assert.deepEqual(await trace('cell', `${revPage}:2026-03-01`), { page_id: revPage, rev: now }, 'clearing a day leaves a trace');
    assert.equal((await pageCols(revPage)).content_rev, now);

    r = await call('PUT', `/api/cells/${revPage}`, { year: 2026, month: 3, day: 2, color: '#123456' });
    r = await call('PUT', `/api/cells/${revPage}`, { year: 2025, month: 1, day: 1, color: '#123456' });
    r = await call('PATCH', `/api/cells/${revPage}/recolor`, { colorMap: { '#123456': '#654321' } });
    now = await userRev();
    assert.deepEqual(await cellCols(revPage, 2026, 3, 2), { rev: now, edit_rev: now }, 'an old app\'s mass recolour counts as an edit of each day');
    assert.deepEqual(await cellCols(revPage, 2025, 1, 1), { rev: now, edit_rev: now }, 'in every year');

    r = await call('DELETE', `/api/cells/${revPage}/all`, { year: 2025 });
    now = await userRev();
    assert.deepEqual(await trace('cell', `${revPage}:2025-01-01`), { page_id: revPage, rev: now }, 'resetting a year leaves a trace per day');

    r = await call('POST', `/api/legends/${revPage}`, { color: '#ABCDEF', label: 'L1', position: 1 });
    const secondLegend: string = r.json.id;
    now = await userRev();
    assert.deepEqual(await legendCols(secondLegend), { rev: now, edit_rev: now }, 'a new legend carries its number');
    assert.equal((await pageCols(revPage)).content_rev, now);
    r = await call('PATCH', `/api/legends/${secondLegend}`, { label: 'L1b' });
    now = await userRev();
    assert.deepEqual(await legendCols(secondLegend), { rev: now, edit_rev: now }, 'renaming a legend is an edit');
    r = await call('PUT', `/api/legends/${revPage}/reorder`, { ids: [secondLegend, firstLegend] });
    now = await userRev();
    assert.equal((await pageCols(revPage)).legends_order_rev, now, 'reordering the legends numbers their order');
    assert.equal((await pageCols(revPage)).content_rev, now);
    r = await call('PATCH', `/api/legends/${revPage}/recolor`, { colorMap: { '#ABCDEF': '#FEDCBA' } });
    now = await userRev();
    assert.deepEqual(await legendCols(secondLegend), { rev: now, edit_rev: now }, 'an old app\'s legend recolour is an edit');
    r = await call('DELETE', `/api/legends/${secondLegend}`);
    now = await userRev();
    assert.deepEqual(await trace('legend', secondLegend), { page_id: revPage, rev: now }, 'deleting a legend leaves a trace');
    assert.equal((await pageCols(revPage)).content_rev, now);

    r = await call('PATCH', `/api/pages/${revPage}`, { title: 'Revs 2' });
    now = await userRev();
    assert.deepEqual(await pageCols(revPage), { rev: now, edit_rev: now, content_rev: now, legends_order_rev: (await pageCols(revPage)).legends_order_rev }, 'renaming a tracker is an edit of it and of its content');
    r = await call('PATCH', `/api/pages/${revPage}`, { position: 2 });
    now = await userRev();
    assert.equal((await userCols()).pages_order_rev, now, 'a position sent by an app before 1.3.0 numbers the order');
    r = await call('PUT', '/api/pages/reorder', { ids: [page2, pageId, revPage] });
    now = await userRev();
    assert.equal((await userCols()).pages_order_rev, now, 'reordering the trackers numbers their order');
    r = await call('PUT', '/api/pages/keep', { ids: [] });
    now = await userRev();
    assert.equal((await userCols()).keep_free_rev, now, 'choosing the open trackers numbers that choice');
    r = await call('PATCH', '/api/auth/settings', { theme: 'defaultTheme' });
    now = await userRev();
    assert.equal((await userCols()).theme_rev, now, 'each setting has its number: theme');
    r = await call('PATCH', '/api/auth/settings', { language: null });
    now = await userRev();
    assert.equal((await userCols()).language_rev, now, 'language');
    r = await call('PATCH', '/api/auth/settings', { cursorEnabled: false });
    now = await userRev();
    assert.equal((await userCols()).cursor_rev, now, 'cursor');

    r = await call('DELETE', `/api/pages/${revPage}`);
    assert.equal(r.status, 200);
    now = await userRev();
    assert.deepEqual(await trace('page', revPage), { page_id: revPage, rev: now }, 'deleting a tracker leaves a trace');
    await sql`delete from deletions where user_id = ${userId}`;
  }

  // --- offline sync (chantier 10): changes sent by a phone, judged one by ---
  // --- one, never applied twice; what changed since a number -----------------
  {
    const uuid = () => randomUUID();
    const send = async (mutations: Json[]) => {
      const res = await call('POST', '/api/sync/mutations', { mutations });
      assert.equal(res.status, 200, `sync/mutations: ${JSON.stringify(res.json)}`);
      return res.json as { results: Json[]; rev: number };
    };
    const mut = (kind: string, data: Json, more: Json = {}) => ({ id: uuid(), kind, waited: false, base: null, data, ...more });
    const pull = async (since: number) => {
      const res = await call('GET', `/api/sync?since=${since}`);
      assert.equal(res.status, 200, `sync: ${JSON.stringify(res.json)}`);
      return res.json;
    };

    // The full copy: every tracker, legend and day of every year.
    const full = await pull(0);
    assert.equal(full.full, true, 'since=0 is the full copy');
    assert.ok(full.pages.some((p: Json) => p.id === pageId), 'with the trackers');
    assert.ok(Array.isArray(full.cells[pageId]) && full.cells[pageId].some((c: Json[]) => c[0] === 2024), 'and the days of every year');
    assert.equal(typeof full.rev, 'number');
    assert.deepEqual(full.pagesOrder?.ids?.slice(0, 2), [page2, pageId], 'the order of the trackers');

    // One change, sent twice (its answer lost): applied once.
    const day = mut('cell.set', { pageId, year: 2026, month: 4, day: 1, color: '#2B8A3E', comment: 'run' }, { base: 0 });
    const first = await send([day]);
    assert.equal(first.results[0].status, 'applied');
    const dayRev: number = first.results[0].revs.element;
    const again = await send([day]);
    assert.deepEqual(again.results, first.results, 'sent again, the same answer');
    assert.equal(again.rev, first.rev, 'and nothing applied twice');

    // What changed since a number: that day alone.
    const delta = await pull(dayRev - 1);
    assert.equal(delta.full, false);
    assert.deepEqual(delta.cells[pageId].map((c: Json[]) => c.slice(0, 7)), [[2026, 4, 1, '#2B8A3E', 'run', dayRev, dayRev]], 'the day, with its numbers');
    assert.ok(Math.abs(delta.cells[pageId][0][7] - Date.now()) < 60_000, 'and when it last changed (ms)');
    assert.deepEqual((await pull(dayRev)).cells, {}, 'nothing after it');
    assert.equal((await pull(dayRev + 1_000_000)).full, true, 'a phone ahead of the server (a restored database) takes the full copy');

    // The offline rule: a change that waited loses to one made elsewhere meanwhile (H17).
    const stale = await send([mut('cell.set', { pageId, year: 2026, month: 4, day: 1, color: '#C92A2A', comment: null }, { waited: true, base: 0 })]);
    assert.equal(stale.results[0].status, 'changed', 'set aside');
    assert.deepEqual(stale.results[0].current, { color: '#2B8A3E', comment: 'run' }, 'with what the server keeps');
    const fresh = await send([mut('cell.set', { pageId, year: 2026, month: 4, day: 1, color: '#C92A2A', comment: null }, { waited: true, base: dayRev })]);
    assert.equal(fresh.results[0].status, 'applied', 'a change that knew the latest version is applied');
    const online = await send([mut('cell.set', { pageId, year: 2026, month: 4, day: 1, color: '#1864AB', comment: null }, { base: 1 })]);
    // A day coloured then cleared elsewhere is empty again: a phone that never
    // saw it (no number) colours it offline without a conflict.
    await send([mut('cell.set', { pageId, year: 2026, month: 4, day: 9, color: '#000000' }), mut('cell.clear', { pageId, year: 2026, month: 4, day: 9 })]);
    const neverSeen = await send([mut('cell.set', { pageId, year: 2026, month: 4, day: 9, color: '#2B8A3E' }, { waited: true, base: null })]);
    assert.equal(neverSeen.results[0].status, 'applied', 'never seen, empty now: no conflict');
    await send([mut('cell.clear', { pageId, year: 2026, month: 4, day: 9 })]);
    if (sql) {
      // A day written before the numbers (edit number 0), cleared elsewhere
      // since: a phone that saw it with 0 and changed it offline is set aside (I2).
      await sql`insert into cells (page_id, year, month, day, color, rev, edit_rev) values (${pageId}, 2026, 4, 20, '#000000', 0, 0)`;
      await send([mut('cell.clear', { pageId, year: 2026, month: 4, day: 20 })]);
      const sawZero = await send([mut('cell.set', { pageId, year: 2026, month: 4, day: 20, color: '#2B8A3E' }, { waited: true, base: 0 })]);
      assert.equal(sawZero.results[0].status, 'changed', 'the clear made elsewhere is not undone');
    }
    assert.equal(online.results[0].status, 'applied', 'a change that did not wait: the last writer wins (H27)');

    // A tracker created by the phone, with its legend and a day; a recolour
    // of the legend leaves its days unedited (H29).
    const trackerId = uuid();
    const legendId = uuid();
    const created = await send([
      mut('page.create', { id: trackerId, title: 'Offline', legends: [{ id: legendId, color: '#495057', label: 'Done' }] }, { waited: true }),
      mut('cell.set', { pageId: trackerId, year: 2026, month: 5, day: 2, color: '#495057' }, { waited: true, base: 0 }),
    ]);
    assert.deepEqual(created.results.map((x: Json) => x.status), ['applied', 'applied'], 'a tracker created offline, then a day in it');
    const legendBase: number = created.results[0].revs.element;
    const dayInIt: number = created.results[1].revs.element;
    const recolour = await send([mut('legend.update', { id: legendId, color: '#F08C00' }, { waited: true, base: legendBase })]);
    assert.equal(recolour.results[0].status, 'applied');
    if (sql) {
      const [c] = await sql`select color, rev::int, edit_rev::int from cells where page_id = ${trackerId} and year = 2026 and month = 5 and day = 2`;
      assert.deepEqual(c, { color: '#F08C00', rev: recolour.rev, edit_rev: dayInIt }, 'the day took the colour without being edited');
    }
    const commentAfter = await send([mut('cell.set', { pageId: trackerId, year: 2026, month: 5, day: 2, color: '#F08C00', comment: 'kept' }, { waited: true, base: dayInIt })]);
    assert.equal(commentAfter.results[0].status, 'applied', 'a change made offline on that day is kept (H29)');

    // A deletion that waited compares the whole tracker (H21).
    const [contentBefore] = [created.results[0].revs.content as number];
    const staleDelete = await send([mut('page.delete', { id: trackerId }, { waited: true, base: contentBefore })]);
    assert.equal(staleDelete.results[0].status, 'changed', 'not deleted: something in it changed since');
    const now = (await pull(0)).pages.find((x: Json) => x.id === trackerId);
    const deleted = await send([mut('page.delete', { id: trackerId }, { waited: true, base: now.contentRev })]);
    assert.equal(deleted.results[0].status, 'applied');
    const afterDelete = await send([
      mut('cell.set', { pageId: trackerId, year: 2026, month: 5, day: 3, color: '#F08C00' }, { waited: true, base: 0 }),
      mut('page.create', { id: trackerId, title: 'Back' }, { waited: true }),
    ]);
    assert.deepEqual(afterDelete.results.map((x: Json) => x.status), ['deleted', 'deleted'], 'nothing is written into a deleted tracker, and it does not come back (H20)');
    // Deleting what is already gone, or clearing a day already cleared
    // elsewhere, is what was asked: applied, nothing to tell (minor 7).
    const again2 = await send([mut('page.delete', { id: trackerId }, { waited: true, base: 1 })]);
    assert.equal(again2.results[0].status, 'applied', 'a tracker already deleted');
    await send([mut('cell.set', { pageId, year: 2026, month: 4, day: 21, color: '#000000' })]);
    const seenAt = (await pull(0)).cells[pageId].find((c: Json[]) => c[0] === 2026 && c[1] === 4 && c[2] === 21)[6];
    await send([mut('cell.clear', { pageId, year: 2026, month: 4, day: 21 })]);
    const clearAgain = await send([mut('cell.clear', { pageId, year: 2026, month: 4, day: 21 }, { waited: true, base: seenAt })]);
    assert.equal(clearAgain.results[0].status, 'applied', 'a day already cleared elsewhere');
    const traces = await pull(deleted.rev - 1);
    assert.ok(traces.deletions.some((t: Json) => t.kind === 'page' && t.key === trackerId), 'the deletion reaches the other phones');

    // A 13th legend is refused (H12); an order keeps what it does not list; a setting.
    const legendsTracker = uuid();
    await send([mut('page.create', { id: legendsTracker, title: 'Legends' }, { waited: true })]);
    const twelve = await send(Array.from({ length: 13 }, (_, i) => mut('legend.create', { id: uuid(), pageId: legendsTracker, color: '#000000', label: `L${i}` }, { waited: true })));
    assert.equal(twelve.results.filter((x: Json) => x.status === 'applied').length, 12);
    assert.deepEqual(twelve.results[12], { id: twelve.results[12].id, status: 'rejected', reason: 'legend_limit' }, 'the 13th legend is refused');
    const order = await send([mut('pages.reorder', { ids: [legendsTracker] })]);
    assert.equal(order.results[0].status, 'applied');
    const ids = (await pull(0)).pagesOrder.ids;
    assert.equal(ids[0], legendsTracker, 'the listed tracker first');
    assert.ok(ids.includes(pageId) && ids.includes(page2), 'the others kept');
    const theme = await send([mut('setting.set', { key: 'theme', value: 'defaultTheme' }, { waited: true, base: 0 })]);
    assert.equal(theme.results[0].status, 'changed', 'a setting changed since (the revs block set the theme) wins over one that waited');
    assert.equal((await send([{ id: 'nope', kind: 'cell.set', waited: false, base: 0, data: {} }])).results[0].status, 'rejected', 'a change that cannot be read is refused');
    await send([mut('page.delete', { id: legendsTracker })]);
    // The rest of the suite expects this order, and no extra day on the first tracker.
    await send([mut('pages.reorder', { ids: [page2, pageId] }), mut('cell.clear', { pageId, year: 2026, month: 4, day: 1 })]);
  }

  // --- the invisible account (chantier 9, lot 1, task 3) ---------------------
  {
    // Its own address for the creation limit, so that reruns of this suite
    // against one dev server do not meet it (trust proxy reads X-Forwarded-For).
    const net = `10.${Math.floor(Math.random() * 250)}.${Math.floor(Math.random() * 250)}.${Math.floor(Math.random() * 250)}`;
    const post = (path: string, body: unknown, from = net) => fetch(`${BASE}${path}`, {
      method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': from }, body: JSON.stringify(body),
    }).then(async (res) => ({ status: res.status, json: await res.json() as Json }));
    const id = randomUUID();
    const key = randomBytes(32).toString('base64url');
    const made = await post('/api/auth/invisible', { id, key });
    assert.equal(made.status, 201, `invisible: ${JSON.stringify(made.json)}`);
    assert.equal(made.json.userId, id, 'under the id the phone chose');
    assert.deepEqual([made.json.kind, made.json.methods, made.json.email], ['invisible', [], null], 'the server says what it is');
    const replay = await post('/api/auth/invisible', { id, key });
    assert.equal(replay.status, 200, 'the same request again (its answer lost): a session, no second account');
    assert.equal((await post('/api/auth/invisible', { id, key: randomBytes(32).toString('base64url') })).json.code, 'taken', 'another key on that id: refused');
    assert.equal((await post('/api/auth/invisible', { id: randomUUID(), key: 'short' })).status, 400, 'a key that is not 32 bytes');
    const reopened = await post('/api/auth/key', { id, key });
    assert.equal(reopened.status, 200, 'the key reopens a session');
    assert.equal(reopened.json.kind, 'invisible');
    assert.equal((await post('/api/auth/key', { id, key: randomBytes(32).toString('base64url') })).json.code, 'invalid');
    assert.equal((await post('/api/auth/key', { id: randomUUID(), key })).json.code, 'unknown', 'an id the server never had: the phone keeps its copy');
    const as = (token: string, method: string, path: string, body?: unknown) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` }, body: body === undefined ? undefined : JSON.stringify(body),
    });
    const tracker = randomUUID();
    const sent = await as(reopened.json.accessToken, 'POST', '/api/sync/mutations', {
      mutations: [{ id: randomUUID(), kind: 'page.create', waited: true, base: null, data: { id: tracker, title: 'Sans compte' } }],
    });
    assert.equal(sent.status, 200, 'it syncs like any account');
    const me = await (await as(reopened.json.accessToken, 'GET', '/api/auth/me')).json();
    assert.deepEqual([me.kind, me.methods, me.email], ['invisible', [], null]);
    if (sql) {
      const [u] = await sql`select extract(epoch from now() - last_seen_at)::int as ago from users where id = ${id}`;
      assert.ok(u.ago < 60, 'its last contact is known');
    }
    assert.equal((await as(reopened.json.accessToken, 'DELETE', '/api/auth/account')).status, 200, '« Supprimer mes données »');
    assert.equal((await post('/api/auth/key', { id, key })).json.code, 'account_deleted', 'the key no longer opens anything, and says why');
    assert.equal((await post('/api/auth/invisible', { id, key })).json.code, 'account_deleted', 'nor brings the account back');

    // Too many accounts from one network: refused (the app keeps writing on the phone and tries later, case 6).
    const crowd = `10.251.${Math.floor(Math.random() * 250)}.${Math.floor(Math.random() * 250)}`;
    const limit = Number(process.env.INVISIBLE_PER_HOUR ?? 30);
    const madeHere: { id: string; key: string; token: string }[] = [];
    for (let i = 0; i < limit; i++) {
      const one = { id: randomUUID(), key: randomBytes(32).toString('base64url') };
      const r = await post('/api/auth/invisible', one, crowd);
      assert.equal(r.status, 201);
      madeHere.push({ ...one, token: r.json.accessToken });
    }
    assert.equal((await post('/api/auth/invisible', { id: randomUUID(), key: randomBytes(32).toString('base64url') }, crowd)).status, 429);
    for (const one of madeHere) await as(one.token, 'DELETE', '/api/auth/account');

    // The same limit counts an IPv6 customer by its /56: addresses of one
    // prefix are one network, not a fresh budget each (review, minor 8).
    const hex = () => Math.floor(Math.random() * 0xffff).toString(16);
    const prefix = `2001:db8:${hex()}:${Math.floor(Math.random() * 0xff).toString(16).padStart(2, '0')}`;
    const madeV6: string[] = [];
    for (let i = 0; i < limit; i++) {
      const one = { id: randomUUID(), key: randomBytes(32).toString('base64url') };
      const r = await post('/api/auth/invisible', one, `${prefix}${i.toString(16).padStart(2, '0')}::${hex()}`);
      assert.equal(r.status, 201);
      madeV6.push(r.json.accessToken);
    }
    assert.equal((await post('/api/auth/invisible', { id: randomUUID(), key: randomBytes(32).toString('base64url') }, `${prefix}ff::1`)).status, 429, 'another address of the same /56');
    for (const token of madeV6) await as(token, 'DELETE', '/api/auth/account');

    // Reopening by key has its own budget: phones stuck on /key (a restored
    // database) never eat the sign-in budget of their network (review, minor 7).
    const nat = `10.252.${Math.floor(Math.random() * 250)}.${Math.floor(Math.random() * 250)}`;
    const keyed = { id: randomUUID(), key: randomBytes(32).toString('base64url') };
    const keyedToken = (await post('/api/auth/invisible', keyed, nat)).json.accessToken as string;
    // (one address per try: the limit per address, lot 2, is not the subject here)
    for (let i = 0; i < 30; i++) {
      assert.equal((await post('/api/auth/login', { email: `nobody-${i}-${Date.now()}@example.com`, password: 'wrong-password' }, nat)).status, 401);
    }
    const spent = await post('/api/auth/login', { email: `nobody-x-${Date.now()}@example.com`, password: 'wrong-password' }, nat);
    assert.deepEqual([spent.status, spent.json.code], [429, 'too_many_attempts'], 'the sign-in budget is spent, and says so in a code the app reads');
    assert.equal((await post('/api/auth/key', keyed, nat)).status, 200, 'the key still opens');
    await as(keyedToken, 'DELETE', '/api/auth/account');
  }

  // --- closing sessions, and saying why (chantier 9, lot 1, task 2) --------
  {
    const made = await newInvisible();
    const a = made.json;
    const b = (await postJson('/api/auth/key', { id: made.id, key: made.key })).json;
    const c = (await postJson('/api/auth/key', { id: made.id, key: made.key })).json;
    const as = (token: string, method: string, path: string, body?: unknown) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` }, body: body === undefined ? undefined : JSON.stringify(body),
    });
    const socket = new WebSocket(`${BASE.replace(/^http/, 'ws')}/ws`);
    const heard: { event: string; data: Json }[] = [];
    let socketClosed = false;
    await new Promise<void>((resolve, reject) => {
      socket.on('open', () => socket.send(JSON.stringify({ type: 'auth', token: b.accessToken })));
      socket.on('message', (raw) => {
        const m = JSON.parse(String(raw)) as { event: string; data: Json };
        heard.push(m);
        if (m.event === 'auth:ok') resolve();
      });
      socket.on('close', () => { socketClosed = true; });
      socket.on('error', reject);
    });

    const closed = await as(a.accessToken, 'POST', '/api/auth/sessions/close-others');
    assert.equal(closed.status, 200, '« Déconnecter mes autres appareils »');
    assert.equal((await closed.json()).closed, 2);
    const meB = await as(b.accessToken, 'GET', '/api/auth/me');
    assert.equal(meB.status, 401, 'the other phone stops at its next request');
    assert.equal((await meB.json()).code, 'session_revoked');
    const renewB = await call('POST', '/api/auth/refresh', { refreshToken: b.refreshToken }, false);
    assert.equal(renewB.json.code, 'session_revoked', 'and its renewal says the same');
    for (let i = 0; i < 40 && !socketClosed; i++) await new Promise((r) => setTimeout(r, 25));
    assert.deepEqual(heard.find((m) => m.event === 'session:ended')?.data, { code: 'session_revoked' }, 'its live channel is told');
    assert.ok(socketClosed, 'then closed');
    assert.equal((await as(a.accessToken, 'GET', '/api/auth/me')).status, 200, 'the phone that asked stays signed in');
    // A live channel opened afterwards with the closed session's token is
    // told why too, instead of being closed without a word (the app would
    // otherwise reconnect every 3 seconds).
    const late = await new Promise<{ event: string; data: Json } | null>((resolve) => {
      const ws = new WebSocket(`${BASE.replace(/^http/, 'ws')}/ws`);
      ws.on('open', () => ws.send(JSON.stringify({ type: 'auth', token: b.accessToken })));
      ws.on('message', (raw) => resolve(JSON.parse(String(raw))));
      ws.on('close', () => resolve(null));
    });
    assert.deepEqual(late, { event: 'session:ended', data: { code: 'session_revoked' } });
    assert.equal((await as(c.accessToken, 'GET', '/api/auth/me')).status, 401);

    assert.equal((await as(a.accessToken, 'DELETE', '/api/auth/account')).status, 200);

    if (sql) {
      // A password changed by « mot de passe oublié » (app 1.4.0) closes every session (case 51).
      const mail = `smoke-sessions-${Date.now()}@example.com`;
      const first = await codeSignIn(mail);
      await givePassword(mail, password);
      const second = (await call('POST', '/api/auth/login', { email: mail, password }, false)).json;
      await knownCode(mail, '123456');
      const reset = await call('POST', '/api/auth/reset-password', { email: mail, code: '123456', password: 'Nouveau-mot-2' }, false);
      assert.equal(reset.status, 200, `reset: ${JSON.stringify(reset.json)}`);
      const meFirst = await as(first.accessToken, 'GET', '/api/auth/me');
      assert.equal((await meFirst.json()).code, 'password_changed', 'every session ends, saying the password changed');
      const renewSecond = await call('POST', '/api/auth/refresh', { refreshToken: second.refreshToken }, false);
      assert.equal(renewSecond.json.code, 'password_changed');
      const again = (await call('POST', '/api/auth/login', { email: mail, password: 'Nouveau-mot-2' }, false)).json;
      assert.equal((await as(again.accessToken, 'DELETE', '/api/auth/account')).status, 200);
    }
  }

  // --- the e-mail by code (chantier 9, lot 2, task 1) ------------------------
  if (sql) {
    const as = (token: string, method: string, path: string) => fetch(`${BASE}${path}`, { method, headers: { Authorization: `Bearer ${token}` } });
    const ask = (mail: string, from = someNet()) => postJson('/api/auth/email/code', { email: mail }, {}, from);
    const verify = (mail: string, code: string, requestId = randomUUID(), from = someNet()) => postJson('/api/auth/email/verify', { email: mail, code, requestId }, {}, from);
    const stamp = Date.now();
    const fresh = `smoke-code-${stamp}@example.com`;

    // Before the code, nothing says whether an address has an account.
    const unknownAsk = await ask(fresh);
    assert.equal(unknownAsk.status, 200, `code: ${JSON.stringify(unknownAsk.json)}`);
    assert.deepEqual(unknownAsk.json, { ok: true });
    const [held] = await sql`select attempts from email_codes where address = ${fresh}`;
    assert.ok(held, 'the code is kept for the address, normalized');

    // A wrong code, then the right one typed with capitals: the account is created, its address in lower case (case 70).
    await knownCode(fresh, '123456');
    assert.equal((await verify(fresh, '000000')).json.code, 'wrong_code');
    const requestId = randomUUID();
    const made = await verify(`  Smoke-Code-${stamp}@Example.com `, '123456', requestId);
    assert.equal(made.status, 201, `verify: ${JSON.stringify(made.json)}`);
    assert.deepEqual([made.json.created, made.json.passwordNotice, made.json.kind, made.json.methods, made.json.email], [true, false, 'attached', ['email'], fresh]);
    // The same request again, its answer lost (case 22): the same account, the same first answer; with another number, the code is used.
    const replay = await verify(fresh, '123456', requestId);
    assert.equal(replay.status, 201);
    assert.deepEqual([replay.json.userId, replay.json.created], [made.json.userId, true]);
    const [{ sessions }] = await sql`select count(*)::int as sessions from sessions where user_id = ${made.json.userId}`;
    assert.equal(sessions, 1, 'the session of the lost answer goes');
    assert.equal((await verify(fresh, '123456')).json.code, 'expired');
    assert.deepEqual((await ask(fresh)).json, unknownAsk.json, 'an address with an account gets the same answer');

    // Five tries, even at once; then even the right code is spent (case 73).
    await knownCode(fresh, '222222');
    const wrongs = await Promise.all(Array.from({ length: 10 }, () => verify(fresh, '999999')));
    assert.ok(wrongs.every((w) => w.json.code === 'wrong_code' || w.json.code === 'code_spent'), JSON.stringify(wrongs.map((w) => w.json)));
    const [{ attempts }] = await sql`select attempts from email_codes where address = ${fresh}`;
    assert.equal(attempts, 5, 'never more than five tries counted');
    assert.equal((await verify(fresh, '222222')).json.code, 'code_spent');
    await knownCode(fresh, '333333');
    await sql`update email_codes set expires_at = now() - interval '1 minute' where address = ${fresh}`;
    assert.equal((await verify(fresh, '333333')).json.code, 'expired', 'after 10 minutes');

    // An account of today: its address never proved, a password. The first code says so, once (case 70); the password still works (case 78).
    const old = `smoke-old-${stamp}@example.com`;
    const argon2 = (await import('argon2')).default;
    const [oldUser] = await sql`insert into users (email, password_hash) values (${old}, ${await argon2.hash('old-password', { type: argon2.argon2id })}) returning id`;
    const firstCode = await codeSignIn(old);
    assert.deepEqual([firstCode.userId, firstCode.created, firstCode.passwordNotice], [oldUser.id, false, true]);
    assert.equal((await codeSignIn(old)).passwordNotice, false, 'only the first time');
    const byPassword = await postJson('/api/auth/login', { email: old.toUpperCase(), password: 'old-password' });
    assert.equal(byPassword.status, 200, 'the password of today still opens it, in any case');

    // An account made with Apple: its address opens it by code too (case 23).
    const apple = `smoke-apple-${stamp}@example.com`;
    const [appleUser] = await sql`insert into users (email, email_verified) values (${apple}, true) returning id`;
    await sql`insert into oauth_accounts (provider, subject, user_id) values ('apple', ${`smoke-${stamp}`}, ${appleUser.id})`;
    const appleIn = await codeSignIn(apple);
    assert.deepEqual([appleIn.userId, appleIn.created, appleIn.methods], [appleUser.id, false, ['email', 'apple']]);

    // No account by address and password any more, whatever the version.
    const fr = await postJson('/api/auth/register', { email: `smoke-reg-${stamp}@example.com`, password: 'whatever-123' }, { 'Accept-Language': 'fr-FR,fr;q=0.9' });
    assert.deepEqual([fr.status, fr.json.code, fr.json.error], [403, 'update_required', 'Mettez l\'app à jour pour créer un compte par e-mail.']);
    const en = await postJson('/api/auth/register', { nothing: true });
    assert.deepEqual([en.status, en.json.error], [403, 'Update the app to create an account by email.'], 'refused before any check of the body');

    // « Mot de passe oublié » of app 1.4.0 goes on, on the same codes.
    assert.deepEqual((await postJson('/api/auth/forgot-password', { email: old })).json, { ok: true });
    assert.deepEqual((await postJson('/api/auth/forgot-password', { email: `nobody-${stamp}@example.com` })).json, { ok: true });
    await knownCode(old, '444444');
    assert.equal((await postJson('/api/auth/reset-password', { email: old, code: '000000', password: 'Nouveau-mot-2' })).json.error, 'Invalid or expired code');
    const weak = await postJson('/api/auth/reset-password', { email: old, code: '444444', password: 'abcdefgh' });
    assert.equal(weak.status, 400);
    assert.match(weak.json.error, /at least 8 characters/, 'the new rule, in a sentence app 1.4.0 shows as it is');
    await knownCode(old, '444444');
    assert.equal((await postJson('/api/auth/reset-password', { email: old, code: '444444', password: 'Nouveau-mot-2' })).status, 200);
    assert.equal((await postJson('/api/auth/login', { email: old, password: 'Nouveau-mot-2' })).status, 200);

    // Codes per address and network: 5 a quarter of an hour; another network
    // still gets one (a stranger cannot block someone's sign-in), and the
    // address's own cap bounds what its inbox receives: 30 a day (case 72).
    const busy = `smoke-busy-${stamp}@example.com`;
    const busyNet = someNet();
    for (let i = 0; i < 5; i++) assert.equal((await ask(busy, busyNet)).status, 200);
    const sixth = await ask(busy, busyNet);
    assert.deepEqual([sixth.status, sixth.json.code], [429, 'too_many_codes']);
    assert.ok(sixth.json.retryAfter > 0 && sixth.json.retryAfter <= 900, `retryAfter ${sixth.json.retryAfter}`);
    assert.equal((await ask(busy)).status, 200, 'from another network, a code still comes');
    await sql`update email_codes set day_sends = 30 where address = ${busy}`;
    const daily = await ask(busy);
    assert.equal(daily.status, 429, 'thirty a day for the address');
    assert.ok(daily.json.retryAfter > 900, 'longer than the quarter of an hour');

    for (const account of [made.json, appleIn]) await as(account.accessToken, 'DELETE', '/api/auth/account');
    await sql`delete from users where id = ${oldUser.id}`;
  }

  // --- the password, an option (chantier 9, lot 2, task 2) -------------------
  if (sql) {
    const stamp = Date.now();
    const as = (token: string, method: string, path: string, body?: unknown) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Forwarded-For': someNet() },
      body: body === undefined ? undefined : JSON.stringify(body),
    }).then(async (res) => ({ status: res.status, json: await res.json().catch(() => null) as Json }));
    const login = (mail: string, pwd: string) => postJson('/api/auth/login', { email: mail, password: pwd });

    // Five wrong passwords on an account, then a wait — from any network, the right password included (case 76).
    const mail = `smoke-pwd-${stamp}@example.com`;
    const first = await codeSignIn(mail);
    await givePassword(mail, password);
    for (let i = 0; i < 5; i++) assert.equal((await login(mail, 'wrong-Password-1')).status, 401);
    const sixth = await login(mail, password);
    assert.deepEqual([sixth.status, sixth.json.code], [429, 'too_many_attempts']);
    assert.ok(sixth.json.retryAfter > 0 && sixth.json.retryAfter <= 60, `retryAfter ${sixth.json.retryAfter}`);
    await sql`update login_failures set last_failed_at = last_failed_at - interval '61 seconds' where address = ${mail}`;
    assert.equal((await login(mail, password)).status, 200, 'a minute later');
    assert.equal((await login(mail, 'wrong-Password-1')).status, 401, 'a success started the count again');
    // An address without an account answers the same: nothing to learn from the limit.
    const nobody = `smoke-nobody-${stamp}@example.com`;
    for (let i = 0; i < 5; i++) assert.equal((await login(nobody, 'wrong-Password-1')).status, 401);
    assert.equal((await login(nobody, 'wrong-Password-1')).status, 429);
    // Tries made at once are reserved one by one.
    const crowd = `smoke-crowd-${stamp}@example.com`;
    await codeSignIn(crowd);
    await givePassword(crowd, password);
    const all = await Promise.all(Array.from({ length: 10 }, () => login(crowd, 'wrong-Password-1')));
    assert.equal(all.filter((r) => r.status === 401).length, 5, JSON.stringify(all.map((r) => r.status)));

    // Set by a session opened by a code: no new code; another session is left alone (adding closes nothing).
    const fresh = `smoke-pwd2-${stamp}@example.com`;
    const byCode = await codeSignIn(fresh);
    const other = await codeSignIn(fresh);
    const weak = await as(byCode.accessToken, 'POST', '/api/auth/password', { password: 'abcdefgh' });
    assert.deepEqual([weak.status, weak.json.code, weak.json.missing], [400, 'weak_password', ['kinds']]);
    assert.deepEqual((await as(byCode.accessToken, 'POST', '/api/auth/password', { password: 'Password1' })).json.missing, ['common']);
    const set = await as(byCode.accessToken, 'POST', '/api/auth/password', { password: 'Tigre-du-Bengale-7' });
    assert.equal(set.status, 200, JSON.stringify(set.json));
    assert.deepEqual(set.json.methods, ['email', 'password']);
    assert.equal((await as(other.accessToken, 'GET', '/api/auth/me')).status, 200, 'adding a password closes nothing');
    assert.equal((await as(byCode.accessToken, 'POST', '/api/auth/password', { password: 'Tigre-du-Bengale-7' })).status, 200, 'the same again: nothing to do');
    // A session opened by the password must prove the address first (case 75).
    const byPassword = (await login(fresh, 'Tigre-du-Bengale-7')).json;
    const refused = await as(byPassword.accessToken, 'POST', '/api/auth/password', { password: 'Lion-des-Neiges-8' });
    assert.deepEqual([refused.status, refused.json.code], [403, 'proof_needed']);
    assert.equal((await as(byPassword.accessToken, 'POST', '/api/auth/proof', { password: 'Tigre-du-Bengale-7' })).status, 200, 'a password proof…');
    assert.equal((await as(byPassword.accessToken, 'POST', '/api/auth/password', { password: 'Lion-des-Neiges-8' })).json.code, 'proof_needed', '…does not do for a password');
    await knownCode(fresh, '555555');
    assert.equal((await as(byPassword.accessToken, 'POST', '/api/auth/proof', { code: '555555' })).status, 200);
    const changed = await as(byPassword.accessToken, 'POST', '/api/auth/password', { password: 'Lion-des-Neiges-8' });
    assert.equal(changed.status, 200, JSON.stringify(changed.json));
    assert.equal((await as(other.accessToken, 'GET', '/api/auth/me')).json.code, 'password_changed', 'changing it closes the others (case 51)');
    assert.equal((await as(byPassword.accessToken, 'GET', '/api/auth/me')).status, 200, 'not the one that changed it');
    // « Ce n'est pas moi qui l'ai créé »: removed, the others closed.
    const removed = await as(byPassword.accessToken, 'POST', '/api/auth/password', { password: null });
    assert.deepEqual(removed.json.methods, ['email']);
    assert.equal((await as(byCode.accessToken, 'GET', '/api/auth/me')).json.code, 'password_changed');
    assert.equal((await login(fresh, 'Lion-des-Neiges-8')).status, 401);
    // A wrong password proof counts like a sign-in.
    const wrongProof = await as(byPassword.accessToken, 'POST', '/api/auth/proof', { password: 'nope' });
    assert.equal(wrongProof.json.code, 'wrong_password');
    // An account without an address has no password to set.
    const invisible = await newInvisible();
    assert.equal((await as(invisible.json.accessToken, 'POST', '/api/auth/password', { password: 'Tigre-du-Bengale-7' })).json.code, 'no_address');

    for (const token of [first.accessToken, byPassword.accessToken, invisible.json.accessToken]) await as(token, 'DELETE', '/api/auth/account');
    await sql`delete from users where email = ${crowd}`;
  }

  // --- Apple and Google, linked only after the code (chantier 9, lot 2, task 3)
  // Their tokens cannot be made here: the server accepts test tokens when it
  // runs with OAUTH_TEST_TOKENS on, outside production, and so must this suite.
  if (sql && envFlag(process.env.OAUTH_TEST_TOKENS, false)) {
    const stamp = Date.now();
    const token = (provider: string, subject: string, mail: string, verified = true) => `test:${provider}:${subject}:${mail}:${verified}`;
    const oauth = (body: unknown, headers: Record<string, string> = {}) => postJson('/api/auth/oauth', body, headers);
    const as = (accessToken: string) => fetch(`${BASE}/api/auth/account`, { method: 'DELETE', headers: { Authorization: `Bearer ${accessToken}` } });

    // A new identity: an account, then the same identity opens it.
    const newMail = `smoke-apple-new-${stamp}@example.com`;
    const born = await oauth({ provider: 'apple', identityToken: token('apple', `new-${stamp}`, newMail) });
    assert.equal(born.status, 201, JSON.stringify(born.json));
    assert.deepEqual([born.json.email, born.json.methods], [newMail, ['email', 'apple']]);
    assert.equal((await oauth({ provider: 'apple', identityToken: token('apple', `new-${stamp}`, newMail) })).json.userId, born.json.userId);

    // An address the provider does not say verified is never kept.
    const unverified = await oauth({ provider: 'google', identityToken: token('google', `unv-${stamp}`, `smoke-unv-${stamp}@example.com`, false) });
    assert.equal(unverified.status, 201);
    assert.deepEqual([unverified.json.email, unverified.json.kind, unverified.json.methods], [null, 'attached', ['google']]);

    // An address that has an account (of today: a password, never proved): never linked without the code (case 24).
    const taken = `smoke-taken-${stamp}@example.com`;
    const argon2 = (await import('argon2')).default;
    const [owner] = await sql`insert into users (email, password_hash) values (${taken}, ${await argon2.hash('old-password', { type: argon2.argon2id })}) returning id`;
    const appleToken = token('apple', `link-${stamp}`, taken);
    const old = await oauth({ provider: 'apple', identityToken: appleToken }, { 'Accept-Language': 'fr' });
    assert.deepEqual([old.status, old.json.code, old.json.maskedEmail], [409, 'email_taken', 's•••@example.com']);
    assert.equal(old.json.error, 'Cette adresse a déjà un compte. Mettez l\'app à jour pour y relier Apple.', 'app 1.4.0 shows it as it is');
    assert.equal((await sql`select 1 from email_codes where address = ${taken}`).length, 0, 'without `link`, no e-mail');
    const asked = await oauth({ provider: 'apple', identityToken: appleToken, link: true });
    assert.deepEqual([asked.status, asked.json.code, asked.json.codeSent], [409, 'email_taken', true]);
    await knownCode(taken, '666666');
    const wrong = await postJson('/api/auth/oauth/link', { provider: 'apple', identityToken: appleToken, code: '000000' });
    assert.equal(wrong.json.code, 'wrong_code');
    assert.equal((await sql`select 1 from oauth_accounts where user_id = ${owner.id}`).length, 0, 'nothing linked');
    const linked = await postJson('/api/auth/oauth/link', { provider: 'apple', identityToken: appleToken, code: '666666' });
    assert.equal(linked.status, 200, JSON.stringify(linked.json));
    assert.deepEqual([linked.json.userId, linked.json.passwordNotice], [owner.id, true], 'the first proof of an address of today says it has a password (case 70)');
    assert.deepEqual(linked.json.methods, ['email', 'password', 'apple']);
    const again = await postJson('/api/auth/oauth/link', { provider: 'apple', identityToken: appleToken, code: '666666' });
    assert.deepEqual([again.status, again.json.userId], [200, owner.id], 'the same request again: already linked, a sign-in');
    assert.equal((await oauth({ provider: 'apple', identityToken: appleToken })).json.userId, owner.id, 'from now on, Apple opens it');

    // An unverified address that has an account: the code proves it all the same (case 24).
    const unvTaken = await oauth({ provider: 'google', identityToken: token('google', `unv2-${stamp}`, taken, false), link: true });
    assert.deepEqual([unvTaken.status, unvTaken.json.code], [409, 'email_taken']);

    for (const account of [born.json, unverified.json, linked.json]) await as(account.accessToken);
  }

  // --- changing the address (chantier 9, lot 2, task 4, case 77) -------------
  if (sql && envFlag(process.env.OAUTH_TEST_TOKENS, false)) {
    const stamp = Date.now();
    const as = (token: string, method: string, path: string, body?: unknown) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Forwarded-For': someNet() },
      body: body === undefined ? undefined : JSON.stringify(body),
    }).then(async (res) => ({ status: res.status, json: await res.json().catch(() => null) as Json }));
    const change = async (token: string, newEmail: string, code = '777777') => {
      await knownCode(newEmail, code);
      return as(token, 'POST', '/api/auth/email/change', { newEmail, newCode: code });
    };
    /** The undo link of the account's last change, made known to the suite (only its hash is kept). */
    const undoToken = async (userId: string) => {
      const token = randomBytes(32).toString('base64url');
      await sql`update email_changes set token_hash = ${createHash('sha256').update(token).digest('hex')}
        where id = (select id from email_changes where user_id = ${userId} order by created_at desc limit 1)`;
      return token;
    };
    const undoPage = (token: string) => fetch(`${BASE}/account/email-undo?token=${token}&lang=fr`).then(async (res) => ({ status: res.status, text: await res.text() }));
    const undo = (token: string) => fetch(`${BASE}/account/email-undo?lang=fr`, {
      method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded', 'Sec-Fetch-Site': 'same-origin' }, body: `token=${token}`,
    }).then(async (res) => ({ status: res.status, text: await res.text() }));

    // A proved address: a code to it is the proof; a session opened by the password is not enough.
    const oldMail = `smoke-change-old-${stamp}@example.com`;
    const newMail = `smoke-change-new-${stamp}@example.com`;
    const owner = await codeSignIn(oldMail);
    assert.equal(owner.addressProof, 'code', 'the profile says which proof an address change asks (the app shows that step)');
    await givePassword(oldMail, password);
    const byPassword = (await postJson('/api/auth/login', { email: oldMail, password })).json;
    const refused = await change(byPassword.accessToken, newMail);
    assert.deepEqual([refused.status, refused.json.code], [403, 'proof_needed']);
    const changed = await change(owner.accessToken, newMail);
    assert.equal(changed.status, 200, JSON.stringify(changed.json));
    assert.equal(changed.json.email, newMail, '« Adresse changée. »');
    assert.equal((await change(owner.accessToken, newMail)).status, 200, 'the same again (its answer lost): done already');
    const [link] = await sql`select old_email, new_email from email_changes where user_id = ${owner.userId}`;
    assert.deepEqual([link.old_email, link.new_email], [oldMail, newMail], 'the old, proved address gets its undo link');

    // The old address is held: a code to it opens nothing, and says why.
    await knownCode(oldMail, '123456');
    const held = await postJson('/api/auth/email/verify', { email: oldMail, code: '123456', requestId: randomUUID() });
    assert.deepEqual([held.status, held.json.code], [409, 'held_address']);

    // Whoever took the account adds a password and Apple, then the owner undoes: all of it goes.
    await knownCode(newMail, '888888');
    assert.equal((await as(owner.accessToken, 'POST', '/api/auth/proof', { code: '888888' })).status, 200);
    assert.equal((await as(owner.accessToken, 'POST', '/api/auth/password', { password: 'Voleur-de-compte-9' })).status, 200);
    const appleToken = `test:apple:thief-${stamp}:${newMail}:true`;
    await postJson('/api/auth/oauth', { provider: 'apple', identityToken: appleToken, link: true });
    await knownCode(newMail, '999999');
    assert.equal((await postJson('/api/auth/oauth/link', { provider: 'apple', identityToken: appleToken, code: '999999' })).status, 200);
    const ownerPhone = await restoreKeyOf(owner);
    const token = await undoToken(owner.userId);
    const page = await undoPage(token);
    assert.equal(page.status, 200);
    assert.ok(page.text.includes('Annuler ce changement'), 'the page shows; only its button acts');
    assert.equal((await sql`select email from users where id = ${owner.userId}`)[0].email, newMail, 'opening the link changes nothing');
    const undone = await undo(token);
    assert.equal(undone.status, 200, undone.text.slice(0, 200));
    const [back] = await sql`select email, password_hash from users where id = ${owner.userId}`;
    assert.equal(back.email, oldMail, 'the old address is back');
    assert.equal(back.password_hash, null, 'the password set since goes');
    assert.equal((await sql`select 1 from oauth_accounts where user_id = ${owner.userId}`).length, 0, 'Apple linked since goes');
    assert.equal((await as(owner.accessToken, 'GET', '/api/auth/me')).json.code, 'session_revoked', 'every session is closed');
    assert.deepEqual([(await restoreBy(ownerPhone)).status, (await restoreBy(ownerPhone)).json.code], [401, 'forgotten'], 'and their restore keys with them (lot 6, case 89)');
    assert.ok((await undo(token)).text.includes('ne vaut plus'), 'a link serves once');

    // An undo link no longer serves after 7 days, nor when its old address was taken meanwhile.
    const again = await codeSignIn(oldMail);
    const third = `smoke-change-third-${stamp}@example.com`;
    assert.equal((await change(again.accessToken, third)).status, 200);
    const late = await undoToken(again.userId);
    await sql`update email_changes set expires_at = now() - interval '1 minute' where user_id = ${again.userId}`;
    assert.ok((await undo(late)).text.includes('ne vaut plus'));
    const fourth = `smoke-change-fourth-${stamp}@example.com`;
    await knownCode(third, '777777');
    assert.equal((await as(again.accessToken, 'POST', '/api/auth/proof', { code: '777777' })).status, 200);
    assert.equal((await change(again.accessToken, fourth)).status, 200);
    const taken = await undoToken(again.userId);
    const [squatter] = await sql`insert into users (email) values (${third}) returning id`;
    const support = await undo(taken);
    assert.ok(support.text.includes(CONTACT_EMAIL), 'write to support');
    assert.equal((await sql`select email from users where id = ${again.userId}`)[0].email, fourth, 'nothing restored');
    await sql`delete from users where id = ${squatter.id}`;

    // A new address that has an account: never before its code; an empty one is replaced (lot 3, task 3 has the rest).
    const other = await codeSignIn(`smoke-change-other-${stamp}@example.com`);
    await knownCode(fourth, '555555');
    assert.equal((await as(again.accessToken, 'POST', '/api/auth/proof', { code: '555555' })).status, 200);
    const wrongCode = await as(again.accessToken, 'POST', '/api/auth/email/change', { newEmail: `smoke-change-other-${stamp}@example.com`, newCode: '000000' });
    assert.notEqual(wrongCode.json.code, 'account_exists', 'the code first: nothing says the address is taken');
    const busy = await change(again.accessToken, `smoke-change-other-${stamp}@example.com`);
    assert.deepEqual([busy.status, busy.json.replaced], [200, true]);

    // An address never proved (an account of today): the password is the proof, and no undo e-mail goes to it.
    const unproved = `smoke-change-unproved-${stamp}@example.com`;
    const argon2 = (await import('argon2')).default;
    await sql`insert into users (email, password_hash) values (${unproved}, ${await argon2.hash('old-password', { type: argon2.argon2id })})`;
    const legacy = (await postJson('/api/auth/login', { email: unproved, password: 'old-password' })).json;
    assert.equal(legacy.addressProof, 'password');
    const moved = await change(legacy.accessToken, `smoke-change-moved-${stamp}@example.com`);
    assert.equal(moved.status, 200, JSON.stringify(moved.json));
    assert.equal((await sql`select 1 from email_changes where user_id = ${legacy.userId}`).length, 0, 'nothing sent to an address never proved');

    // An Apple relay address: Apple is the proof, and the entry adds an address.
    const relayUser = await postJson('/api/auth/oauth', { provider: 'apple', identityToken: `test:apple:relay-${stamp}:x${stamp}@privaterelay.appleid.com:true` });
    assert.equal(relayUser.status, 201);
    assert.equal(relayUser.json.addressProof, 'provider');
    // Signed in by Apple just now: a fresh proof. Eleven minutes later, it no longer holds.
    await sql`update sessions set proved_at = now() - interval '11 minutes' where user_id = ${relayUser.json.userId}`;
    assert.equal((await change(relayUser.json.accessToken, `smoke-change-real-${stamp}@example.com`)).json.code, 'proof_needed');
    assert.equal((await as(relayUser.json.accessToken, 'POST', '/api/auth/proof', { provider: 'apple', identityToken: `test:apple:someone-else-${stamp}:a@b.fr:true` })).status, 403, 'an identity of another account proves nothing');
    assert.equal((await as(relayUser.json.accessToken, 'POST', '/api/auth/proof', { provider: 'apple', identityToken: `test:apple:relay-${stamp}:x${stamp}@privaterelay.appleid.com:true` })).status, 200);
    assert.equal((await change(relayUser.json.accessToken, `smoke-change-real-${stamp}@example.com`)).status, 200);

    // An invisible account attaches first (lot 3).
    const invisible = await newInvisible();
    assert.equal((await change(invisible.json.accessToken, `smoke-change-inv-${stamp}@example.com`)).json.code, 'attach_first');
    assert.equal(invisible.json.addressProof, null);

    for (const t of [again.accessToken, legacy.accessToken, relayUser.json.accessToken, invisible.json.accessToken]) await as(t, 'DELETE', '/api/auth/account');
    await sql`delete from users where email = ${oldMail}`;
  }

  // --- the review of lot 2 (2026-11-30) ---------------------------------------
  if (sql && envFlag(process.env.OAUTH_TEST_TOKENS, false)) {
    const stamp = Date.now();
    const argon2 = (await import('argon2')).default;
    const as = (token: string, method: string, path: string, body?: unknown) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Forwarded-For': someNet() },
      body: body === undefined ? undefined : JSON.stringify(body),
    }).then(async (res) => ({ status: res.status, json: await res.json().catch(() => null) as Json }));
    const median = (xs: number[]) => [...xs].sort((a, b) => a - b)[Math.floor(xs.length / 2)];

    // C1: a wrong password takes the same time whether the address has an account or not.
    const timed = `smoke-timed-${stamp}@example.com`;
    await codeSignIn(timed);
    await givePassword(timed, password);
    const times = async (mail: string) => {
      const ms: number[] = [];
      for (let i = 0; i < 4; i++) {
        const t = performance.now();
        await postJson('/api/auth/login', { email: mail, password: 'wrong-Password-1' });
        ms.push(performance.now() - t);
      }
      return median(ms);
    };
    const withAccount = await times(timed);
    const without = await times(`smoke-untimed-${stamp}@example.com`);
    assert.ok(without >= withAccount * 0.5, `an unknown address answers in ${without.toFixed(1)} ms, an account in ${withAccount.toFixed(1)} ms`);

    // C2: « mot de passe oublié » spends the address's own budget (15 a quarter
    // of an hour) whether it has an account or not: from three networks, then a
    // fourth asks a code — the same answer either way.
    const statuses = async (mail: string) => {
      for (let n = 0; n < 3; n++) {
        const net = someNet();
        for (let i = 0; i < 5; i++) await postJson('/api/auth/forgot-password', { email: mail }, {}, net);
      }
      return (await postJson('/api/auth/email/code', { email: mail })).status;
    };
    assert.equal(await statuses(timed), await statuses(`smoke-unforgot-${stamp}@example.com`), 'the same answer, account or not');

    // I1: linking an identity already linked is a sign-in, not a proof by code.
    const linkedMail = `smoke-linked-${stamp}@example.com`;
    const appleToken = `test:apple:linked-${stamp}:${linkedMail}:true`;
    const appleAccount = (await postJson('/api/auth/oauth', { provider: 'apple', identityToken: appleToken })).json;
    const relinked = await postJson('/api/auth/oauth/link', { provider: 'apple', identityToken: appleToken, code: '000000' });
    assert.equal(relinked.status, 200);
    assert.equal((await as(relinked.json.accessToken, 'POST', '/api/auth/password', { password: 'Tigre-du-Bengale-7' })).json.code, 'proof_needed', 'no code was proved');

    // I2: a replayed code does not reopen an account whose sessions were closed since.
    const replayed = `smoke-replayed-${stamp}@example.com`;
    await knownCode(replayed, '123456');
    const requestId = randomUUID();
    const first = await postJson('/api/auth/email/verify', { email: replayed, code: '123456', requestId });
    assert.equal(first.status, 201);
    await givePassword(replayed, password);
    const other = (await postJson('/api/auth/login', { email: replayed, password })).json;
    assert.equal((await as(other.accessToken, 'POST', '/api/auth/sessions/close-others')).status, 200);
    const again = await postJson('/api/auth/email/verify', { email: replayed, code: '123456', requestId });
    assert.deepEqual([again.status, again.json.code], [400, 'expired'], 'the session it gave was closed: the replay is over');

    // M1: a long run of failures never overflows the wait.
    const stubborn = `smoke-stubborn-${stamp}@example.com`;
    await sql`insert into login_failures (address, failures, last_failed_at) values (${stubborn}, 50, now()) on conflict (address) do update set failures = 50, last_failed_at = now()`;
    assert.equal((await postJson('/api/auth/login', { email: stubborn, password: 'x' })).status, 429);
    await sql`update login_failures set last_failed_at = now() - interval '3 hours' where address = ${stubborn}`;
    assert.equal((await postJson('/api/auth/login', { email: stubborn, password: 'x' })).status, 401, 'two hours at most');

    // M5: a code proved in the session proves the address: no notice about a password set since.
    const today = `smoke-today-${stamp}@example.com`;
    await sql`insert into users (email, password_hash) values (${today}, ${await argon2.hash(password, { type: argon2.argon2id })})`;
    const byPassword = (await postJson('/api/auth/login', { email: today, password })).json;
    await knownCode(today, '444444');
    assert.equal((await as(byPassword.accessToken, 'POST', '/api/auth/proof', { code: '444444' })).status, 200);
    assert.equal((await sql`select email_verified from users where email = ${today}`)[0].email_verified, true);

    // M6: one's own old address, while its change can still be undone, is not « another account ».
    const back = `smoke-back-${stamp}@example.com`;
    const there = `smoke-there-${stamp}@example.com`;
    const mover = await codeSignIn(back);
    await knownCode(there, '555555');
    assert.equal((await as(mover.accessToken, 'POST', '/api/auth/email/change', { newEmail: there, newCode: '555555' })).status, 200);
    await knownCode(there, '666666');
    assert.equal((await as(mover.accessToken, 'POST', '/api/auth/proof', { code: '666666' })).status, 200);
    await knownCode(back, '777777');
    const returned = await as(mover.accessToken, 'POST', '/api/auth/email/change', { newEmail: back, newCode: '777777' });
    assert.equal(returned.status, 200, JSON.stringify(returned.json));

    // M12: an address of today with capitals keeps its own account when it has a lower-case twin.
    const [mixed] = await sql`insert into users (email, password_hash) values (${`Twin-${stamp}@Example.com`}, ${await argon2.hash('mixed-password', { type: argon2.argon2id })}) returning id`;
    await sql`insert into users (email, password_hash) values (${`twin-${stamp}@example.com`}, ${await argon2.hash('lower-password', { type: argon2.argon2id })})`;
    const mixedIn = await postJson('/api/auth/login', { email: `Twin-${stamp}@Example.com`, password: 'mixed-password' });
    assert.deepEqual([mixedIn.status, mixedIn.json.userId], [200, mixed.id]);

    // M13: a password the rule accepts can always sign in (128 characters, not 128 UTF-16 units).
    const wide = `smoke-wide-${stamp}@example.com`;
    const wideIn = await codeSignIn(wide);
    const emoji = `Aa1${'😀'.repeat(70)}`;
    assert.equal((await as(wideIn.accessToken, 'POST', '/api/auth/password', { password: emoji })).status, 200);
    assert.equal((await postJson('/api/auth/login', { email: wide, password: emoji })).status, 200);

    // The code before a new one still works its 10 minutes: a send by someone else does not spoil the one being typed.
    const typing = `smoke-typing-${stamp}@example.com`;
    await knownCode(typing, '888888');
    assert.equal((await postJson('/api/auth/email/code', { email: typing })).status, 200);
    assert.equal((await postJson('/api/auth/email/verify', { email: typing, code: '888888', requestId: randomUUID() })).status, 201);

    for (const t of [appleAccount.accessToken, other.accessToken, mover.accessToken, wideIn.accessToken]) await as(t, 'DELETE', '/api/auth/account');
    await sql`delete from users where email in (${timed}, ${today}, ${typing}, ${`Twin-${stamp}@Example.com`}, ${`twin-${stamp}@example.com`})`;
  }

  // --- proving an identity, and attaching it (chantier 9, lot 3, task 1) ------
  if (sql && envFlag(process.env.OAUTH_TEST_TOKENS, false)) {
    const stamp = Date.now();
    const argon2 = (await import('argon2')).default;
    const as = (token: string, method: string, path: string, body?: unknown) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Forwarded-For': someNet() },
      body: body === undefined ? undefined : JSON.stringify(body),
    }).then(async (res) => ({ status: res.status, json: await res.json().catch(() => null) as Json }));
    const proveCode = async (token: string, mail: string, code = '123456', requestId = randomUUID()) => {
      await knownCode(mail, code);
      return as(token, 'POST', '/api/auth/identity/prove', { email: mail, code, requestId });
    };

    // « Créer mon compte » with an address that has none: the invisible account becomes attached (case 14).
    const plain = await newInvisible();
    const fresh = `smoke-attach-${stamp}@example.com`;
    const proved = await proveCode(plain.json.accessToken, fresh);
    assert.equal(proved.status, 200, JSON.stringify(proved.json));
    assert.deepEqual([proved.json.exists, typeof proved.json.token], [false, 'string']);
    const attached = await as(plain.json.accessToken, 'POST', '/api/auth/attach', { token: proved.json.token });
    assert.equal(attached.status, 200, JSON.stringify(attached.json));
    assert.deepEqual([attached.json.userId, attached.json.kind, attached.json.email, attached.json.methods], [plain.id, 'attached', fresh, ['email']]);
    assert.equal((await as(plain.json.accessToken, 'POST', '/api/auth/attach', { token: proved.json.token })).status, 200, 'the same again: a success');
    assert.equal((await sql`select 1 from account_keys where user_id = ${plain.id}`).length, 0, 'its key goes');
    const keyAfter = await postJson('/api/auth/key', { id: plain.id, key: plain.key });
    assert.deepEqual([keyAfter.status, keyAfter.json.code], [401, 'identity_added'], 'its key says why it no longer opens it');
    const stolen = await newInvisible();
    assert.notEqual((await as(stolen.json.accessToken, 'POST', '/api/auth/attach', { token: proved.json.token })).status, 200, 'a proof serves its own account only');

    // An address that has an account: nothing opened there, and attaching it is refused (cases 15, 16).
    const owner = await codeSignIn(`smoke-owner-${stamp}@example.com`);
    const [{ before }] = await sql`select count(*)::int as before from sessions where user_id = ${owner.userId}`;
    const asker = await newInvisible();
    const exists = await proveCode(asker.json.accessToken, `smoke-owner-${stamp}@example.com`);
    assert.deepEqual([exists.status, exists.json.exists], [200, true]);
    const [{ after }] = await sql`select count(*)::int as after from sessions where user_id = ${owner.userId}`;
    assert.equal(after, before, 'no session on the existing account');
    assert.equal((await as(asker.json.accessToken, 'POST', '/api/auth/attach', { token: exists.json.token })).json.code, 'account_exists');

    // The same proof again, its answer lost: a new token for the same answer.
    const requestId = randomUUID();
    const once = await proveCode(asker.json.accessToken, `smoke-again-${stamp}@example.com`, '222222', requestId);
    const twice = await as(asker.json.accessToken, 'POST', '/api/auth/identity/prove', { email: `smoke-again-${stamp}@example.com`, code: '222222', requestId });
    assert.equal(twice.status, 200, JSON.stringify(twice.json));
    assert.equal(twice.json.exists, once.json.exists);
    assert.notEqual(twice.json.token, once.json.token);

    // Apple, new: attached with its verified address; Apple on an address that has an account: the code first (case 24).
    const appleUser = await newInvisible();
    const appleMail = `smoke-attach-apple-${stamp}@example.com`;
    const appleProof = await as(appleUser.json.accessToken, 'POST', '/api/auth/identity/prove', { provider: 'apple', identityToken: `test:apple:attach-${stamp}:${appleMail}:true`, requestId: randomUUID() });
    assert.equal(appleProof.json.exists, false);
    const appleAttached = await as(appleUser.json.accessToken, 'POST', '/api/auth/attach', { token: appleProof.json.token });
    assert.deepEqual(appleAttached.json.methods, ['email', 'apple']);
    const taken = await as(asker.json.accessToken, 'POST', '/api/auth/identity/prove', { provider: 'apple', identityToken: `test:apple:other-${stamp}:smoke-owner-${stamp}@example.com:true`, requestId: randomUUID() });
    assert.deepEqual([taken.status, taken.json.code, taken.json.codeSent], [409, 'email_taken', true]);
    await knownCode(`smoke-owner-${stamp}@example.com`, '333333');
    const withCode = await as(asker.json.accessToken, 'POST', '/api/auth/identity/prove', { provider: 'apple', identityToken: `test:apple:other-${stamp}:smoke-owner-${stamp}@example.com:true`, code: '333333', requestId: randomUUID() });
    assert.equal(withCode.json.exists, true);
    assert.equal((await sql`select 1 from oauth_accounts where subject = ${`other-${stamp}`}`).length, 0, 'not linked before the join');

    // Only an invisible account proves an identity for itself.
    assert.equal((await proveCode(owner.accessToken, `smoke-x-${stamp}@example.com`)).json.code, 'not_invisible');

    // « Ce n'est pas moi qui l'ai créé », without a session on that account (case 70).
    const legacy = `smoke-legacy-${stamp}@example.com`;
    const [legacyUser] = await sql`insert into users (email, password_hash) values (${legacy}, ${await argon2.hash('old-password', { type: argon2.argon2id })}) returning id`;
    const legacySession = (await postJson('/api/auth/login', { email: legacy, password: 'old-password' })).json;
    const legacyPhone = await restoreKeyOf(legacySession);
    const notice = await proveCode(asker.json.accessToken, legacy);
    assert.deepEqual([notice.json.exists, notice.json.passwordNotice], [true, true]);
    assert.equal((await as(asker.json.accessToken, 'POST', '/api/auth/identity/disown', { token: notice.json.token })).status, 200);
    assert.equal((await sql`select password_hash from users where id = ${legacyUser.id}`)[0].password_hash, null);
    assert.equal((await as(legacySession.accessToken, 'GET', '/api/auth/me')).json.code, 'password_changed');
    assert.equal((await restoreBy(legacyPhone)).json.code, 'forgotten', '« Ce n\'est pas moi qui l\'ai créé » makes the server forget the restore keys too (case 70)');

    // An account not yet created on the server (its creation refused for the limit, case 6): proved by its id and key.
    const pending = { id: randomUUID(), key: randomBytes(32).toString('base64url') };
    await knownCode(`smoke-pending-${stamp}@example.com`, '444444');
    const pendingProof = await postJson('/api/auth/identity/prove', { ...pending, email: `smoke-pending-${stamp}@example.com`, code: '444444', requestId: randomUUID() });
    assert.equal(pendingProof.status, 200, JSON.stringify(pendingProof.json));
    assert.equal((await sql`select 1 from users where id = ${pending.id}`).length, 1, 'created with the proof');

    for (const t of [plain.json.accessToken, owner.accessToken, asker.json.accessToken, appleUser.json.accessToken, stolen.json.accessToken]) await as(t, 'DELETE', '/api/auth/account');
    await sql`delete from users where id in (${legacyUser.id}, ${pending.id})`;
  }

  // --- joining an account (chantier 9, lot 3, task 2) -------------------------
  if (sql && envFlag(process.env.OAUTH_TEST_TOKENS, false)) {
    const stamp = Date.now();
    const as = (token: string | null, method: string, path: string, body?: unknown) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}), 'X-Forwarded-For': someNet() },
      body: body === undefined ? undefined : JSON.stringify(body),
    }).then(async (res) => ({ status: res.status, json: await res.json().catch(() => null) as Json }));
    /** A tracker written straight into an account, with its own numbers. */
    const addTracker = async (userId: string, title: string, days: [number, string, string | null][], palette: string | null = null) => {
      const [{ rev }] = await sql`update users set rev = rev + 1 where id = ${userId} returning rev`;
      const [page] = await sql`insert into pages (user_id, title, palette, rev, edit_rev, content_rev) values (${userId}, ${title}, ${palette}, ${rev}, ${rev}, ${rev}) returning id`;
      await sql`insert into legends (page_id, color, label, position, rev, edit_rev) values (${page.id}, '#AAAAAA', 'Oui', 0, ${rev}, ${rev}), (${page.id}, '#BBBBBB', 'Non', 1, ${rev}, ${rev})`;
      for (const [day, color, comment] of days) {
        await sql`insert into cells (page_id, year, month, day, color, comment, rev, edit_rev) values (${page.id}, 2026, 1, ${day}, ${color}, ${comment}, ${rev}, ${rev})`;
      }
      return page.id as string;
    };
    const proveInto = async (token: string, mail: string) => {
      await knownCode(mail, '123456');
      return (await as(token, 'POST', '/api/auth/identity/prove', { email: mail, code: '123456', requestId: randomUUID() })).json;
    };

    // A free account with two trackers, and a phone without account with four.
    const mailA = `smoke-join-a-${stamp}@example.com`;
    const a = await codeSignIn(mailA);
    const other = await codeSignIn(mailA); // another phone of the account
    await addTracker(a.userId, 'Sport', [[1, '#AAAAAA', null], [2, '#BBBBBB', 'dur']]);
    await addTracker(a.userId, 'Humeur', [[3, '#AAAAAA', null]]);
    const b = await newInvisible();
    const phoneSport = await addTracker(b.id, 'Sport', [[2, '#BBBBBB', 'dur'], [1, '#AAAAAA', '']]); // identical, in another order, '' for no comment
    // …answered on the phone (chantier 5), never on the account: the account's twin takes its settings.
    await sql`update pages set cadence = 'occasional', scale = false, reminder = 'none', health_consent_at = '2026-12-02T08:15:00Z' where id = ${phoneSport}`;
    await sql`update legends set in_scale = false where page_id = ${phoneSport} and label = 'Non'`;
    await addTracker(b.id, 'Lecture', [[5, '#AAAAAA', 'roman']]);
    await addTracker(b.id, 'Humeur', [[4, '#BBBBBB', null]]); // the same name, not the same tracker
    await addTracker(b.id, 'Vide', []);
    const since = (await as(other.accessToken, 'GET', '/api/sync?since=0')).json.rev as number;
    const [sportBefore] = await sql`select id, content_rev from pages where user_id = ${a.userId} and title = 'Sport'`;

    const proof = await proveInto(b.json.accessToken, mailA);
    assert.equal(proof.exists, true);
    const preview = await as(b.json.accessToken, 'POST', '/api/auth/join/preview', { token: proof.token });
    assert.equal(preview.status, 200, JSON.stringify(preview.json));
    assert.deepEqual(
      [preview.json.phone.trackers, preview.json.phone.points, preview.json.account.trackers, preview.json.account.points, preview.json.added, preview.json.identical, preview.json.sameName, preview.json.emptyNotKept, preview.json.overFree],
      [4, 4, 2, 3, 3, 1, 1, false, true],
    );
    assert.equal((await sql`select 1 from users where id = ${b.id}`).length, 1, 'nothing changed before « Continuer »');

    const requestId = randomUUID();
    const joined = await as(b.json.accessToken, 'POST', '/api/auth/join', { token: proof.token, requestId, key: b.key });
    assert.equal(joined.status, 200, JSON.stringify(joined.json));
    assert.deepEqual([joined.json.userId, joined.json.added, typeof joined.json.accessToken], [a.userId, 3, 'string']);
    const titles = (await sql`select title from pages where user_id = ${a.userId} order by position, title`).map((r) => r.title);
    assert.deepEqual([...titles].sort(), ['Humeur', 'Humeur', 'Lecture', 'Sport', 'Vide'], 'three added, the identical one not twice');
    const [twin] = await sql`select cadence, scale, reminder from pages where id = ${sportBefore.id}`;
    assert.deepEqual({ ...twin }, { cadence: 'occasional', scale: false, reminder: 'none' }, 'the twin takes the phone\'s settings');
    assert.equal(new Date((await sql`select health_consent_at from pages where id = ${sportBefore.id}`)[0].health_consent_at).toISOString(), '2026-12-02T08:15:00.000Z', 'and the consent that came with them (open points)');
    assert.deepEqual((await sql`select label, in_scale from legends where page_id = ${sportBefore.id} order by position`).map((r) => [r.label, r.in_scale]), [['Oui', true], ['Non', false]]);
    assert.equal((await sql`select count(*)::int as n from pages where user_id = ${a.userId} and keep_free`)[0].n, 0, 'the join chooses nothing');
    const [lecture] = await sql`select c.comment from cells c join pages p on p.id = c.page_id where p.user_id = ${a.userId} and p.title = 'Lecture'`;
    assert.equal(lecture.comment, 'roman', 'points and comments intact');
    const [gone] = await sql`select reason, merged_into from deleted_accounts where user_id = ${b.id}`;
    assert.deepEqual([gone.reason, gone.merged_into], ['joined', a.userId]);
    assert.equal((await as(b.json.accessToken, 'GET', '/api/auth/me')).json.code, 'joined', 'the absorbed account\'s sessions say why');
    assert.equal((await postJson('/api/auth/key', { id: b.id, key: b.key })).json.code, 'joined', 'its key too — never « deleted », which would erase the copy');

    // The account's other phone gets the trackers at its next read, and the notice once; not the phone that joined.
    const pulled = (await as(other.accessToken, 'GET', `/api/sync?since=${since}`)).json;
    assert.equal(pulled.pages.filter((pg: Json) => ['Lecture', 'Humeur', 'Vide'].includes(pg.title)).length >= 3, true, JSON.stringify(pulled.pages.map((pg: Json) => pg.title)));
    assert.ok(pulled.legends.length >= 6, 'with their legends');
    assert.ok(Object.keys(pulled.cells).length >= 2, 'and their days');
    assert.deepEqual(pulled.notices, [{ kind: 'trackers_added', count: 3 }]);
    assert.deepEqual((await as(joined.json.accessToken, 'GET', `/api/sync?since=${since}`)).json.notices ?? [], [], 'the phone that joined says it itself');
    // The account's twin of the tracker left out: a deletion of it queued before, elsewhere, is set aside (H21).
    const queuedDelete = { id: randomUUID(), kind: 'page.delete', waited: true, base: Number(sportBefore.content_rev), data: { id: sportBefore.id } };
    const deleted = (await as(other.accessToken, 'POST', '/api/sync/mutations', { mutations: [queuedDelete] })).json.results[0];
    assert.equal(deleted.status, 'changed', JSON.stringify(deleted));
    assert.equal((await sql`select 1 from pages where id = ${sportBefore.id}`).length, 1, 'what the phone brought is still there');

    // The same request again, its answer lost and its session gone: the same answer, by the key.
    const replay = await as(null, 'POST', '/api/auth/join', { requestId, id: b.id, key: b.key });
    assert.deepEqual([replay.status, replay.json.added, replay.json.userId], [200, 3, a.userId]);
    assert.equal((await as(joined.json.accessToken, 'GET', '/api/auth/me')).status, 401, 'the session whose answer was lost is replaced');

    // A phone without a single point adds nothing; a purchase follows the account.
    const empty = await newInvisible();
    await addTracker(empty.id, 'Commencé', []);
    const mailF = `smoke-join-f-${stamp}@example.com`;
    const f = await codeSignIn(mailF);
    const emptyProof = await proveInto(empty.json.accessToken, mailF);
    const emptyPreview = (await as(empty.json.accessToken, 'POST', '/api/auth/join/preview', { token: emptyProof.token })).json;
    assert.deepEqual([emptyPreview.added, emptyPreview.emptyNotKept], [0, true]);
    assert.equal((await as(empty.json.accessToken, 'POST', '/api/auth/join', { token: emptyProof.token, requestId: randomUUID(), key: empty.key })).json.added, 0);
    const payer = await newInvisible();
    await addTracker(payer.id, 'Payé', [[1, '#AAAAAA', null]]);
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, active) values (${payer.id}, 'apple', 'premium_yearly', ${`smoke-join-${stamp}`}, true)`;
    const payerProof = await proveInto(payer.json.accessToken, mailF);
    assert.equal((await as(payer.json.accessToken, 'POST', '/api/auth/join/preview', { token: payerProof.token })).json.phone.premium, true);
    assert.equal((await as(payer.json.accessToken, 'POST', '/api/auth/join', { token: payerProof.token, requestId: randomUUID(), key: payer.key })).status, 200);
    assert.equal((await sql`select user_id from subscriptions where original_transaction_id = ${`smoke-join-${stamp}`}`)[0].user_id, f.userId, 'the purchase follows');

    // A webhook that still names the absorbed account reaches the one that absorbed it.
    if (webhookSecret) {
      assert.equal(await webhook({
        type: 'RENEWAL', id: `smoke-join-renew-${stamp}`, app_user_id: payer.id, environment: 'SANDBOX', store: 'APP_STORE',
        product_id: 'premium_yearly', original_transaction_id: `smoke-join-${stamp}`, transaction_id: `smoke-join-renew-${stamp}`,
        event_timestamp_ms: Date.now(), purchased_at_ms: Date.now(), expiration_at_ms: Date.now() + 30 * 24 * 3600 * 1000, currency: 'EUR', price: 1,
      }), 200);
      assert.equal((await sql`select user_id from subscription_events where rc_event_id = ${`smoke-join-renew-${stamp}`}`)[0].user_id, f.userId);
    }

    // The free limit: the join chooses nothing, 2 of the 5 trackers are locked (most active first), nothing is gone.
    const send = (token: string, mutations: Json[]) => as(token, 'POST', '/api/sync/mutations', { mutations });
    const mut = (kind: string, data: Json, more: Json = {}) => ({ id: randomUUID(), kind, waited: false, base: null, data, ...more });
    const aPages = await sql`select id from pages where user_id = ${a.userId}`;
    assert.equal(aPages.length, 5);
    const tries = await send(replay.json.accessToken, aPages.map((pg) => mut('cell.set', { pageId: pg.id, year: 2026, month: 2, day: 1, color: '#AAAAAA', comment: null })));
    assert.equal(tries.json.results.filter((r: Json) => r.status === 'rejected' && r.reason === 'locked').length, 2, JSON.stringify(tries.json));

    // What was queued under the absorbed account: a change whose answer was lost gets it again, a change that
    // waited is judged against the same numbers (not set aside), and a chosen tracker comes without its choice.
    const mailC = `smoke-join-c-${stamp}@example.com`;
    const c = await codeSignIn(mailC);
    const b2 = await newInvisible();
    const page2 = await addTracker(b2.id, 'Course', [[1, '#AAAAAA', null]]);
    await sql`update pages set keep_free = true where id = ${page2}`;
    const first = mut('cell.set', { pageId: page2, year: 2026, month: 3, day: 1, color: '#BBBBBB', comment: 'vite' }, { base: 0 });
    const firstAnswer = (await send(b2.json.accessToken, [first])).json.results[0];
    assert.equal(firstAnswer.status, 'applied');
    const b2Proof = await proveInto(b2.json.accessToken, mailC);
    const b2Joined = (await as(b2.json.accessToken, 'POST', '/api/auth/join', { token: b2Proof.token, requestId: randomUUID(), key: b2.key })).json;
    assert.equal((await sql`select keep_free from pages where id = ${page2}`)[0].keep_free, false);
    assert.deepEqual((await send(b2Joined.accessToken, [first])).json.results[0], firstAnswer, 'the stored answer, under the account that stays');
    const waited = (await send(b2Joined.accessToken, [mut('cell.set', { pageId: page2, year: 2026, month: 3, day: 1, color: '#AAAAAA', comment: null }, { waited: true, base: firstAnswer.revs.element })])).json.results[0];
    assert.equal(waited.status, 'applied', JSON.stringify(waited));
    assert.deepEqual((await as(b2Joined.accessToken, 'POST', '/api/auth/absorbed', { ids: [b2.id, randomUUID(), b.id] })).json.ids, [b2.id]);
    assert.deepEqual((await as(f.accessToken, 'POST', '/api/auth/absorbed', { ids: [b2.id] })).json.ids, [], 'nothing about another account');
    assert.equal((await postJson('/api/auth/invisible', { id: b2.id, key: b2.key })).json.code, 'joined');

    // A write to the phone's account racing the join: after it, the phone is told `joined`; before it, it moves.
    for (const writeFirst of [false, true]) {
      const racer = await newInvisible();
      const racerPage = await addTracker(racer.id, 'Course', [[2, '#AAAAAA', null]]);
      const racerProof = await proveInto(racer.json.accessToken, mailC);
      let joinCall: Promise<{ status: number; json: Json }> | undefined;
      let writeCall: Promise<{ status: number; json: Json }> | undefined;
      const write = () => send(racer.json.accessToken, [mut('cell.set', { pageId: racerPage, year: 2026, month: 3, day: 9, color: '#BBBBBB', comment: null })]);
      const join = () => as(racer.json.accessToken, 'POST', '/api/auth/join', { token: racerProof.token, requestId: randomUUID(), key: racer.key });
      await sql.begin(async (held) => {
        const tx = held as unknown as postgres.Sql; // postgres.js types a transaction without its call signature
        await tx`select 1 from users where id = ${racer.id} for update`;
        if (writeFirst) writeCall = write(); else joinCall = join();
        await untilALockWaits();
        if (writeFirst) joinCall = join(); else writeCall = write();
        await untilALockWaits(2);
      });
      const [joinDone, writeDone] = [await joinCall!, await writeCall!];
      assert.equal(joinDone.status, 200, JSON.stringify(joinDone.json));
      if (writeFirst) {
        assert.equal(writeDone.json.results?.[0]?.status, 'applied', JSON.stringify(writeDone.json));
        assert.equal((await sql`select p.user_id from cells c join pages p on p.id = c.page_id where c.page_id = ${racerPage} and c.day = 9`)[0]?.user_id, c.userId, 'the day written moved');
      } else {
        assert.deepEqual([writeDone.status, writeDone.json.code], [401, 'joined'], JSON.stringify(writeDone.json));
      }
    }

    // An identity that changed account between the proof and « Continuer »: refused, nothing moves.
    const mailG = `smoke-join-g-${stamp}@example.com`;
    const g = await codeSignIn(mailG);
    const mover = await newInvisible();
    await addTracker(mover.id, 'Reste', [[1, '#AAAAAA', null]]);
    const moverProof = await proveInto(mover.json.accessToken, mailG);
    await sql`update users set email = ${`smoke-join-g2-${stamp}@example.com`} where id = ${g.userId}`;
    assert.equal((await as(mover.json.accessToken, 'POST', '/api/auth/join/preview', { token: moverProof.token })).json.code, 'identity_moved');
    const moved = await as(mover.json.accessToken, 'POST', '/api/auth/join', { token: moverProof.token, requestId: randomUUID(), key: mover.key });
    assert.deepEqual([moved.status, moved.json.code], [409, 'identity_moved']);
    assert.equal((await sql`select count(*)::int as n from pages where user_id = ${mover.id}`)[0].n, 1);

    // Apple on an address that has an account: linked to it at « Continuer », never before (case 24).
    const apple = await newInvisible();
    const appleToken = `test:apple:join-${stamp}:${mailG.replace('-g-', '-g2-')}:true`;
    assert.equal((await as(apple.json.accessToken, 'POST', '/api/auth/identity/prove', { provider: 'apple', identityToken: appleToken, requestId: randomUUID() })).json.code, 'email_taken');
    await knownCode(mailG.replace('-g-', '-g2-'), '555555');
    const appleProof = (await as(apple.json.accessToken, 'POST', '/api/auth/identity/prove', { provider: 'apple', identityToken: appleToken, code: '555555', requestId: randomUUID() })).json;
    assert.equal(appleProof.exists, true);
    assert.equal((await as(apple.json.accessToken, 'POST', '/api/auth/join', { token: appleProof.token, requestId: randomUUID(), key: apple.key })).status, 200);
    assert.equal((await sql`select user_id from oauth_accounts where provider = 'apple' and subject = ${`join-${stamp}`}`)[0]?.user_id, g.userId);

    for (const t of [a.accessToken, f.accessToken, c.accessToken, g.accessToken, mover.json.accessToken]) await as(t, 'DELETE', '/api/auth/account');
  }

  // --- case 77, the new address taken (chantier 9, lot 3, task 3) ------------
  if (sql && envFlag(process.env.OAUTH_TEST_TOKENS, false)) {
    const stamp = Date.now();
    const argon2 = (await import('argon2')).default;
    const as = (token: string, method: string, path: string, body?: unknown) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Forwarded-For': someNet() },
      body: body === undefined ? undefined : JSON.stringify(body),
    }).then(async (res) => ({ status: res.status, json: await res.json().catch(() => null) as Json }));
    const addTracker = async (userId: string, title: string, days: number[]) => {
      const [{ rev }] = await sql`update users set rev = rev + 1 where id = ${userId} returning rev`;
      const [page] = await sql`insert into pages (user_id, title, rev, edit_rev, content_rev) values (${userId}, ${title}, ${rev}, ${rev}, ${rev}) returning id`;
      for (const day of days) await sql`insert into cells (page_id, year, month, day, color, rev, edit_rev) values (${page.id}, 2026, 1, ${day}, '#AAAAAA', ${rev}, ${rev})`;
      return page.id as string;
    };
    /** A fresh proof of [token]'s account, a code to its address [address]. */
    const prove = async (token: string, address: string) => {
      await knownCode(address, '121212');
      assert.equal((await as(token, 'POST', '/api/auth/proof', { code: '121212' })).status, 200);
    };
    const change = async (token: string, newEmail: string, code: string, requestId = randomUUID()) => {
      await knownCode(newEmail, code);
      return as(token, 'POST', '/api/auth/email/change', { newEmail, newCode: code, requestId });
    };
    const undoToken = async (userId: string) => {
      const token = randomBytes(32).toString('base64url');
      await sql`update email_changes set token_hash = ${createHash('sha256').update(token).digest('hex')}
        where id = (select id from email_changes where user_id = ${userId} order by created_at desc limit 1)`;
      return token;
    };

    const mailMine = `smoke-merge-mine-${stamp}@example.com`;
    const mine = await codeSignIn(mailMine);
    await addTracker(mine.userId, 'Mien', [1, 2]);

    // The address of an empty account: that account is replaced, its identities pass, its phones are told.
    const mailEmpty = `smoke-merge-empty-${stamp}@example.com`;
    const empty = await codeSignIn(mailEmpty);
    await addTracker(empty.userId, 'Commencé', []);
    await sql`insert into oauth_accounts (provider, subject, user_id) values ('google', ${`merge-empty-${stamp}`}, ${empty.userId})`;
    const replaced = await change(mine.accessToken, mailEmpty, '232323');
    assert.equal(replaced.status, 200, JSON.stringify(replaced.json));
    assert.deepEqual([replaced.json.email, replaced.json.replaced], [mailEmpty, true], '« Un compte vide existait à cette adresse : il a été remplacé. »');
    assert.equal((await as(empty.accessToken, 'GET', '/api/auth/me')).json.code, 'merged');
    assert.deepEqual(Object.values((await sql`select reason, merged_into from deleted_accounts where user_id = ${empty.userId}`)[0]), ['merged', mine.userId]);
    assert.equal((await sql`select user_id from oauth_accounts where subject = ${`merge-empty-${stamp}`}`)[0].user_id, mine.userId);
    assert.equal((await sql`select count(*)::int as n from pages where user_id = ${mine.userId}`)[0].n, 1, 'its empty tracker is not kept');
    // Its undo link still works, and takes back what came with the empty account.
    const emptyUndo = await undoToken(mine.userId);
    const undone = await fetch(`${BASE}/account/email-undo?lang=fr`, {
      method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded', 'Sec-Fetch-Site': 'same-origin' }, body: `token=${emptyUndo}`,
    });
    assert.equal(undone.status, 200);
    assert.equal((await sql`select email from users where id = ${mine.userId}`)[0].email, mailMine);
    assert.equal((await sql`select 1 from oauth_accounts where subject = ${`merge-empty-${stamp}`}`).length, 0, 'the identity that came with it goes');
    const mine2 = await codeSignIn(mailMine); // the undo signed every phone out

    // The address of an account with points: « Ce compte existe déjà », nothing changes before « Réunir ».
    const mailOther = `smoke-merge-other-${stamp}@example.com`;
    const other = await codeSignIn(mailOther);
    await addTracker(other.userId, 'Autre', [3]);
    await sql`insert into oauth_accounts (provider, subject, user_id) values ('apple', ${`merge-other-${stamp}`}, ${other.userId})`;
    await sql`update users set password_hash = ${await argon2.hash('Autre-mot-de-passe-1', { type: argon2.argon2id })} where id = ${other.userId}`;
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, active) values (${other.userId}, 'apple', 'premium_yearly', ${`smoke-merge-${stamp}`}, true)`;
    const requestId = randomUUID();
    const exists = await change(mine2.accessToken, mailOther, '343434', requestId);
    assert.deepEqual([exists.status, exists.json.code, typeof exists.json.token, exists.json.passwordNotice], [409, 'account_exists', 'string', false], JSON.stringify(exists.json));
    const again = await as(mine2.accessToken, 'POST', '/api/auth/email/change', { newEmail: mailOther, newCode: '343434', requestId });
    assert.deepEqual([again.status, again.json.code], [409, 'account_exists'], 'its answer lost: the same, without a new code');
    assert.equal((await sql`select email from users where id = ${mine2.userId}`)[0].email, mailMine, 'nothing changed');
    const preview = (await as(mine2.accessToken, 'POST', '/api/auth/join/preview', { token: again.json.token })).json;
    assert.deepEqual([preview.merge, preview.phone.trackers, preview.phone.premium, preview.account.trackers, preview.added], [true, 1, true, 1, 1], JSON.stringify(preview));
    const otherPhone = await codeSignIn(mailMine); // another phone of the same account
    assert.equal(otherPhone.userId, mine2.userId);
    assert.equal((await as(otherPhone.accessToken, 'POST', '/api/auth/merge', { token: again.json.token, requestId: randomUUID() })).json.code, 'invalid_proof', 'only the session that changed the address');
    const mergeId = randomUUID();
    const merged = await as(mine2.accessToken, 'POST', '/api/auth/merge', { token: again.json.token, requestId: mergeId });
    assert.equal(merged.status, 200, JSON.stringify(merged.json));
    assert.deepEqual([merged.json.email, merged.json.added], [mailOther, 1]);
    assert.deepEqual((await sql`select title from pages where user_id = ${mine2.userId} order by position`).map((r) => r.title), ['Mien', 'Autre']);
    assert.equal((await sql`select user_id from subscriptions where original_transaction_id = ${`smoke-merge-${stamp}`}`)[0].user_id, mine2.userId, 'its purchase follows');
    assert.equal((await sql`select user_id from oauth_accounts where subject = ${`merge-other-${stamp}`}`)[0].user_id, mine2.userId, 'and its Apple');
    assert.equal((await as(other.accessToken, 'GET', '/api/auth/me')).json.code, 'merged', '« Ce compte a été réuni avec un autre. Reconnectez-vous. »');
    assert.notEqual((await postJson('/api/auth/login', { email: mailOther, password: 'Autre-mot-de-passe-1' })).status, 200, 'its password no longer opens anything');
    assert.equal((await as(mine2.accessToken, 'POST', '/api/auth/merge', { token: again.json.token, requestId: mergeId })).json.added, 1, 'the same again: the same answer');
    assert.equal((await sql`select 1 from email_changes where user_id = ${mine2.userId} and new_email = ${mailOther}`).length, 0, 'no undo link: the e-mail says to write to support');

    // An account with a purchase and not a single point is not empty: never replaced.
    const mailPayer = `smoke-merge-payer-${stamp}@example.com`;
    const payer = await codeSignIn(mailPayer);
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, active) values (${payer.userId}, 'apple', 'premium_lifetime', ${`smoke-merge-payer-${stamp}`}, true)`;
    await prove(mine2.accessToken, mailOther);
    assert.equal((await change(mine2.accessToken, mailPayer, '565656')).json.code, 'account_exists');
    await as(payer.accessToken, 'DELETE', '/api/auth/account');

    // An address of today, never proved, with a password: the notice of case 70; « Ce n'est pas moi » removes it.
    const mailLegacy = `smoke-merge-legacy-${stamp}@example.com`;
    const [legacy] = await sql`insert into users (email, password_hash) values (${mailLegacy}, ${await argon2.hash('old-password', { type: argon2.argon2id })}) returning id`;
    await addTracker(legacy.id, 'Ancien', [4]);
    await prove(mine2.accessToken, mailOther);
    const notice = await change(mine2.accessToken, mailLegacy, '454545');
    assert.deepEqual([notice.json.code, notice.json.passwordNotice], ['account_exists', true]);
    assert.equal((await as(mine2.accessToken, 'POST', '/api/auth/identity/disown', { token: notice.json.token })).status, 200);
    assert.equal((await sql`select password_hash from users where id = ${legacy.id}`)[0].password_hash, null);
    // A merge token is not a join: an attached account never joins another.
    assert.equal((await as(mine2.accessToken, 'POST', '/api/auth/join', { token: notice.json.token, requestId: randomUUID(), key: randomBytes(32).toString('base64url') })).status >= 400, true);

    await as(mine2.accessToken, 'DELETE', '/api/auth/account');
    await sql`delete from users where id = ${legacy.id}`;
  }

  // --- the invitation and the measure (chantier 9, lot 3, task 4) -------------
  if (sql && envFlag(process.env.OAUTH_TEST_TOKENS, false)) {
    const stamp = Date.now();
    const as = (token: string, method: string, path: string, body?: unknown) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Forwarded-For': someNet() },
      body: body === undefined ? undefined : JSON.stringify(body),
    }).then(async (res) => ({ status: res.status, json: await res.json().catch(() => null) as Json }));
    /** This week's count of [kind] (counts only, no account). */
    const count = async (kind: string) => Number((await sql`select coalesce(sum(count), 0)::int as n from sync_stats
      where kind = ${kind} and week = date_trunc('week', now() at time zone 'UTC')::date`)[0].n);
    const counted = async (kind: string, act: () => Promise<unknown>) => {
      const before = await count(kind);
      await act();
      return (await count(kind)) - before;
    };
    const proveInto = async (token: string, mail: string) => {
      await knownCode(mail, '123456');
      return (await as(token, 'POST', '/api/auth/identity/prove', { email: mail, code: '123456', requestId: randomUUID() })).json;
    };

    // The invitation (case 11): each threshold claimed once, whatever the device; the profile says what was shown.
    let invisible!: Awaited<ReturnType<typeof newInvisible>>;
    assert.equal(await counted('account.created.invisible', async () => { invisible = await newInvisible(); }), 1);
    const claim = (threshold: number) => as(invisible.json.accessToken, 'POST', '/api/auth/invitation', { threshold });
    assert.deepEqual((await claim(3)).json, { claimed: true });
    assert.deepEqual((await claim(3)).json, { claimed: false }, 'another device, or the same again: never twice');
    assert.deepEqual((await claim(7)).json, { claimed: true });
    assert.deepEqual((await claim(3)).json, { claimed: false });
    assert.equal((await claim(5)).status, 400);
    assert.equal((await as(invisible.json.accessToken, 'GET', '/api/auth/me')).json.invitationsShown, 7);

    // Attached later: by age and purchase, once — not again on a replay.
    const proof = await proveInto(invisible.json.accessToken, `smoke-measure-attach-${stamp}@example.com`);
    assert.equal(await counted('account.attached_later.d0.free', () => as(invisible.json.accessToken, 'POST', '/api/auth/attach', { token: proof.token })), 1);
    assert.equal(await counted('account.attached_later.d0.free', () => as(invisible.json.accessToken, 'POST', '/api/auth/attach', { token: proof.token })), 0);

    // Created and signed in by code; deleted.
    const mail = `smoke-measure-code-${stamp}@example.com`;
    let byCode!: Json;
    assert.equal(await counted('account.created.code', async () => { byCode = await codeSignIn(mail); }), 1);
    assert.equal(await counted('account.signin.code', () => codeSignIn(mail)), 1);

    // Joined, once.
    const joiner = await newInvisible();
    await sql`update users set created_at = now() - interval '4 days' where id = ${joiner.id}`;
    const joinProof = await proveInto(joiner.json.accessToken, mail);
    const requestId = randomUUID();
    assert.equal(await counted('account.joined.d3_6.free', () => as(joiner.json.accessToken, 'POST', '/api/auth/join', { token: joinProof.token, requestId, key: joiner.key })), 1);
    assert.equal(await counted('account.joined.d3_6.free', () => fetch(`${BASE}/api/auth/join`, {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ requestId, id: joiner.id, key: joiner.key }),
    })), 0, 'not on a replay');

    // Case 77: replaced, and merged.
    const emptyMail = `smoke-measure-empty-${stamp}@example.com`;
    await codeSignIn(emptyMail);
    await knownCode(emptyMail, '676767');
    assert.equal(await counted('account.replaced', () => as(byCode.accessToken, 'POST', '/api/auth/email/change', { newEmail: emptyMail, newCode: '676767' })), 1);
    const fullMail = `smoke-measure-full-${stamp}@example.com`;
    const full = await codeSignIn(fullMail);
    const [page] = await sql`insert into pages (user_id, title) values (${full.userId}, 'Plein') returning id`;
    await sql`insert into cells (page_id, year, month, day, color) values (${page.id}, 2026, 1, 1, '#AAAAAA')`;
    await knownCode(emptyMail, '787878');
    assert.equal((await as(byCode.accessToken, 'POST', '/api/auth/proof', { code: '787878' })).status, 200);
    await knownCode(fullMail, '898989');
    const exists = (await as(byCode.accessToken, 'POST', '/api/auth/email/change', { newEmail: fullMail, newCode: '898989' })).json;
    assert.equal(await counted('account.merged', () => as(byCode.accessToken, 'POST', '/api/auth/merge', { token: exists.token, requestId: randomUUID() })), 1);

    assert.equal(await counted('account.deleted', () => as(byCode.accessToken, 'DELETE', '/api/auth/account')), 1);
    await as(invisible.json.accessToken, 'DELETE', '/api/auth/account');

    // Codes never typed, counted when they are purged (per address and day).
    await sql`insert into email_codes (address, code_digest, expires_at, sent_at) values (${`smoke-measure-unused-${stamp}@example.com`}, 'x', now() - interval '2 days', now() - interval '2 days')`;
    const { purgeEmailCodes } = await import('../src/lib/emailCodes.js');
    assert.ok(await counted('account.codes_never_entered', () => purgeEmailCodes(new Date())) >= 1);
    assert.equal((await sql`select 1 from email_codes where address = ${`smoke-measure-unused-${stamp}@example.com`}`).length, 0);
  }

  // --- the review of lot 3 (chantier 9) -------------------------------------
  if (sql && envFlag(process.env.OAUTH_TEST_TOKENS, false)) {
    const stamp = Date.now();
    const argon2 = (await import('argon2')).default;
    const as = (token: string | null, method: string, path: string, body?: unknown) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}), 'X-Forwarded-For': someNet() },
      body: body === undefined ? undefined : JSON.stringify(body),
    }).then(async (res) => ({ status: res.status, json: await res.json().catch(() => null) as Json }));
    const proveInto = async (token: string, mail: string, code = '123456') => {
      await knownCode(mail, code);
      return as(token, 'POST', '/api/auth/identity/prove', { email: mail, code, requestId: randomUUID() });
    };

    // I4: a renewal of an absorbed account never says « deleted » (the state between its two reads, made by hand).
    const absorbed = await newInvisible();
    const absorber = await codeSignIn(`smoke-review-absorber-${stamp}@example.com`);
    await sql.begin(async (held) => {
      const tx = held as unknown as postgres.Sql; // postgres.js types a transaction without its call signature
      await tx`set local session_replication_role = replica`; // keeps its tokens: the instant a join commits between two reads
      await tx`delete from users where id = ${absorbed.id}`;
      await tx`insert into deleted_accounts (user_id, reason, merged_into) values (${absorbed.id}, 'joined', ${absorber.userId})`;
    });
    const renewed = await postJson('/api/auth/refresh', { refreshToken: absorbed.json.refreshToken });
    assert.deepEqual([renewed.status, renewed.json.code], [401, 'joined'], 'never `account_deleted`, which erases the copy');
    await sql`delete from refresh_tokens where user_id = ${absorbed.id}`;
    await sql`delete from sessions where user_id = ${absorbed.id}`;
    await sql`delete from account_keys where user_id = ${absorbed.id}`;

    // M2: the address taken between the proof and « Créer »: « Ce compte existe déjà » with the same proof.
    const late = await newInvisible();
    const lateMail = `smoke-review-late-${stamp}@example.com`;
    const lateProof = (await proveInto(late.json.accessToken, lateMail)).json;
    assert.equal(lateProof.exists, false);
    const [squatter] = await sql`insert into users (email, password_hash) values (${lateMail}, ${await argon2.hash('pw-of-today', { type: argon2.argon2id })}) returning id`;
    const lateAttach = await as(late.json.accessToken, 'POST', '/api/auth/attach', { token: lateProof.token });
    assert.deepEqual([lateAttach.status, lateAttach.json.code, lateAttach.json.passwordNotice], [409, 'account_exists', true]);
    assert.equal((await as(late.json.accessToken, 'POST', '/api/auth/join/preview', { token: lateProof.token })).status, 200, 'the proof serves the preview');

    // M7: « Ce n'est pas moi » only where the notice was said.
    const quiet = await proveInto(late.json.accessToken, `smoke-review-absorber-${stamp}@example.com`, '343434');
    assert.equal(quiet.json.passwordNotice, false);
    await givePassword(`smoke-review-absorber-${stamp}@example.com`, 'Absorbeur-de-2026');
    assert.equal((await as(late.json.accessToken, 'POST', '/api/auth/identity/disown', { token: quiet.json.token })).status, 400);
    assert.notEqual((await sql`select password_hash from users where id = ${absorber.userId}`)[0].password_hash, null);

    // M6: a proof serves the session that made it; its replay by id needs the key.
    const twin = await postJson('/api/auth/key', { id: late.id, key: late.key });
    const own = await proveInto(late.json.accessToken, `smoke-review-own-${stamp}@example.com`, '454545');
    assert.equal((await as(twin.json.accessToken, 'POST', '/api/auth/attach', { token: own.json.token })).status, 400, 'not from another session of the account');
    const pendingId = randomUUID();
    const pendingKey = randomBytes(32).toString('base64url');
    const requestId = randomUUID();
    await knownCode(`smoke-review-pending-${stamp}@example.com`, '565656');
    const born = await postJson('/api/auth/identity/prove', { id: pendingId, key: pendingKey, email: `smoke-review-pending-${stamp}@example.com`, code: '565656', requestId });
    assert.equal(born.status, 200, JSON.stringify(born.json));
    const wrongKey = await postJson('/api/auth/identity/prove', { id: pendingId, key: randomBytes(32).toString('base64url'), email: `smoke-review-pending-${stamp}@example.com`, code: '565656', requestId });
    assert.notEqual(wrongKey.status, 200, 'its lost answer, asked again, needs the key');

    // M5: a held address says so only after its code.
    const mover = await codeSignIn(`smoke-review-old-${stamp}@example.com`);
    await knownCode(`smoke-review-new-${stamp}@example.com`, '676767');
    assert.equal((await as(mover.accessToken, 'POST', '/api/auth/email/change', { newEmail: `smoke-review-new-${stamp}@example.com`, newCode: '676767' })).status, 200);
    await knownCode(`smoke-review-old-${stamp}@example.com`, '787878');
    const wrongCode = await as(late.json.accessToken, 'POST', '/api/auth/identity/prove', { email: `smoke-review-old-${stamp}@example.com`, code: '000000', requestId: randomUUID() });
    assert.notEqual(wrongCode.json.code, 'held_address', 'nothing about the address before its code');

    // M8: Apple linked elsewhere at the very moment of « Créer »: refused, and the key stays.
    const racer = await newInvisible();
    const subject = `smoke-review-race-${stamp}`;
    const appleProof = (await as(racer.json.accessToken, 'POST', '/api/auth/identity/prove', { provider: 'apple', identityToken: `test:apple:${subject}:x-${stamp}@example.com:false`, requestId: randomUUID() })).json;
    assert.equal(appleProof.exists, false);
    let attachCall: Promise<{ status: number; json: Json }> | undefined;
    await sql.begin(async (held) => {
      const tx = held as unknown as postgres.Sql; // postgres.js types a transaction without its call signature
      await tx`insert into oauth_accounts (provider, subject, user_id) values ('apple', ${subject}, ${mover.userId})`;
      attachCall = as(racer.json.accessToken, 'POST', '/api/auth/attach', { token: appleProof.token });
      await new Promise((r) => setTimeout(r, 400));
    });
    const raced = await attachCall!;
    assert.deepEqual([raced.status, raced.json.code], [409, 'account_exists'], JSON.stringify(raced.json));
    assert.equal((await sql`select 1 from account_keys where user_id = ${racer.id}`).length, 1, 'never an account with neither key nor identity');

    // M11: /invisible on an account attached since says so.
    const attached = await newInvisible();
    const attachedProof = (await proveInto(attached.json.accessToken, `smoke-review-attached-${stamp}@example.com`, '898989')).json;
    assert.equal((await as(attached.json.accessToken, 'POST', '/api/auth/attach', { token: attachedProof.token })).status, 200);
    const again = await postJson('/api/auth/invisible', { id: attached.id, key: attached.key });
    assert.deepEqual([again.status, again.json.code], [401, 'identity_added']);

    for (const t of [absorber.accessToken, late.json.accessToken, mover.accessToken, racer.json.accessToken, attached.json.accessToken]) await as(t, 'DELETE', '/api/auth/account');
    await sql`delete from users where id in (${squatter.id}, ${pendingId})`;
  }

  // --- every change tells the account's other phones: `sync` (I1) ---------
  {
    const socket = new WebSocket(`${BASE.replace(/^http/, 'ws')}/ws`);
    const received: string[] = [];
    await new Promise<void>((resolve, reject) => {
      socket.on('open', () => socket.send(JSON.stringify({ type: 'auth', token: access })));
      socket.on('message', (raw) => {
        const { event } = JSON.parse(String(raw)) as { event: string };
        if (event === 'auth:ok') resolve();
        received.push(event);
      });
      socket.on('error', reject);
    });
    const syncAfter = async (what: string, write: () => Promise<unknown>) => {
      received.length = 0;
      await write();
      for (let i = 0; i < 40 && !received.includes('sync'); i++) await new Promise((r) => setTimeout(r, 25));
      assert.ok(received.includes('sync'), `${what} tells the other phones (sync)`);
    };
    await syncAfter('a day written by app 1.4.0', () => call('PUT', `/api/cells/${pageId}`, { year: 2026, month: 6, day: 6, color: '#123456' }));
    await syncAfter('a day erased by app 1.4.0', () => call('DELETE', `/api/cells/${pageId}`, { year: 2026, month: 6, day: 6 }));
    await syncAfter('a tracker renamed by app 1.4.0', () => call('PATCH', `/api/pages/${pageId}`, { title: 'Renamed' }));
    await syncAfter('a setting changed by app 1.4.0', () => call('PATCH', '/api/auth/settings', { theme: 'defaultTheme' }));
    await syncAfter('a setting sent by a phone', () => call('POST', '/api/sync/mutations', {
      mutations: [{ id: randomUUID(), kind: 'setting.set', waited: false, base: null, data: { key: 'language', value: 'en' } }],
    }));
    socket.close();
  }

  // --- the site: store buttons go through /go/*, unknown paths are 404 -------
  {
    const IPHONE = 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.6 Mobile/15E148 Safari/604.1';
    const ANDROID = 'Mozilla/5.0 (Linux; Android 15; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/138.0.0.0 Mobile Safari/537.36';
    // The suite is not a visitor: `DNT: 1` keeps these requests out of the
    // audience counter, on the production site too.
    // A page as its words read: a French page puts a non-breaking space before « : ; ? ! % » and after «
    // (src/routes/legalTypography.test.ts checks it); the phrases below are written with plain spaces.
    // The landing page has an address of its own (src/lib/siteHosts.ts):
    // against production, where the server is known by the app's, the page
    // is asked there, and so is the opt-out page, which lives where visits
    // are counted. The other pages stay where the app looks for them.
    const landingBase = new URL(BASE).hostname === APP_HOST ? LANDING_ORIGIN : BASE;
    const site = async (path: string, headers: Record<string, string> = {}) => {
      const res = await fetch(`${/^\/(\?|$|privacy\/audience)/.test(path) ? landingBase : BASE}${path}`, { redirect: 'manual', headers: { dnt: '1', ...headers } });
      const text = (await res.text()).replace(/\u00A0/g, ' ');
      return new Response([204, 304].includes(res.status) ? null : text, { status: res.status, statusText: res.statusText, headers: res.headers });
    };

    const res = await site('/?utm_source=pinterest&utm_campaign=mood-en');
    assert.equal(res.status, 200);
    assert.equal(res.headers.get('referrer-policy'), 'no-referrer', 'a link followed from the page does not say which page the visitor was on');
    const html = await res.text();
    assert.ok(html.includes('href="/go/play?lang=en&amp;utm_source=pinterest&amp;utm_campaign=mood-en"'), 'the Play button carries the page language and the campaign');
    assert.ok(html.includes('href="/go/apple?lang=en&amp;utm_source=pinterest&amp;utm_campaign=mood-en"'), 'the App Store button carries the page language and the campaign');
    assert.ok(!html.includes('apps.apple.com') && !html.includes('play.google.com'), 'the page links to the stores through the site only');
    const plain = await (await site('/')).text();
    assert.ok(plain.includes('href="/go/apple?lang=en"') && plain.includes('href="/go/play?lang=en"'), 'an unknown device sees both stores, without a campaign');
    const buttons = plain.match(/<a class="btn-store"[^>]*>/g) ?? [];
    assert.ok(buttons.length >= 2 && buttons.every((a) => a.includes('referrerpolicy="strict-origin-when-cross-origin"')), 'only the store buttons tell the store where the visitor comes from');
    assert.ok(buttons.every((a) => !a.includes('target=')), 'a store button opens in place: a new tab that only redirects would stay behind, empty');
    assert.ok((await (await site('/?lang=fr')).text()).includes('href="/go/apple?lang=fr"'), 'the button carries the language of the page');
    assert.ok(html.includes(`<link rel="canonical" href="${LANDING_ORIGIN}/" />`), 'the page gives its own address, wherever it is asked');

    // The same pages answer at the landing page's address: Play's listing gives the privacy policy there
    // since 2026-12-22, and the next App Store listing may give all three (store-listing/README.md).
    for (const path of ['/privacy', '/terms', '/contact']) {
      assert.equal((await fetch(`${landingBase}${path}`, { redirect: 'manual', headers: { dnt: '1' } })).status, 200, `${path} answers at the landing page's address`);
    }

    // Asked at the app's address, the landing page has moved to its own,
    // with the campaign the visitor came with. The server is told it is
    // asked there as a proxy would tell it (local), or simply is (production).
    const asApp: Record<string, string> | null = isLoopbackUrl(BASE) ? { 'x-forwarded-host': APP_HOST } : new URL(BASE).hostname === APP_HOST ? {} : null;
    if (asApp !== null) {
      const atApp = (path: string, headers: Record<string, string>) => fetch(`${BASE}${path}`, { redirect: 'manual', headers: { ...asApp, ...headers } });
      const moved = await atApp('/?utm_source=pinterest&utm_campaign=mood-en', { dnt: '1' });
      assert.equal(moved.status, 301, 'asked at the app\'s address, the landing page has moved');
      assert.equal(moved.headers.get('location'), `${LANDING_ORIGIN}/?utm_source=pinterest&utm_campaign=mood-en`, 'with the campaign the visitor came with');
      assert.equal(moved.headers.get('cache-control'), 'no-store', 'asked again each time: the answer depends on a choice the visitor can make later');
      assert.equal(moved.headers.get('referrer-policy'), 'strict-origin-when-cross-origin', 'the request sent on still says which site the visitor comes from');
      assert.equal((await fetch(`${BASE}/`, { method: 'HEAD', redirect: 'manual', headers: { dnt: '1', ...asApp } })).status, 301, 'a HEAD request is told the same');
      // The choice not to be counted is a cookie of the address it was made at: it cannot follow the visitor.
      assert.equal((await atApp('/', { cookie: 'dd_noaudience=1' })).status, 200, 'a visitor who asked here not to be counted keeps the page here');
      // The stores send people to these here (flutter_app/docs/store-listing/README.md): the App Store's
      // support link is /contact, Play's privacy policy is /privacy, both descriptions give /terms.
      for (const path of ['/privacy', '/terms', '/contact', '/favicon.png']) {
        assert.equal((await atApp(path, { dnt: '1' })).status, 200, `${path} stays at the app's address`);
      }
      assert.equal((await atApp('/go/play', { dnt: '1' })).status, 302, 'a store button still answers at the app\'s address');
      // The opt-out page lives where visits are counted: a choice made at the app's address would have no effect.
      const choicePage = await atApp('/privacy/audience?lang=fr', {});
      assert.equal(choicePage.status, 302, 'the opt-out page asked at the app\'s address has moved');
      assert.equal(choicePage.headers.get('location'), `${LANDING_ORIGIN}/privacy/audience?lang=fr`);
      const stalePost = await fetch(`${BASE}/privacy/audience?lang=fr`, {
        method: 'POST', redirect: 'manual', body: 'choice=out',
        headers: { ...asApp, 'content-type': 'application/x-www-form-urlencoded', 'sec-fetch-site': 'same-origin' },
      });
      assert.equal(stalePost.status, 303, 'a form left open at the app\'s address is sent to the page that has an effect');
      assert.equal(stalePost.headers.get('location'), `${LANDING_ORIGIN}/privacy/audience?lang=fr`);
      assert.equal(stalePost.headers.get('set-cookie'), null, 'and records nothing there');
    } else {
      console.log('smoke: the landing page\'s move is not checked (the server is neither local nor at the app\'s address)');
    }
    // A parameter written with brackets is not a string: it is ignored, not a 500.
    assert.equal((await site('/?lang[toString]=x&utm_source[toString]=y')).status, 200, 'a parameter of the wrong shape does not break the page');
    assert.equal((await site('/go/apple?lang[toString]=x&utm_source[toString]=y&utm_campaign[toString]=z')).status, 302, 'nor a store button');
    assert.equal((await site('/privacy?lang[toString]=x')).status, 200, 'nor a legal page');
    assert.equal((await site('/nope?lang[toString]=x')).status, 404, 'nor the 404 page');
    // One store per platform; both when the device can't be told.
    const iphone = await (await site('/', { 'user-agent': IPHONE })).text();
    assert.ok(iphone.includes('/go/apple') && !iphone.includes('/go/play'), 'an iPhone sees the App Store only');
    const android = await (await site('/', { 'user-agent': ANDROID })).text();
    assert.ok(android.includes('/go/play') && !android.includes('/go/apple'), 'an Android device sees Google Play only');

    // The buttons redirect to the store, with the campaign.
    let go = await site('/go/play?utm_source=pinterest&utm_campaign=mood-en');
    assert.equal(go.status, 302, 'the Play button redirects');
    assert.equal(go.headers.get('location'), 'https://play.google.com/store/apps/details?id=app.mydiandian&referrer=utm_source%3Dpinterest%26utm_campaign%3Dmood-en');
    assert.equal(go.headers.get('cache-control'), 'no-store', 'every tap reaches the server');
    assert.equal(go.headers.get('referrer-policy'), 'strict-origin-when-cross-origin');
    go = await site('/go/play');
    assert.equal(go.headers.get('location'), 'https://play.google.com/store/apps/details?id=app.mydiandian');
    go = await site('/go/apple?utm_source=pinterest&utm_campaign=mood-en');
    assert.equal(go.status, 302, 'the App Store button redirects');
    const apple = go.headers.get('location') ?? '';
    assert.ok(apple.startsWith('https://apps.apple.com/app/id6761432329'), apple);
    // With a provider token on the server, the campaign is the source alone (one name per source).
    if (apple.includes('ct=')) assert.ok(apple.includes('ct=pinterest&') && !apple.includes('mood'), apple);
    assert.equal((await site('/go/amazon')).status, 404, 'there are two stores');

    // Unknown paths are not the home page any more: scanners would count as visits.
    const lost = await site('/wp-login.php');
    assert.equal(lost.status, 404, 'an unknown path is a 404');
    assert.ok((await lost.text()).includes('href="/"'), 'with a way back to the site');
    const lostApi = await site('/api/nope');
    assert.equal(lostApi.status, 404);
    assert.deepEqual(await lostApi.json(), { error: 'Not found' }, 'an unknown API path answers JSON');
    for (const path of ['/privacy', '/terms', '/legal', '/contact', '/about', '/delete-account', '/app-ads.txt', '/favicon.png', '/robots.txt']) {
      assert.equal((await site(path)).status, 200, `${path} is still there`);
    }
    assert.equal((await site('/privacy')).headers.get('referrer-policy'), 'no-referrer', 'the other pages keep the strict policy');
    assert.ok((await (await site('/robots.txt')).text()).includes('Disallow: /go/'), 'polite robots do not follow the store buttons');

    // Nothing on the site is loaded from a third party: its fonts are served
    // from here (docs/REGISTRE.md). Fetched from Google, they gave it the
    // address of every visitor.
    for (const path of ['/', '/privacy', '/terms', '/legal', '/contact', '/about', '/delete-account', '/privacy/audience', '/no-such-page']) {
      const page = await site(path);
      const body = await page.text();
      assert.ok(!/googleapis|gstatic/.test(body), `${path} loads nothing from Google`);
      assert.ok(!/googleapis|gstatic/.test(page.headers.get('content-security-policy') ?? ''), `${path}: the content security policy allows no font host but this one`);
      assert.ok(body.includes('href="/fonts/fonts.css"'), `${path} loads the site's own fonts`);
    }
    const fontsCss = await site('/fonts/fonts.css');
    assert.equal(fontsCss.status, 200, 'the font stylesheet is served');
    assert.match(fontsCss.headers.get('content-type') ?? '', /^text\/css/);
    const css = await fontsCss.text();
    assert.ok(css.includes('@font-face') && !css.includes('https://'), 'the font stylesheet names files of this site only');
    const fontFiles = [...new Set([...css.matchAll(/url\((\/fonts\/[^)]+)\)/g)].map((match) => match[1]))];
    assert.ok(fontFiles.length >= 3, `the stylesheet names its font files (${fontFiles.length})`);
    for (const file of fontFiles) {
      const font = await site(file);
      assert.equal(font.status, 200, `${file} is served`);
      assert.equal(font.headers.get('content-type'), 'font/woff2', `${file} is a woff2 font`);
      await font.arrayBuffer();
    }
    // The website's contact page is a real form posting to /api/contact.
    const contact = await (await site('/contact?lang=fr')).text();
    assert.ok(contact.includes('id="contact-form"') && contact.includes('/api/contact'), 'contact page has the form');

    // The privacy policy says what the site counts and where to object, in its four languages.
    for (const [lang, title, tag, updated] of [
      ['en', 'Website Audience Measurement', 'campaign tag', 'December 22, 2026'], ['fr', "Mesure d'audience du site", 'marquage de campagne', '22 décembre 2026'],
      ['zh-CN', '网站访问统计', '推广标记', '2026年12月22日'], ['zh-TW', '網站流量統計', '推廣標記', '2026年12月22日'],
    ]) {
      const policy = await (await site(`/privacy?lang=${lang}`)).text();
      assert.ok(policy.includes(title), `the ${lang} policy has its audience section`);
      assert.ok(policy.includes(tag), `the ${lang} policy says a tagged link is noted`);
      assert.ok(policy.includes(updated), `the ${lang} policy carries the date of its last change, written in its language`);
      assert.ok(policy.includes(`href="/privacy/audience?lang=${lang}"`), `the ${lang} policy links to the opt-out page`);
      assert.ok(policy.includes('dd_noaudience'), `the ${lang} policy names the opt-out cookie`);
      assert.ok(policy.includes('IP Geolocation by DB-IP'), `the ${lang} policy credits the country database`);
    }
    // The Stats page (chantier 5, lot 2): its events and the rhythm's colour, in the four languages.
    for (const [lang, events, rhythm] of [
      ['en', 'the Stats page opened (free or Premium)', "the color its Stats page's rhythm card follows"],
      ['fr', 'la page Stats ouverte (gratuite ou Premium)', 'la couleur que suit la carte du rythme de sa page Stats'],
      ['zh-CN', '打开统计页面（免费版或高级版）', '统计页面的节奏卡片跟随的颜色'],
      ['zh-TW', '開啟統計頁面（免費版或進階版）', '統計頁面的節奏卡片跟隨的顏色'],
    ]) {
      const policy = await (await site(`/privacy?lang=${lang}`)).text();
      assert.ok(policy.includes(events), `the ${lang} policy names the Stats page among the events`);
      assert.ok(policy.includes(rhythm), `the ${lang} policy names the rhythm's colour among a tracker's settings`);
    }
    // Chantier 5, lot 3: the Cycle's days also enter its links with the other
    // trackers, on the phone — in the four languages.
    for (const [lang, links] of [
      ['en', 'to compute the Stats pages (its own, and its links with your other trackers) and the estimate of your next periods'],
      ['fr', 'à calculer les pages Stats (la sienne, et ses liens avec vos autres trackers) et l\'estimation de vos prochaines règles'],
      ['zh-CN', '在您的手机上计算统计页面（它自己的，以及它与您其他追踪器之间的关联）和对下次经期的估算'],
      ['zh-TW', '在您的手機上計算統計頁面（它自己的，以及它與您其他追蹤器之間的關聯）和對下次經期的估算'],
    ]) {
      const policy = await (await site(`/privacy?lang=${lang}`)).text();
      assert.ok(policy.includes(links), `the ${lang} policy says the Cycle's days enter its links with the other trackers`);
    }
    // Chantier 9, lot 4: the server asks RevenueCat; the memory of the accounts
    // that carried a purchase, and taking trackers back; the erasures at 12
    // months and 30 days; RevenueCat's customer deleted — in the four languages,
    // and on the deletion page.
    for (const [lang, ...phrases] of [
      ['fr', 'Notre serveur lui demande aussi quels achats porte votre compte', 'Achat fait sans compte', "que l'app n'a pas rouvert depuis 12 mois", 'après 30 jours', "nous demandons à RevenueCat d'effacer"],
      ['en', 'Our server also asks it which purchases your account holds', 'Purchase made without an account', 'that the app has not opened for 12 months', 'after 30 days', 'we ask RevenueCat to delete'],
      ['zh-CN', '我们的服务器也会向它查询您的账户持有哪些购买', '未使用账户进行的购买', '12 个月未打开应用', '30 天', '我们会要求 RevenueCat 删除'],
      ['zh-TW', '我們的伺服器也會向它查詢您的帳戶持有哪些購買', '未使用帳戶進行的購買', '12 個月未開啟應用程式', '30 天', '我們會要求 RevenueCat 刪除'],
    ]) {
      const policy = await (await site(`/privacy?lang=${lang}`)).text();
      for (const phrase of phrases) assert.ok(policy.includes(phrase), `the ${lang} policy says: ${phrase}`);
      const deletion = await (await site(`/delete-account?lang=${lang}`)).text();
      assert.ok(deletion.includes(phrases[4]), `the ${lang} deletion page says RevenueCat is asked to delete its customer`);
    }
    // Chantier 9, lot 5: the key Apple copies to the person's other devices,
    // the devices of « Mes données », two accounts joined by the key, a
    // restored copy that becomes an account again — and never data deleted
    // on request — in the four languages.
    for (const [lang, ...phrases] of [
      ['fr', 'dans le trousseau iCloud', 'Appareils connectés', "la clé d'un autre de vos comptes sans adresse", 'en refait un compte sans adresse', 'ne reviennent jamais ainsi', 'jamais la clé ni la session'],
      ['en', 'in iCloud Keychain', 'Connected devices', 'the key of another of your accounts without an address', 'makes an account without an address of it again', 'never comes back this way', 'never the key or the session'],
      ['zh-CN', 'iCloud 钥匙串', '已连接的设备', '您另一个无邮箱账户的密钥', '重新建立一个无邮箱的账户', '绝不会以这种方式恢复', '绝不包含密钥和会话'],
      ['zh-TW', 'iCloud 鑰匙圈', '已連線的裝置', '您另一個無電子郵件帳戶的金鑰', '重新建立一個無電子郵件的帳戶', '絕不會以這種方式復原', '絕不包含金鑰和工作階段'],
    ]) {
      const policy = await (await site(`/privacy?lang=${lang}`)).text();
      for (const phrase of phrases) assert.ok(policy.includes(phrase), `the ${lang} policy says: ${phrase}`);
    }
    // Chantier 6: the occasional Premium offer — what the account keeps of it, the phone's reading of
    // the trackers (never a Cycle tracker), its basis, how to stop it, its events — in the four languages.
    for (const [lang, ...phrases] of [
      ['fr', 'Proposition Premium :', 'sur le téléphone seulement, jamais avec un tracker Cycle', 'Pour proposer Premium de temps en temps', 'et nous ne vous en montrons plus', 'les propositions Premium occasionnelles (montrées, touchées, remises à plus tard)'],
      ['en', 'Premium offer:', 'on your phone only, never a Cycle tracker', 'To offer Premium now and then', 'and we show you none any more', 'the occasional Premium offers (shown, tapped, put off)'],
      ['zh-CN', '高级版推荐：', '仅在您的手机上，绝不读取“生理期”追踪器', '不时向您推荐高级版', '我们就不再向您显示', '偶尔的高级版推荐（显示、点按、以后再说）'],
      ['zh-TW', '進階版推薦：', '僅在您的手機上，絕不讀取「生理期」追蹤器', '不時向您推薦進階版', '我們就不再向您顯示', '偶爾的進階版推薦（顯示、點按、以後再說）'],
    ]) {
      const policy = await (await site(`/privacy?lang=${lang}`)).text();
      for (const phrase of phrases) assert.ok(policy.includes(phrase), `the ${lang} policy says: ${phrase}`);
    }
    // Chantier 9, lot 6 (case 89): the restore key Google Play services make on an Android and carry
    // to the person's next phone — what it is, what it carries (nothing of the person), what we keep
    // of it and for how long, and that it is not in the app's own backup — in the four languages.
    for (const [lang, ...phrases] of [
      ['fr', 'Clé de restauration (Android)', 'sur Android 9 ou plus récent, les services Google Play créent', 'Android 9 ou plus récent', 'ne porte ni adresse ni identifiant de compte', 'tant que la session de ce téléphone est ouverte', 'les services Google Play la portent à part', "la clé de restauration qu'Android crée pour l'app"],
      ['en', 'Restore key (Android)', 'on Android 9 or later, Google Play services make', 'Android 9 or later', 'carries neither an address nor an account identifier', "for as long as that phone's session is open", 'Google Play services carry it apart', 'the restore key Android makes for the app'],
      ['zh-CN', '恢复密钥（Android）', '在 Android 9 或更高版本上，Google Play 服务会为应用创建', 'Android 9 或更高版本', '不包含任何邮箱地址或账户标识符', '仅在该手机的会话保持打开期间保存', '它由 Google Play 服务另行携带', 'Android 为应用创建的恢复密钥'],
      ['zh-TW', '還原金鑰（Android）', '在 Android 9 或更新版本上，Google Play 服務會為 App 建立', 'Android 9 或更新版本', '不在應用程式的這份備份中', '不含任何電子郵件地址或帳戶識別碼', '僅在該手機的工作階段保持開啟期間儲存', '它由 Google Play 服務另行攜帶', 'Android 為 App 建立的還原金鑰'],
    ]) {
      const policy = await (await site(`/privacy?lang=${lang}`)).text();
      for (const phrase of phrases) assert.ok(policy.includes(phrase), `the ${lang} policy says: ${phrase}`);
    }
    // Open points, 2026-12-08: the restore key for an account without an address too, and what makes
    // us forget it; a Cycle tracker's health data, on the explicit consent asked before it is made,
    // withdrawn by deleting it, never counted; a minors line — in the four languages. The first
    // phrase of each row is gone: the key is no longer « when you are signed in ».
    for (const [lang, gone, ...phrases] of [
      ['fr', 'quand vous êtes connecté à un compte', "pour que l'app s'y ouvre déjà dans votre compte, avec ou sans adresse", 'ou ne plus utiliser cette session pendant 18 mois',
        "Un compte sans adresse ne s'ouvre ainsi que sur un téléphone qui en garde la copie", 'Données de santé (tracker Cycle)', 'votre consentement explicite, demandé avant de créer le tracker',
        'la date de ce consentement', "un tracker Cycle n'est jamais compté dans nos statistiques", 'disparaissent de nos sauvegardes 30 jours plus tard',
        "Cette suppression n'atteint pas une copie du tracker qu'un autre compte détient", 'Si vous avez moins de 15 ans, demandez à un parent avant d\'accepter',
        'Pour garder un tracker Cycle</strong> (votre consentement explicite, article 9, paragraphe 2, a) du RGPD)', "et un tracker Cycle n'y est jamais compté",
        "sauf une vérification technique, sans le compte, qu'aucun n'a été créé sans votre consentement"],
      ['en', 'when you are signed in to an account', 'so that the app opens there already in your account, with or without an address', 'or that session going unused for 18 months',
        'An account without an address is opened this way only on a phone that holds its copy', 'Health data (Cycle tracker)', 'your explicit consent, asked before the tracker is made',
        'the date of that consent', 'a Cycle tracker is never counted in our statistics', 'gone from our backups 30 days later',
        'That deletion does not reach a copy of the tracker another account holds', 'If you are under 15, ask a parent before accepting',
        'To keep a Cycle tracker</strong> (your explicit consent, Article 9(2)(a) GDPR)', 'and a Cycle tracker is never counted in them',
        'except a technical check, without the account, that none was made without your consent'],
      ['zh-CN', '当您已登录账户时', '无论该账户是否有邮箱', '或该会话连续 18 个月未被使用后', '无邮箱的账户只会在保存着它的副本的手机上通过这种方式打开',
        '健康数据（“生理期”追踪器）', '我们只在您明确同意后才保存这些数据', '并将同意的日期与追踪器一起保存', '“生理期”追踪器也绝不会计入我们的统计',
        '30 天后也会从我们的备份中消失', '该删除不会影响其他账户持有的该追踪器副本', '如果您未满 15 岁，请在同意前先询问父母',
        '保存“生理期”追踪器</strong>（您的明确同意，GDPR 第 9 条第 2 款 (a) 项）', '也绝不计入“生理期”追踪器',
        '唯一的例外是一项不关联账户的技术检查，用于确认没有追踪器在未经您同意的情况下被创建'],
      ['zh-TW', '當您已登入帳戶時', '無論該帳戶是否有電子郵件', '或該工作階段連續 18 個月未使用後', '無電子郵件的帳戶只會在保存著它的副本的手機上以這種方式開啟',
        '健康資料（「生理期」追蹤器）', '我們只在您明確同意後才儲存這些資料', '並將同意的日期與追蹤器一起儲存', '「生理期」追蹤器也絕不會計入我們的統計',
        '30 天後也會從我們的備份中消失', '該刪除不會影響其他帳戶持有的該追蹤器副本', '如果您未滿 15 歲，請在同意前先詢問父母',
        '儲存「生理期」追蹤器</strong>（您的明確同意，GDPR 第 9 條第 2 項 (a) 款）', '也絕不計入「生理期」追蹤器',
        '唯一的例外是一項不關聯帳戶的技術檢查，用於確認沒有追蹤器在未經您同意的情況下被建立'],
    ]) {
      const policy = await (await site(`/privacy?lang=${lang}`)).text();
      assert.ok(!policy.includes(gone), `the ${lang} policy no longer says: ${gone}`);
      for (const phrase of phrases) assert.ok(policy.includes(phrase), `the ${lang} policy says: ${phrase}`);
    }
    // Chantier 2: the events of the purchase journey are named in section 7, in the four languages.
    for (const [lang, phrase] of [
      ['fr', "par exemple une limite de la version gratuite affichée, l'écran Premium ouvert, la formule choisie dans l'écran Premium, un achat lancé puis réussi, annulé, en attente ou en échec"],
      ['en', 'for example a limit of the free version being shown, the Premium screen opened, the formula chosen on the Premium screen, a purchase started then completed, cancelled, pending or failed'],
      ['zh-CN', '例如：显示免费版的某项限制、打开高级版页面、在高级版页面选择的方案、发起的购买及其结果（完成、取消、待确认或失败）'],
      ['zh-TW', '例如：顯示免費版的某項限制、開啟進階版頁面、在進階版頁面選擇的方案、發起的購買及其結果（完成、取消、待確認或失敗）'],
    ]) {
      const policy = await (await site(`/privacy?lang=${lang}`)).text();
      assert.ok(policy.includes(phrase), `the ${lang} policy says: ${phrase}`);
      assert.ok(!policy.includes("aujourd'hui : l'affichage d'une limite") && !policy.includes('today: a limit of the free version'), `the ${lang} policy no longer says only the limits are reported`);
    }
    // No ads for anyone (Charles, 2026-12-10): none since app 2.0.0; what AdMob collects in the
    // versions up to 1.4.0 still installed, as the stores' declarations said it (register « Déclarations
    // aux stores »); no consent form, no settings row, no free version funded by ads.
    for (const [lang, ...phrases] of [
      ['fr', "L'application n'affiche plus de publicité depuis la version 2.0.0", "Les versions jusqu'à la 1.4.0", 'votre adresse IP (dont se déduit une position approximative)', 'des données de diagnostic', "Mettre l'application à jour met fin à tout cela."],
      ['en', 'The app has shown no ads since version 2.0.0', 'Versions up to 1.4.0', 'your IP address (from which an approximate location is derived)', 'diagnostic data', 'Updating the app ends all of this.'],
      ['zh-CN', '自 2.0.0 版起，应用不再显示任何广告', '1.4.0 及更早版本', '您的 IP 地址（可据此推断大致位置）', '诊断数据', '更新应用即可结束这一切。'],
      ['zh-TW', '自 2.0.0 版起，應用程式不再顯示任何廣告', '1.4.0 及更早版本', '您的 IP 位址（可據此推斷大致位置）', '診斷資料', '更新應用程式即可結束這一切。'],
    ]) {
      const policy = await (await site(`/privacy?lang=${lang}`)).text();
      for (const phrase of phrases) assert.ok(policy.includes(phrase), `the ${lang} policy says: ${phrase}`);
      for (const gone of ['Pour financer la version gratuite', 'To fund the free version', '为免费版提供资金', '為免費版提供資金', '« Choix publicitaires »', '“Ad privacy choices”', '“广告隐私选择”', '「廣告隱私選擇」']) {
        assert.ok(!policy.includes(gone), `the ${lang} policy no longer says: ${gone}`);
      }
    }
    // After the review of lot 5 (M24 to M28): a copy of an account that got an identity becomes an
    // account only at the person's request; what an Android backup holds is said as it is (the app's
    // databases, not « only this copy »); one word for « you » in each Chinese policy.
    for (const [lang, ...phrases] of [
      ['fr', "qu'à votre demande", "seules les bases de données de l'app (dont cette copie) et ses préférences", 'son type (iPhone'],
      ['en', 'only at your request', "only the app's databases (this copy among them) and its preferences"],
      ['zh-CN', '只有在您提出要求时', 'Google 备份只包含应用的数据库（其中有这份副本）和偏好设置'],
      ['zh-TW', '只有在您提出要求時', 'Google 備份只包含應用程式的資料庫（其中有這份副本）和偏好設定'],
    ]) {
      const policy = await (await site(`/privacy?lang=${lang}`)).text();
      for (const phrase of phrases) assert.ok(policy.includes(phrase), `the ${lang} policy says: ${phrase}`);
      if (lang.startsWith('zh')) assert.ok(!policy.includes('你'), `the ${lang} policy says 您 throughout`);
      if (lang === 'fr') assert.ok(!policy.includes('son genre'), 'the kind of a device is its « type »');
    }
    const frPolicy = await (await site('/privacy?lang=fr')).text();
    assert.ok(frPolicy.includes("aucun outil d'analyse tiers") && !frPolicy.includes("outil d'analyse ou script"), 'the policy no longer says there is no analytics tool at all, only no third-party one');
    assert.ok(!frPolicy.includes("uniquement pour l'authentification") && !(await (await site('/privacy?lang=en')).text()).includes('solely for authentication'), 'the policy no longer says cookies serve authentication alone');
    assert.ok(plain.includes('href="https://db-ip.com"') && plain.includes('IP Geolocation by DB-IP'), 'the site credits the country database (its licence asks for the link)');
    assert.ok(plain.includes('href="/privacy/audience?lang=en"'), 'the site\'s footer leads to the opt-out page');

    // The policy says what the register does (docs/REGISTRE.md), the same in
    // its four languages: who receives the data, the product events and
    // their 13 months, and where to complain.
    const sections = (page: string) => (page.match(/<h2/g) ?? []).length;
    const policySections: Record<string, number> = {};
    for (const [lang, oldClaim] of [
      ['en', 'No personal data is shared with or sold to third parties'], ['fr', "Aucune donnée personnelle n'est partagée ou vendue à des tiers"],
      ['zh-CN', '不会与第三方共享或出售个人数据'], ['zh-TW', '不會與第三方分享或出售個人資料'],
    ]) {
      const policy = await (await site(`/privacy?lang=${lang}`)).text();
      policySections[lang] = sections(policy);
      for (const name of ['Vultr', 'Cloudflare', 'Resend', 'RevenueCat', 'Microsoft', 'AdMob', 'Apple', 'Google']) {
        assert.ok(policy.includes(name), `the ${lang} policy names ${name}`);
      }
      assert.ok(!policy.includes(oldClaim), `the ${lang} policy no longer says nothing is shared with anyone`);
      const events = policy.split('id="events"')[1]?.split('<h2')[0] ?? '';
      assert.ok(events.includes('13'), `the ${lang} policy has its section on product events, with their 13 months`);
      assert.ok(/href="https:\/\/www\.cnil\.fr\/[^"]+"/.test(policy), `the ${lang} policy says where to complain`);
    }
    // What each version must say, found by the review of 2026-11-26: the
    // policy says no less than the code and the register.
    const policySays: Record<string, Record<string, string>> = {
      'sign-in with Apple or Google keeps the address and an identifier only': { en: 'we keep only your email address', fr: 'nous ne gardons que votre adresse e-mail', 'zh-CN': '我们只保存您的电子邮箱', 'zh-TW': '我們只儲存您的電子郵件' },
      'what a purchase record holds': { en: "the store's and RevenueCat's identifiers of the purchase", fr: "les identifiants de l'achat chez le store et chez RevenueCat", 'zh-CN': '该购买在商店和 RevenueCat 的标识符', 'zh-TW': '該購買在商店和 RevenueCat 的識別碼' },
      'a refused session token is logged too': { en: 'a sign-in or a session token is refused', fr: 'une connexion ou un jeton de session est refusé', 'zh-CN': '登录或会话令牌被拒绝', 'zh-TW': '登入或工作階段權杖被拒絕' },
      'RevenueCat receives device information': { en: 'technical information about your device', fr: 'des informations techniques sur votre appareil', 'zh-CN': '您设备的技术信息', 'zh-TW': '您裝置的技術資訊' },
      'the full copy of the account kept on the phone (offline sync)': { en: 'a full copy of your account', fr: 'une copie complète de votre compte', 'zh-CN': '您账户的完整副本', 'zh-TW': '您帳戶的完整副本' },
      'the changes made offline wait on the phone': { en: 'the changes you made offline', fr: 'les modifications faites hors ligne', 'zh-CN': '离线时所做', 'zh-TW': '離線時所做' },
      'a closed session leaves the copy hidden on the phone': { en: 'stays on the phone, hidden', fr: 'reste sur le téléphone, cachée', 'zh-CN': '隐藏保留在手机上', 'zh-TW': '隱藏保留在手機上' },
      'every change a phone sends is kept 90 days with its answer': { en: 'the changes a phone sends, with our answer, 90 days', fr: "les modifications qu'un téléphone envoie, avec notre réponse, 90 jours", 'zh-CN': '手机发送的更改及我们的答复保留 90 天', 'zh-TW': '手機傳送的變更及我們的答覆保留 90 天' },
      'purchase events after a deletion': { en: 'linked to no account', fr: 'sans lien avec un compte', 'zh-CN': '不与任何账户关联', 'zh-TW': '不與任何帳戶關聯' },
      'backups are kept 30 days': { en: 'kept 30 days', fr: 'gardées 30 jours', 'zh-CN': '保留 30 天', 'zh-TW': '保留 30 天' },
      'logs are kept 6 months at most': { en: '6 months at most', fr: '6 mois au plus', 'zh-CN': '最多保留 6 个月', 'zh-TW': '最多保留 6 個月' },
      // Chantier 9: the account without an identity, its key, its deletion.
      'an account can start without an address': { en: 'without an email address or a password', fr: 'sans adresse e-mail ni mot de passe', 'zh-CN': '无需电子邮箱、也没有密码', 'zh-TW': '無需電子郵件、也沒有密碼' },
      'only the key\'s fingerprint is kept': { en: 'we keep only its fingerprint, never the key itself', fr: 'nous ne gardons que son empreinte, jamais la clé elle-même', 'zh-CN': '我们只保存它的指纹，从不保存密钥本身', 'zh-TW': '我們只儲存它的指紋，從不儲存金鑰本身' },
      'the date of the app\'s last contact': { en: 'the date the app last contacted it', fr: "la date du dernier contact de l'app", 'zh-CN': '应用最后一次联系该账户的日期', 'zh-TW': 'App 最後一次聯繫該帳戶的日期' },
      'the deletion in the app of an account without an address': { en: '"Delete my data"', fr: '« Supprimer mes données »', 'zh-CN': '“删除我的数据”', 'zh-TW': '「刪除我的資料」' },
      // Chantier 9, lot 2: the e-mail by code.
      'an address is proved by a code': { en: 'proved by a 6-digit code sent to it', fr: 'prouvée par un code à 6 chiffres qui lui est envoyé', 'zh-CN': '通过发送到该邮箱的 6 位验证码证明', 'zh-TW': '透過寄到該電子郵件的 6 位數驗證碼證明' },
      'the password is optional': { en: 'a password is optional', fr: 'le mot de passe est facultatif', 'zh-CN': '密码是可选的', 'zh-TW': '密碼是選填的' },
      'failed sign-ins are counted per address': { en: 'failed sign-ins per address', fr: 'les connexions échouées par adresse', 'zh-CN': '每个邮箱的登录失败次数', 'zh-TW': '每個電子郵件的登入失敗次數' },
      'an address change can be undone 7 days': { en: 'a link that can undo it for 7 days', fr: 'un lien qui permet de l\'annuler pendant 7 jours', 'zh-CN': '7 天内可撤销该更改的链接', 'zh-TW': '7 天內可撤銷該變更的連結' },
      'codes are kept 24 hours': { en: 'kept 24 hours after the last one sent', fr: 'gardés 24 heures après le dernier envoi', 'zh-CN': '在最后一次发送后保留 24 小时', 'zh-TW': '在最後一次寄送後保留 24 小時' },
      // Chantier 9, lot 3: attaching and joining.
      'two accounts become one': { en: 'the two become one', fr: "les deux n'en font plus qu'un", 'zh-CN': '两个账户会合二为一', 'zh-TW': '兩個帳戶會合而為一' },
      'an absorbed account keeps only its identifier and the absorbing one\'s': { en: 'we keep only its identifier and that of the account that took it in, 24 months', fr: "nous ne gardons que son identifiant et celui du compte qui l'a absorbé, 24 mois", 'zh-CN': '我们只保留它的标识符和吸收它的账户的标识符，保留 24 个月', 'zh-TW': '我們只保留它的識別碼和吸收它的帳戶的識別碼，保留 24 個月' },
      'the invitation shown is remembered': { en: 'so that it is never shown again', fr: 'pour ne jamais la remontrer', 'zh-CN': '以便不再重复显示', 'zh-TW': '以便不再重複顯示' },
      'accounts are counted with no identifier': { en: 'with no identifier at all, how many accounts were created', fr: 'sans aucun identifiant, combien de comptes ont été créés', 'zh-CN': '不含任何标识符：创建、关联、合并、删除或清除了多少账户', 'zh-TW': '不含任何識別碼：建立、連結、合併、刪除或清除了多少帳戶' },
      'a proof of identity is kept 15 minutes': { en: '15 minutes, erased an hour later', fr: '15 minutes, effacée une heure après', 'zh-CN': '15 分钟，一小时后删除', 'zh-TW': '15 分鐘，一小時後刪除' },
      'a session closed by a join is remembered too': { en: 'joined with another one or given a sign-in from another device', fr: 'réuni avec un autre ou reçoit un identifiant depuis un autre appareil', 'zh-CN': '与另一个账户合并或在另一台设备上获得登录方式', 'zh-TW': '與另一個帳戶合併或在另一台裝置上獲得登入方式' },
      'a note of trackers added elsewhere is kept 90 days': { en: 'trackers were added from another device, 90 days', fr: 'des trackers ont été ajoutés depuis un autre appareil, 90 jours', 'zh-CN': '另一台设备加入了追踪器”的通知，90 天', 'zh-TW': '另一台裝置加入了追蹤器」的通知，90 天' },
      'a closed session is remembered with its reason for a password change and for the other devices too': { en: 'when its password is changed or its other devices are logged out', fr: 'quand son mot de passe change ou que ses autres appareils sont déconnectés', 'zh-CN': '密码更改或其他设备被退出时', 'zh-TW': '密碼變更或其他裝置被登出時' },
      'a deleted account\'s identifier is remembered 24 months': { en: 'the identifier of a deleted account (nothing else) is kept 24 months', fr: "l'identifiant d'un compte supprimé (rien d'autre) est gardé 24 mois", 'zh-CN': '已删除账户的标识符（仅此而已）保留 24 个月', 'zh-TW': '已刪除帳戶的識別碼（僅此而已）保留 24 個月' },
    };
    for (const lang of ['en', 'fr', 'zh-CN', 'zh-TW']) {
      const policy = await (await site(`/privacy?lang=${lang}`)).text();
      for (const [what, phrase] of Object.entries(policySays)) {
        assert.ok(policy.includes(phrase[lang]), `the ${lang} policy says ${what}`);
      }
      const events = policy.split('id="events"')[1]?.split('<h2')[0] ?? '';
      if (lang.startsWith('zh')) assert.ok(events.includes('接收方') && !events.includes('使用者：'), `the ${lang} events section says who receives them, not "users"`);
    }
    for (const lang of ['en', 'fr', 'zh-CN', 'zh-TW']) {
      for (const path of ['/privacy', '/delete-account']) {
        const page = await (await site(`${path}?lang=${lang}`)).text();
        // The backups' line, where "7 days" was the old duration (an address
        // change's undo link does last 7 days, elsewhere in the page).
        const backups = page.split(/<li>|<p>/).filter((part) => /Backups|Sauvegardes|备份|備份/.test(part)).join(' ');
        assert.ok(!/next updated|prochaine mise à jour|下一次更新/.test(page) && !/7 days|7 jours| 7 天/.test(backups), `${path} in ${lang} no longer gives the old durations (logs until an update, backups 7 days)`);
      }
    }
    assert.ok(!(await (await site('/privacy?lang=zh-TW')).text()).includes('使用者分析'), 'zh-TW: profiling is not called "user analysis", which the usage statistics would contradict');
    assert.equal(policySections.en, 13, 'the policy has its thirteen sections');
    assert.deepEqual(policySections, { en: 13, fr: 13, 'zh-CN': 13, 'zh-TW': 13 }, 'the same sections in the four languages');

    // Deleting an account: the page says what stays for a while, and where.
    const deleteSections: Record<string, number> = {};
    for (const [lang, oldClaim] of [['en', 'no personal data'], ['fr', 'aucune donnée personnelle'], ['zh-CN', '不保留任何个人数据'], ['zh-TW', '不保留任何個人資料']]) {
      const page = await (await site(`/delete-account?lang=${lang}`)).text();
      deleteSections[lang] = sections(page);
      // The steps say the app's own buttons, the DELETE an account without an
      // address types, and what becomes of such an account (2026-12-08, Data
      // safety form): no step that only an account with an address can follow.
      const steps = {
        en: ['Delete my data', 'Delete my account and my data', 'or DELETE', 'An account without an email address'],
        fr: ['Supprimer mes données', 'Supprimer mon compte et mes données', 'ou DELETE', 'Un compte sans adresse e-mail'],
        'zh-CN': ['删除我的数据', '删除我的账号和数据', '或 DELETE', '没有电子邮箱'],
        'zh-TW': ['刪除我的資料', '刪除我的帳號和資料', '或 DELETE', '沒有電子郵件'],
      }[lang]!;
      for (const phrase of steps) assert.ok(page.includes(phrase), `the ${lang} deletion page says: ${phrase}`);
      const oldStep = { en: 'Confirm by typing your email address.', fr: 'Confirmez en saisissant votre adresse e-mail.', 'zh-CN': '输入您的电子邮箱以确认。', 'zh-TW': '輸入您的電子郵件以確認。' }[lang]!;
      assert.ok(!page.includes(oldStep), `the ${lang} deletion page no longer asks every account for an email address`);
      assert.ok(page.includes('RevenueCat'), `the ${lang} deletion page names RevenueCat`);
      const backups = { en: 'kept 30 days', fr: 'gardées 30 jours', 'zh-CN': '保留 30 天', 'zh-TW': '保留 30 天' }[lang]!;
      assert.ok(page.includes(backups), `the ${lang} deletion page says the backups last 30 days`);
      const cancel = { en: 'does not cancel a subscription', fr: "n'annule pas un abonnement", 'zh-CN': '删除账户不会取消订阅', 'zh-TW': '刪除帳戶不會取消訂閱' }[lang]!;
      assert.ok(page.includes(cancel), `the ${lang} deletion page says a store subscription keeps renewing`);
      const after = { en: 'linked to no account', fr: 'sans lien avec un compte', 'zh-CN': '不与任何账户关联', 'zh-TW': '不與任何帳戶關聯' }[lang]!;
      assert.ok(page.includes(after), `the ${lang} deletion page says what becomes of the purchase events that come after`);
      const token = { en: 'sign-in or session token', fr: "d'une connexion ou d'un jeton de session", 'zh-CN': '登录或会话令牌', 'zh-TW': '登入或工作階段權杖' }[lang]!;
      assert.ok(page.includes(token), `the ${lang} deletion page says which log lines hold an address`);
      const logs = { en: '6 months at most', fr: '6 mois au plus', 'zh-CN': '最多 6 个月', 'zh-TW': '最多 6 個月' }[lang]!;
      assert.ok(page.includes(logs), `the ${lang} deletion page says how long the log keeps it`);
      assert.ok(!page.toLowerCase().includes(oldClaim), `the ${lang} deletion page no longer says nothing at all is kept`);
    }
    assert.deepEqual(deleteSections, { en: 5, fr: 5, 'zh-CN': 5, 'zh-TW': 5 }, 'the deletion page keeps its five sections in the four languages');

    // Each page's <title> is in the language of the page (zh-TW had Simplified ones).
    for (const [path, title] of [
      ['/privacy', '隱私權政策'], ['/terms', '使用條款'], ['/about', '關於'], ['/contact', '聯絡我們'], ['/legal', '法律聲明'], ['/delete-account', '刪除帳戶'],
    ]) {
      const page = await (await site(`${path}?lang=zh-TW`)).text();
      assert.equal(page.match(/<title>([^<]*?) — Dian Dian<\/title>/)?.[1], title, `${path} in zh-TW has a Traditional title`);
    }
    // The contact address is the landing page's (Charles, 2026-12-22), in every language of every page that names one.
    for (const path of ['/privacy', '/terms', '/contact', '/legal', '/delete-account']) {
      for (const lang of ['en', 'fr', 'zh-CN', 'zh-TW']) {
        const page = await (await site(`${path}?lang=${lang}`)).text();
        assert.ok(page.includes(CONTACT_EMAIL), `${path} in ${lang} names the contact address`);
        assert.ok(!/@diandian\.overridedev\.com/.test(page), `${path} in ${lang} no longer names the old one`);
      }
    }
    // The browser holds the site to what the policy says: nothing from a third party, images included.
    const imgSrc = /img-src ([^;]*)/.exec((await site('/')).headers.get('content-security-policy') ?? '')?.[1] ?? '';
    assert.ok(imgSrc !== '' && !imgSrc.includes('https:'), `images come from the site only (img-src ${imgSrc})`);

    // The opt-out page: a button sets a cookie, and the counter leaves its bearer out.
    const optOutPage = (headers: Record<string, string> = {}) => fetch(`${landingBase}/privacy/audience?lang=fr`, { headers });
    const choose = (choice: string, headers: Record<string, string> = {}) => fetch(`${landingBase}/privacy/audience?lang=fr`, {
      method: 'POST', redirect: 'manual',
      headers: { 'content-type': 'application/x-www-form-urlencoded', origin: new URL(landingBase).origin, ...headers },
      body: `choice=${choice}`,
    });
    let optOut = await optOutPage();
    assert.equal(optOut.status, 200, 'the opt-out page');
    // Under `no-referrer` a browser sends `Origin: null` with the form, and
    // the page could not tell its own button from another site's.
    assert.equal(optOut.headers.get('referrer-policy'), 'same-origin', 'the page lets its own form say where it comes from');
    let optOutHtml = await optOut.text();
    assert.ok(optOutHtml.includes('Ne plus compter mes visites') && !optOutHtml.includes('Compter à nouveau mes visites'), 'someone who is counted is offered to stop');
    optOut = await choose('out');
    assert.equal(optOut.status, 303, 'the choice is recorded, then the page is shown again');
    assert.equal(optOut.headers.get('location'), '/privacy/audience?lang=fr');
    const cookie = optOut.headers.get('set-cookie') ?? '';
    assert.ok(cookie.startsWith('dd_noaudience=1;'), cookie);
    assert.ok(/Max-Age=34128000/.test(cookie) && /HttpOnly/i.test(cookie) && /SameSite=Lax/i.test(cookie) && /Path=\//.test(cookie), `13 months, not readable by scripts, sent on a link from another site: ${cookie}`);
    optOutHtml = await (await optOutPage({ cookie: 'dd_noaudience=1' })).text();
    assert.ok(optOutHtml.includes('Compter à nouveau mes visites') && !optOutHtml.includes('Ne plus compter mes visites'), 'someone who opted out is offered to come back');
    optOutHtml = await (await optOutPage({ 'sec-gpc': '1' })).text();
    assert.ok(!optOutHtml.includes('Ne plus compter mes visites') && !optOutHtml.includes('Compter à nouveau mes visites'), 'a browser that already objects has nothing to do');
    optOut = await choose('in', { cookie: 'dd_noaudience=1' });
    assert.equal(optOut.status, 303);
    assert.ok(/^dd_noaudience=;/.test(optOut.headers.get('set-cookie') ?? ''), 'coming back removes the cookie');
    // What browsers really send. Chrome, Safari and Firefox say where a
    // request comes from in Sec-Fetch-Site; that is what is believed.
    optOut = await choose('out', { origin: 'null', 'sec-fetch-site': 'same-origin' });
    assert.equal(optOut.status, 303, 'the site\'s own form is accepted even when the browser hides its Origin');
    optOut = await choose('out', { 'sec-fetch-site': 'cross-site' });
    assert.equal(optOut.status, 403, 'a form on another site is refused, whatever Origin it shows');
    assert.equal(optOut.headers.get('set-cookie'), null);
    optOut = await choose('in', { 'sec-fetch-site': 'same-site' });
    assert.equal(optOut.status, 403, 'a sibling domain is another site');
    // A browser too old for Sec-Fetch-Site: its Origin is compared.
    optOut = await choose('out', { origin: 'https://elsewhere.example' });
    assert.equal(optOut.status, 403, 'another site cannot make the choice for a visitor');
    assert.equal(optOut.headers.get('set-cookie'), null);
    assert.equal((await choose('out', { origin: 'null' })).status, 403, 'an Origin that says nothing is not this site');
    assert.equal((await choose('maybe')).status, 400, 'a choice is out or in');

    // The audience counter, read in the database: local only.
    if (sql) {
      const run = `smoke-${Date.now()}`;
      const origin = `${run}.example`;
      const CHATGPT = 'Mozilla/5.0 AppleWebKit/537.36 (KHTML, like Gecko); compatible; ChatGPT-User/1.0; +https://openai.com/bot';
      const today = new Date().toISOString().slice(0, 10);
      const visit = (headers: Record<string, string>) => fetch(`${BASE}/`, { headers });
      const person = { 'user-agent': IPHONE, referer: `https://www.${origin}/a/page?x=1`, 'accept-language': 'fr-FR,fr;q=0.9' };
      const count = async (where: postgres.PendingQuery<postgres.Row[]>) => {
        const [row] = await sql`select coalesce(sum(count), 0)::int as n from audience_counts where day = ${today} and ${where}`;
        return row.n as number;
      };
      const robots = sql`bot_family = 'ai_user' and bot_name = 'ChatGPT-User' and bot_check = 'unverified'`;
      const taps = sql`kind = 'store_tap' and store = 'apple' and device = 'iphone' and bot_family = '' and lang = 'zh-TW'`;
      const totals = async () => {
        const [row] = await sql`select visits, visitors, taps_apple from audience_totals where day = ${today}`;
        return { visits: (row?.visits ?? 0) as number, visitors: (row?.visitors ?? 0) as number, tapsApple: (row?.taps_apple ?? 0) as number };
      };
      /** Waits for the counter's next write (every 5 seconds) to show `n` visits from this run's origin. */
      const written = async (n: number) => {
        for (let i = 0; i < 40; i++) {
          if (await count(sql`origin = ${origin}`) === n) return;
          await new Promise((resolve) => setTimeout(resolve, 250));
        }
        assert.fail(`the counter did not write ${n} visit(s) from ${origin} within 10 seconds`);
      };
      const before = { robots: await count(robots), taps: await count(taps), ...(await totals()) };

      await visit(person);
      await visit({ 'user-agent': CHATGPT });
      await fetch(`${BASE}/go/apple?lang=zh-TW`, { redirect: 'manual', headers: { 'user-agent': IPHONE, 'accept-language': 'fr-FR,fr;q=0.9' } });
      await visit({ ...person, dnt: '1' });
      await visit({ ...person, 'sec-gpc': '1' });
      await visit({ ...person, cookie: 'dd_noaudience=1' });
      await fetch(`${BASE}/`, { method: 'HEAD', headers: person });
      // Asked at the app's address, the page has moved: the visit is counted where it is served, not here.
      await fetch(`${BASE}/`, { redirect: 'manual', headers: { ...person, 'x-forwarded-host': APP_HOST } });
      await written(1);
      const [row] = await sql`
        select kind, origin_from, tagged, device, browser, in_app, lang, bot_family, count
        from audience_counts where origin = ${origin}`;
      assert.deepEqual(
        { ...row },
        { kind: 'visit', origin_from: 'referer', tagged: false, device: 'iphone', browser: 'safari', in_app: '', lang: 'fr', bot_family: '', count: 1 },
        'a visit is one row: its origin as a bare domain, and classes of what was seen',
      );
      assert.equal(await count(robots) - before.robots, 1, 'a robot is counted by name, unverified when its address is not its operator\'s');
      assert.equal(await count(taps) - before.taps, 1, 'a tap on a store button is counted, in the language of the page it was on');
      const after = await totals();
      assert.deepEqual({ visits: after.visits - before.visits, tapsApple: after.tapsApple - before.tapsApple }, { visits: 1, tapsApple: 1 }, 'the totals of the day count the person, not the robot, not who objects');

      // A later write adds to the row instead of replacing it (as after a restart).
      await visit(person);
      await written(2);

      // Nothing that identifies anyone is in the table.
      const columns = await sql`select column_name from information_schema.columns where table_name = 'audience_counts'`;
      assert.deepEqual(
        columns.map((c) => c.column_name).sort(),
        ['bot_check', 'bot_family', 'bot_name', 'browser', 'count', 'country', 'day', 'device', 'in_app', 'kind', 'lang', 'origin', 'origin_from', 'store', 'tagged'],
      );
      // With the real downloads on — the release checks set AUDIENCE_DOWNLOADS=on
      // for the server and for this suite — the server holds DB-IP's real
      // database: a visit forwarded from a well-known American address must be
      // counted in the United States. It is the one automated check that the
      // reader still reads the real file, and that the server sees the
      // visitor's address behind a proxy.
      const probe = `${run}-country.example`;
      if (envFlag(process.env.AUDIENCE_DOWNLOADS, false)) {
        let country = '';
        for (let i = 0; i < 20 && country !== 'US'; i++) {
          await visit({ 'user-agent': IPHONE, referer: `https://${probe}/`, 'x-forwarded-for': '8.8.8.8' });
          await new Promise((resolve) => setTimeout(resolve, 3000));
          const [seen] = await sql`select country from audience_counts where origin = ${probe} and country <> ''`;
          country = (seen?.country ?? '') as string;
        }
        assert.equal(country, 'US', 'with its downloads on, the server finds the country of an address (waited a minute for the database)');
      } else {
        console.log('smoke: country check skipped (AUDIENCE_DOWNLOADS is not on for this suite and its server)');
      }

      // The suite leaves the database as it found it: its rows, and what it added to the day's totals.
      const end = await totals();
      await sql`delete from audience_counts where origin in ${sql([origin, probe])}`;
      await sql`update audience_counts set count = count - 1 where day = ${today} and ((${robots}) or (${taps}))`;
      await sql`delete from audience_counts where day = ${today} and count <= 0`;
      await sql`
        update audience_totals
        set visits = visits - ${end.visits - before.visits}, visitors = visitors - ${end.visitors - before.visitors}, taps_apple = taps_apple - ${end.tapsApple - before.tapsApple}
        where day = ${today}`;
      await sql`delete from audience_totals where day = ${today} and visits <= 0 and visitors <= 0 and taps_apple <= 0 and taps_play <= 0`;

      // Days older than 25 months become one total per month.
      const { db } = await import('../src/db/index.js');
      const { rollUpOldDays } = await import('../src/audience/counter.js');
      const month = async () => {
        const [m] = await sql`select visits, taps_apple, taps_play, bot_hits from audience_months where month = '2020-03-01'`;
        return { visits: (m?.visits ?? 0) as number, tapsApple: (m?.taps_apple ?? 0) as number, tapsPlay: (m?.taps_play ?? 0) as number, botHits: (m?.bot_hits ?? 0) as number, there: m !== undefined };
      };
      const monthBefore = await month();
      await sql`insert into audience_counts (day, kind, origin, device, count) values ('2020-03-15', 'visit', ${origin}, 'iphone', 3)`;
      await sql`insert into audience_counts (day, kind, bot_family, bot_name, bot_check, count) values ('2020-03-16', 'visit', 'other', ${run}, 'unverifiable', 4)`;
      await sql`insert into audience_totals (day, visits, visitors, taps_apple, taps_play) values ('2020-03-15', 3, 2, 1, 0)`;
      await rollUpOldDays(db, new Date());
      const monthAfter = await month();
      assert.deepEqual(
        { visits: monthAfter.visits - monthBefore.visits, tapsApple: monthAfter.tapsApple - monthBefore.tapsApple, tapsPlay: monthAfter.tapsPlay - monthBefore.tapsPlay, botHits: monthAfter.botHits - monthBefore.botHits },
        { visits: 3, tapsApple: 1, tapsPlay: 0, botHits: 4 },
        'the old days are added to their month',
      );
      const [{ left }] = await sql`
        select (select count(*) from audience_counts where day < '2020-04-01') + (select count(*) from audience_totals where day < '2020-04-01') as left`;
      assert.equal(Number(left), 0, 'and deleted');
      await rollUpOldDays(db, new Date());
      assert.deepEqual(await month(), monthAfter, 'rolling up again changes nothing');
      if (monthBefore.there) {
        await sql`update audience_months set visits = visits - 3, taps_apple = taps_apple - 1, bot_hits = bot_hits - 4 where month = '2020-03-01'`;
      } else {
        await sql`delete from audience_months where month = '2020-03-01'`;
      }
    }
  }

  // --- first tracker (app 1.4.0): page + legends in one transaction ---------
  // The account is free and already has 'First' and 'Second'.
  {
    r = await call('POST', '/api/pages', {
      title: 'Humeur',
      legends: [
        { color: '#FFEC99', label: 'Génial' }, { color: '#FFD43B', label: 'Super' },
        { color: '#8CE99A', label: 'Bien' }, { color: '#74C0FC', label: 'Bof' }, { color: '#E599F7', label: 'Mou' },
      ],
    });
    assert.equal(r.status, 201, `create with legends: ${JSON.stringify(r.json)}`);
    const mood: string = r.json.id;
    assert.equal(r.json.position, 0, 'position defaults to 0 when omitted');
    assert.deepEqual(
      r.json.legends.map((l: Json) => [l.label, l.position]),
      [['Génial', 0], ['Super', 1], ['Bien', 2], ['Bof', 3], ['Mou', 4]],
      'legends created in order',
    );
    assert.equal(r.json.replaced, null, 'nothing replaced');
    r = await call('GET', `/api/legends/${mood}`);
    assert.equal(r.json.length, 5, 'legends persisted');

    // --- free limit (backend 1.2.0): the server refuses a 4th tracker ------
    r = await call('POST', '/api/pages', { title: 'Fourth' });
    assert.equal(r.status, 403, `free limit: ${JSON.stringify(r.json)}`);

    // Replacing an empty page keeps the count, so it is allowed at the limit.
    r = await call('POST', '/api/pages', {
      title: 'Sommeil', replaces: page2, legends: [{ color: '#1864AB', label: '8 h+' }],
    });
    assert.equal(r.status, 201, `replace: ${JSON.stringify(r.json)}`);
    const sleep: string = r.json.id;
    assert.equal(r.json.replaced, page2, 'reports the replaced page');
    if (sql) {
      const [t] = await sql`select page_id from deletions where user_id = ${userId} and kind = 'page' and key = ${page2}`;
      assert.equal(t?.page_id, page2, 'the empty tracker it replaces leaves a deletion trace');
    }
    assert.equal(r.json.position, 0, 'takes the position of the replaced page');
    r = await call('GET', '/api/pages');
    const ids: string[] = r.json.map((p: Json) => p.id);
    assert.ok(!ids.includes(page2) && ids.includes(sleep), 'replaced page is gone, new one is there');
    assert.equal(ids.length, 3, 'still 3 trackers');

    r = await call('POST', '/api/pages', { title: 'Nope', replaces: mood });
    assert.equal(r.status, 409, 'a page with legends cannot be replaced');
    r = await call('POST', '/api/pages', { title: 'Nope', replaces: '00000000-0000-4000-8000-000000000000' });
    assert.equal(r.status, 404, 'an unknown page cannot be replaced');
    r = await call('POST', '/api/pages', {
      title: 'Nope', replaces: sleep, legends: Array.from({ length: 13 }, (_, i) => ({ color: '#000000', label: `L${i}` })),
    });
    assert.equal(r.status, 400, '13 legends rejected');
    r = await call('GET', '/api/pages');
    assert.equal(r.json.length, 3, 'refused creations wrote nothing');

    // --- which trackers stay open on a free account: the user's choice ------
    r = await call('PUT', '/api/pages/keep', { ids: [mood, sleep] });
    assert.equal(r.status, 200, `keep: ${JSON.stringify(r.json)}`);
    r = await call('GET', '/api/bootstrap?year=2026');
    const byId: Record<string, Json> = Object.fromEntries(r.json.pages.map((p: Json) => [p.id, p]));
    assert.equal(byId[mood].keepFree, true, 'kept');
    assert.equal(byId[sleep].keepFree, true, 'kept');
    assert.equal(byId[pageId].keepFree, false, 'not kept');
    assert.equal(typeof byId[pageId].recentCells, 'number', 'activity: a count');
    assert.equal(typeof byId[pageId].lastCellAt, 'string', 'activity: last cell date');
    assert.equal(byId[mood].recentCells, 0, 'no cell → 0');
    assert.equal(byId[mood].lastCellAt, null, 'no cell → null');
    if (sql) {
      // The activity is its days filled among the last 90, by their own date, never by when they were written:
      // « 125 jours remplis sur les 90 derniers » (simulator pass, 2026-12-10). Every day below is written now;
      // the offsets stay clear of the window's edges, for a database whose day is not the runner's.
      const at = (n: number) => { const d = new Date(); d.setDate(d.getDate() + n); return d; };
      for (const d of [at(-2), at(-30), at(-200), at(5)]) {
        await sql`insert into cells (page_id, year, month, day, color, rev, edit_rev) values (${mood}, ${d.getFullYear()}, ${d.getMonth() + 1}, ${d.getDate()}, '#AAAAAA', 0, 0)`;
      }
      const act = (await call('GET', '/api/bootstrap?year=2026')).json.pages.find((p: Json) => p.id === mood);
      assert.equal(act.recentCells, 2, 'activity: two days among the last 90; a day of long ago coloured now and a day ahead do not count');
      await sql`delete from cells where page_id = ${mood}`;
    }
    r = await call('PUT', '/api/pages/keep', { ids: [mood, sleep, pageId, '00000000-0000-4000-8000-000000000000'] });
    assert.equal(r.status, 400, 'at most 3 kept');

    // --- idempotent creation: the same clientId never makes a twin ---------
    // (the app retries with the key it generated when the response was lost)
    const clientId = '11111111-1111-4111-8111-111111111111';
    r = await call('DELETE', `/api/pages/${sleep}`);
    assert.equal(r.status, 200, 'free a slot');
    r = await call('POST', '/api/pages', { title: 'Twin', clientId, legends: [{ color: '#111111', label: 'One' }] });
    assert.equal(r.status, 201, `create with clientId: ${JSON.stringify(r.json)}`);
    const twin: string = r.json.id;
    r = await call('POST', '/api/pages', { title: 'Twin', clientId, legends: [{ color: '#111111', label: 'One' }] });
    assert.equal(r.status, 200, `replay: ${JSON.stringify(r.json)}`);
    assert.equal(r.json.id, twin, 'the replay returns the page already created');
    assert.equal(r.json.legends.length, 1, 'with its legends');
    r = await call('GET', '/api/pages');
    assert.equal(r.json.length, 3, 'no twin');
  }

  // --- events (roadmap #2: count the paywall gates) ------------------------
  r = await call('POST', '/api/events', { name: 'paywall.tracker_limit' });
  assert.equal(r.status, 204, `event: ${JSON.stringify(r.json)}`);
  r = await call('POST', '/api/events', { name: 'Bad Name!' });
  assert.equal(r.status, 400, 'event names are lower-case slugs');
  r = await call('POST', '/api/events', { name: 'paywall.tracker_limit' }, false);
  assert.equal(r.status, 401, 'events need a session');
  // Where an event comes from: kept when it is a platform and a version this
  // server knows, dropped (never refused) otherwise — the count comes first.
  r = await call('POST', '/api/events', { name: 'paywall.stats', platform: 'ios', appVersion: '1.5.0' });
  assert.equal(r.status, 204, `event with its origin: ${JSON.stringify(r.json)}`);
  r = await call('POST', '/api/events', { name: 'paywall.export', platform: 'macos', appVersion: '1.5.0-beta' });
  assert.equal(r.status, 204, 'an origin this server does not know never refuses the event');
  if (sql) {
    const origin = async (name: string) => {
      const [row] = await sql`select platform, app_version from events where user_id = ${userId} and name = ${name}`;
      return { platform: row.platform, appVersion: row.app_version };
    };
    assert.deepEqual(await origin('paywall.stats'), { platform: 'ios', appVersion: '1.5.0' }, 'platform and version are kept');
    assert.deepEqual(await origin('paywall.export'), { platform: null, appVersion: null }, 'an unknown origin is left empty');
    assert.deepEqual(await origin('paywall.tracker_limit'), { platform: null, appVersion: null }, 'an app that sends the name alone (≤ 1.4.0) still counts');

    // An account that objected to product events (docs/REGISTRE.md, fiche 7):
    // the app is answered as usual and nothing is written.
    const written = async (name: string) => (await sql`select count(*)::int as n from events where user_id = ${userId} and name = ${name}`)[0].n as number;
    await sql`update users set events_opt_out = true where id = ${userId}`;
    r = await call('POST', '/api/events', { name: 'paywall.themes' });
    assert.equal(r.status, 204, 'an account that objected is answered like any other');
    assert.equal(await written('paywall.themes'), 0, 'and nothing is written for it');
    r = await call('POST', '/api/events', { name: 'Bad Name!' });
    assert.equal(r.status, 400, 'a bad name is refused as before');
    await sql`update users set events_opt_out = false where id = ${userId}`;
    r = await call('POST', '/api/events', { name: 'paywall.themes' });
    assert.equal(r.status, 204);
    assert.equal(await written('paywall.themes'), 1, 'once the objection is lifted, events are written again');
  }

  // --- retention: 13 months for product events, and for purchase events ----
  // --- that name no account (docs/REGISTRE.md) ------------------------------
  if (sql) {
    const { db } = await import('../src/db/index.js');
    const { keptSince, purgeOldRows } = await import('../src/lib/retention.js');
    const run = `smoke-${Date.now()}`;
    const now = new Date();
    const limit = keptSince(now, 13);
    const justBefore = new Date(limit.getTime() - 1);
    const threeYearsAgo = new Date(Date.UTC(now.getUTCFullYear() - 3, now.getUTCMonth(), 1));
    await sql`
      insert into events (user_id, name, created_at)
      values (${userId}, 'smoke.old', ${justBefore}), (${userId}, 'smoke.edge', ${limit}), (${userId}, 'smoke.recent', ${now})`;
    const purchaseEvent = (id: string, account: string | null, receivedAt: Date) => sql`
      insert into subscription_events (rc_event_id, user_id, type, event_at, payload, received_at)
      values (${`${run}-${id}`}, ${account}, 'TEST', ${receivedAt}, '{}'::jsonb, ${receivedAt})`;
    await purchaseEvent('orphan-old', null, justBefore);
    await purchaseEvent('orphan-edge', null, limit);
    await purchaseEvent('owned-old', userId, threeYearsAgo);
    const left = async () => ({
      events: (await sql`select name from events where user_id = ${userId} and name like 'smoke.%' order by name`).map((row) => row.name as string),
      purchaseEvents: (await sql`select rc_event_id from subscription_events where rc_event_id like ${`${run}-%`} order by rc_event_id`).map((row) => row.rc_event_id as string),
    });
    try {
      const purged = await purgeOldRows(db, now);
      assert.ok(purged.events >= 1 && purged.purchaseEvents >= 1, `the purge says what it deleted: ${JSON.stringify(purged)}`);
      const kept = {
        events: ['smoke.edge', 'smoke.recent'],
        purchaseEvents: [`${run}-orphan-edge`, `${run}-owned-old`],
      };
      assert.deepEqual(await left(), kept, 'older than the limit is deleted; the limit itself, and the purchase events of an account whatever their age, are kept');
      await purgeOldRows(db, now);
      assert.deepEqual(await left(), kept, 'purging again deletes nothing more');
      // Offline sync: answers to changes kept 90 days; deletion traces 24
      // months, after which the account's floor makes a late phone take the
      // full copy (it may have missed a deletion).
      const syncLimit = new Date(now.getTime() - 90 * 24 * 60 * 60 * 1000);
      const oldAnswer = randomUUID();
      const newAnswer = randomUUID();
      await sql`insert into sync_mutations (id, user_id, result, created_at) values
        (${oldAnswer}, ${userId}, '{}'::jsonb, ${new Date(syncLimit.getTime() - 1000)}),
        (${newAnswer}, ${userId}, '{}'::jsonb, ${new Date(syncLimit.getTime() + 60_000)})`;
      const traceLimit = keptSince(now, 24);
      const [{ rev: accountRev }] = await sql`select rev::int from users where id = ${userId}`;
      await sql`insert into deletions (user_id, kind, key, rev, deleted_at) values
        (${userId}, 'legend', ${`${run}-old-trace`}, ${accountRev}, ${new Date(traceLimit.getTime() - 1000)}),
        (${userId}, 'legend', ${`${run}-new-trace`}, ${accountRev}, ${traceLimit})`;
      const purgedSync = await purgeOldRows(db, now);
      assert.ok(purgedSync.syncMutations >= 1 && purgedSync.deletions >= 1, `the purge says it: ${JSON.stringify(purgedSync)}`);
      const answers = (await sql`select id from sync_mutations where id in ${sql([oldAnswer, newAnswer])}`).map((row) => row.id);
      assert.deepEqual(answers, [newAnswer], 'answers older than 90 days are deleted');
      const keptTraces = (await sql`select key from deletions where user_id = ${userId} and key like ${`${run}-%`}`).map((row) => row.key);
      assert.deepEqual(keptTraces, [`${run}-new-trace`], 'traces older than 24 months are deleted');
      const [{ floor }] = await sql`select sync_floor_rev::int as floor from users where id = ${userId}`;
      assert.equal(floor, accountRev, 'and the account remembers the highest number it forgot');
      const late = await call('GET', `/api/sync?since=${accountRev - 1}`);
      assert.equal(late.json.full, true, 'a phone older than that takes the full copy');
      const oldEnd = `${run}-old-end`;
      const newEnd = `${run}-new-end`;
      await sql`insert into ended_sessions (token_hash, reason, ended_at) values
        (${oldEnd}, 'account_deleted', ${new Date(now.getTime() - 548 * 24 * 60 * 60 * 1000 - 1000)}),
        (${newEnd}, 'account_deleted', ${new Date(now.getTime() - 547 * 24 * 60 * 60 * 1000)})`;
      await purgeOldRows(db, now);
      const ends = (await sql`select token_hash from ended_sessions where token_hash in ${sql([oldEnd, newEnd])}`).map((row) => row.token_hash);
      assert.deepEqual(ends, [newEnd], 'ended sessions are remembered as long as a session lasts, then forgotten');
      await sql`delete from ended_sessions where token_hash = ${newEnd}`;
    } finally {
      await sql`delete from events where user_id = ${userId} and name like 'smoke.%'`;
      await sql`delete from deletions where user_id = ${userId} and key like ${`${run}-%`}`;
      await sql`update users set sync_floor_rev = 0 where id = ${userId}`;
      await sql`delete from subscription_events where rc_event_id like ${`${run}-%`}`;
    }
  }

  // --- RevenueCat webhook: every event is kept, the entitlement follows -----
  if (process.env.CI && !process.env.SMOKE_BASE) {
    assert.ok(webhookSecret && sql, 'CI runs the webhook checks: REVENUECAT_WEBHOOK_SECRET and a local DATABASE_URL must be set');
  }
  if (!webhookSecret || !sql) {
    console.log('smoke: webhook checks skipped (the server or the database is not on this machine, or REVENUECAT_WEBHOOK_SECRET is missing)');
  } else {
    const run = `smoke-${Date.now()}`;
    const now = Date.now();
    const week = 7 * 24 * 60 * 60 * 1000;
    const premium = async (token = access) => {
      const res = await fetch(`${BASE}/api/purchase/status`, { headers: { Authorization: `Bearer ${token}` } });
      return ((await res.json()) as { premium: boolean }).premium;
    };
    // What the session routes and the tracker limit read (`hasActiveSubscription`).
    const premiumInSession = async (token = access) => {
      const res = await fetch(`${BASE}/api/auth/me`, { headers: { Authorization: `Bearer ${token}` } });
      return ((await res.json()) as { premium: boolean }).premium;
    };
    // Everything is a sandbox event of this throwaway account.
    const mine = {
      app_user_id: userId, environment: 'SANDBOX', store: 'APP_STORE', product_id: 'premium_yearly',
      original_transaction_id: `${run}-tx`, transaction_id: `${run}-tx`, currency: 'EUR', country_code: 'FR',
      event_timestamp_ms: now,
    };
    const trialStart = {
      ...mine, type: 'INITIAL_PURCHASE', id: `${run}-purchase`, period_type: 'TRIAL',
      price: 0, price_in_purchased_currency: 0, purchased_at_ms: now, expiration_at_ms: now + week,
    };

    assert.equal(await webhook(trialStart, null), 401, 'the webhook needs its secret');
    assert.equal(await premium(), false, 'an unauthenticated event changes nothing');
    assert.equal(await webhook(trialStart), 200, 'trial start');
    assert.equal(await premium(), true, 'a trial start makes the account premium');
    assert.equal(await webhook(trialStart), 200, 'a retried delivery is accepted');
    assert.equal(await webhook({
      ...mine, type: 'CANCELLATION', id: `${run}-cancel`, period_type: 'TRIAL', cancel_reason: 'UNSUBSCRIBE', expiration_at_ms: now + week,
    }), 200, 'cancellation');
    assert.equal(await premium(), true, 'a cancelled trial runs to its end');

    // Events that name no account of ours: accepted, kept, and nothing else.
    const transferId = `${run}-transfer`;
    assert.equal(await webhook({
      type: 'TRANSFER', id: transferId, event_timestamp_ms: now, environment: 'SANDBOX', store: 'APP_STORE',
      transferred_from: [randomUUID()], transferred_to: [randomUUID()],
    }), 200, 'an event without app_user_id (a transfer) is accepted');
    const strangerId = `${run}-stranger`;
    assert.equal(await webhook({
      ...trialStart, id: strangerId, app_user_id: randomUUID(), original_transaction_id: `${run}-tx2`, transaction_id: `${run}-tx2`,
    }), 200, 'a purchase for an account we do not know is accepted');
    assert.equal(await webhook({ ...mine, type: 'REFUND_REVERSED', id: `${run}-unknown` }), 200, 'a type this server does not know is accepted');
    assert.equal(await premium(), true, 'none of them touched the subscription');

    // A payment fails at the end of the period: with a grace period, premium
    // holds until its end instead of stopping at once.
    const hour = 60 * 60 * 1000;
    assert.equal(await webhook({
      ...mine, type: 'RENEWAL', id: `${run}-renewal`, period_type: 'NORMAL', price: 14.99, price_in_purchased_currency: 14.99,
      is_trial_conversion: true, expiration_at_ms: now - hour,
    }), 200, 'renewal');
    assert.equal(await premium(), false, 'a period that is over is over');
    assert.equal(await webhook({
      ...mine, type: 'BILLING_ISSUE', id: `${run}-billing`, period_type: 'NORMAL', expiration_at_ms: now - hour,
      grace_period_expiration_at_ms: now + 3 * 24 * hour,
    }), 200, 'billing issue');
    assert.equal(await premium(), true, 'a billing issue keeps premium through the grace period');
    assert.equal(await webhook({ ...mine, type: 'SUBSCRIPTION_PAUSED', id: `${run}-pause`, period_type: 'NORMAL' }), 200, 'pause');
    assert.equal(await premium(), true, 'a pause does not end premium: the expiration does');

    // The purchase is restored on a second account: it follows.
    const second = { status: 201, json: (await newInvisible()).json };
    const secondId: string = second.json.userId;
    const secondToken: string = second.json.accessToken;
    assert.equal(await webhook({
      type: 'TRANSFER', id: `${run}-moved`, event_timestamp_ms: now, environment: 'SANDBOX', store: 'APP_STORE',
      transferred_from: [userId], transferred_to: ['$RCAnonymousID:smoke', secondId],
    }), 200, 'transfer to the second account');
    assert.equal(await premium(secondToken), true, 'the account the purchase was restored on is premium');
    assert.equal(await premium(), false, 'the account it left is not any more');

    assert.equal(await webhook({
      ...mine, app_user_id: secondId, type: 'EXPIRATION', id: `${run}-expire`, period_type: 'NORMAL', expiration_reason: 'BILLING_ERROR', expiration_at_ms: now,
    }), 200, 'expiration');
    assert.equal(await premium(secondToken), false, 'the expiration ends premium');
    assert.equal(await webhook({
      ...mine, app_user_id: secondId, type: 'BILLING_ISSUE', id: `${run}-late-billing`, period_type: 'NORMAL', expiration_at_ms: now,
      grace_period_expiration_at_ms: now + 4 * 24 * hour,
    }), 200, 'billing issue after the expiration');
    assert.equal(await premium(secondToken), false, 'a failed payment reported after the expiration does not reopen the subscription');

    // A subscription whose events now come for another account belongs to
    // it: a transfer this server never received (lost, or from before it
    // handled them) is caught up at the next purchase event.
    const moving = { ...mine, original_transaction_id: `${run}-tx3`, transaction_id: `${run}-tx3`, period_type: 'NORMAL', price: 14.99, price_in_purchased_currency: 14.99 };
    assert.equal(await webhook({ ...moving, type: 'INITIAL_PURCHASE', id: `${run}-tx3-start`, expiration_at_ms: now + week }), 200, 'purchase');
    assert.equal(await premium(), true, 'the buyer is premium');
    assert.equal(await webhook({ ...moving, app_user_id: secondId, type: 'RENEWAL', id: `${run}-tx3-renewal`, expiration_at_ms: now + 2 * week }), 200, 'renewal for another account');
    assert.equal(await premium(secondToken), true, 'the account the renewal names is premium');
    assert.equal(await premium(), false, 'the account it used to belong to is not any more');

    // A period that ran out but was never closed (its EXPIRATION is yet to
    // come) must not hide a purchase that is valid: here a lifetime.
    const lapsed = { ...mine, original_transaction_id: `${run}-tx4`, transaction_id: `${run}-tx4`, period_type: 'NORMAL', price: 2.99, price_in_purchased_currency: 2.99 };
    assert.equal(await webhook({ ...lapsed, type: 'RENEWAL', id: `${run}-tx4-renewal`, product_id: 'premium_monthly', expiration_at_ms: now - hour }), 200, 'a period already over');
    assert.equal(await premiumInSession(), false, 'a period that is over gives nothing');
    assert.equal(await webhook({
      ...mine, type: 'NON_RENEWING_PURCHASE', id: `${run}-life`, product_id: 'premium_lifetime', period_type: 'NORMAL',
      original_transaction_id: `${run}-tx5`, transaction_id: `${run}-tx5`, price: 29.99, price_in_purchased_currency: 29.99, expiration_at_ms: null,
    }), 200, 'lifetime purchase');
    assert.equal(await premiumInSession(), true, 'the session sees the lifetime, not the period that ran out');
    assert.equal(await premium(), true, 'and so does the purchase status');
    assert.equal(await premium(), true, 'asked twice, the same answer');

    const subscription = async (tx: string) => {
      const [row] = await sql`select user_id, active, expires_at from subscriptions where original_transaction_id = ${`${run}-${tx}`}`;
      return row as { user_id: string; active: boolean; expires_at: Date | null } | undefined;
    };
    assert.equal(await webhook({
      ...mine, type: 'BILLING_ISSUE', id: `${run}-life-billing`, product_id: 'premium_lifetime', period_type: 'NORMAL',
      original_transaction_id: `${run}-tx5`, transaction_id: `${run}-tx5`, expiration_at_ms: null, grace_period_expiration_at_ms: now + 3 * 24 * hour,
    }), 200, 'billing issue on a lifetime');
    assert.equal((await subscription('tx5'))?.expires_at, null, 'a lifetime never gets an end date');

    // Transfers. To an account we do not know: nothing moves.
    const nowhereId = `${run}-nowhere`;
    assert.equal(await webhook({
      type: 'TRANSFER', id: nowhereId, event_timestamp_ms: now, environment: 'SANDBOX', store: 'APP_STORE',
      transferred_from: [userId], transferred_to: [randomUUID()],
    }), 200, 'transfer to an account we do not know');
    assert.equal((await subscription('tx5'))?.user_id, userId, 'a transfer to an account we do not know moves nothing');

    // The account also buys on Android, and restores that purchase on the
    // second account. The transfer lists an account deleted since before the
    // one that exists, and names its store: the Play purchase follows, what
    // was bought on the App Store stays.
    const play = {
      ...mine, store: 'PLAY_STORE', product_id: 'premium_monthly', original_transaction_id: `${run}-tx6`, transaction_id: `${run}-tx6`,
      period_type: 'NORMAL', price: 2.99, price_in_purchased_currency: 2.99,
    };
    const playStart = { ...play, type: 'INITIAL_PURCHASE', id: `${run}-tx6-start`, expiration_at_ms: now + week };
    assert.equal(await webhook(playStart), 200, 'a purchase in the other store');
    const toSecond = {
      type: 'TRANSFER', id: `${run}-play-moved`, event_timestamp_ms: now, environment: 'SANDBOX', store: 'PLAY_STORE',
      transferred_from: [userId], transferred_to: [randomUUID(), secondId],
    };
    assert.equal(await webhook(toSecond), 200, 'transfer of the Play purchase');
    assert.equal((await subscription('tx6'))?.user_id, secondId, 'a transfer reaches the first account of its list that exists');
    assert.equal((await subscription('tx5'))?.user_id, userId, 'what was bought in the other store stays where it is');

    // Restored back, then the first transfer is delivered a second time
    // (RevenueCat retries when our answer got lost): an event already applied
    // is not applied again, or the purchase would leave once more.
    assert.equal(await webhook({ ...toSecond, id: `${run}-play-back`, transferred_from: [secondId], transferred_to: [userId] }), 200, 'restored back');
    assert.equal((await subscription('tx6'))?.user_id, userId, 'the Play purchase is back');
    assert.equal((await subscription('tx3'))?.user_id, secondId, 'and the App Store subscription of the second account did not come with it');
    assert.equal(await webhook(toSecond), 200, 'the first transfer delivered again');
    assert.equal((await subscription('tx6'))?.user_id, userId, 'a transfer already applied is not applied again');
    assert.equal(await webhook({ ...play, type: 'EXPIRATION', id: `${run}-tx6-expire`, expiration_reason: 'UNSUBSCRIBE', expiration_at_ms: now }), 200, 'expiration');
    assert.equal(await webhook(playStart), 200, 'its purchase delivered again');
    assert.equal((await subscription('tx6'))?.active, false, 'a purchase delivered again does not reopen what has expired since');

    // An event that cannot be kept (its id holds a character the database
    // refuses) still gives what was paid for: only the record is missing.
    assert.equal(await webhook({
      ...play, type: 'INITIAL_PURCHASE', id: `${run}-nul\u0000`, original_transaction_id: `${run}-tx7`, transaction_id: `${run}-tx7`, expiration_at_ms: now + week,
    }), 200, 'an event the database cannot keep');
    assert.equal((await subscription('tx7'))?.user_id, userId, 'the purchase is applied all the same');
    const [{ unkept }] = await sql`select count(*)::int as unkept from subscription_events where original_transaction_id = ${`${run}-tx7`}`;
    assert.equal(unkept, 0, 'and it is the record that is missing');

    // A date no calendar holds in a field that is only measurement: the
    // purchase goes through, the field is left empty.
    assert.equal(await webhook({
      ...play, type: 'RENEWAL', id: `${run}-odd-date`, original_transaction_id: `${run}-tx8`, transaction_id: `${run}-tx8`,
      purchased_at_ms: 1e20, expiration_at_ms: now + week,
    }), 200, 'a purchase date that cannot be read');
    assert.equal((await subscription('tx8'))?.active, true, 'the purchase is applied');
    const [oddDate] = await sql`select purchased_at from subscription_events where rc_event_id = ${`${run}-odd-date`}`;
    assert.equal(oddDate?.purchased_at, null, 'and kept, without the date');

    // The end of the period cannot be read: nothing can be given safely, so
    // nothing is applied AND nothing is kept, and RevenueCat is told to send
    // it again. The same event sent again, readable this time, does both.
    const badEnd = { ...play, type: 'RENEWAL', id: `${run}-bad-end`, original_transaction_id: `${run}-tx9`, transaction_id: `${run}-tx9` };
    assert.equal(await webhook({ ...badEnd, expiration_at_ms: 1e20 }), 500, 'an event that cannot be applied is refused');
    assert.equal(await subscription('tx9'), undefined, 'nothing is applied');
    const [{ refused }] = await sql`select count(*)::int as refused from subscription_events where rc_event_id = ${`${run}-bad-end`}`;
    assert.equal(refused, 0, 'and nothing is kept, or its next delivery would be taken for one already applied');
    assert.equal(await webhook({ ...badEnd, expiration_at_ms: now + week }), 200, 'delivered again');
    assert.equal((await subscription('tx9'))?.active, true, 'the delivery that can be applied is');

    // A transfer that names no store moves everything the account bought.
    assert.equal(await webhook({
      type: 'TRANSFER', id: `${run}-all-moved`, event_timestamp_ms: now, environment: 'SANDBOX',
      transferred_from: [userId], transferred_to: [secondId],
    }), 200, 'transfer without a store');
    assert.equal((await subscription('tx5'))?.user_id, secondId, 'the App Store lifetime follows');
    assert.equal((await subscription('tx9'))?.user_id, secondId, 'and so does the Play subscription');

    const kept = await sql`
      select rc_event_id, type, period_type, environment, price_usd, currency, cancel_reason, expiration_reason
      from subscription_events where user_id = ${userId}`;
    assert.deepEqual(
      kept.map((e) => e.type).sort(),
      [
        'BILLING_ISSUE', 'BILLING_ISSUE', 'CANCELLATION', 'EXPIRATION', 'INITIAL_PURCHASE', 'INITIAL_PURCHASE', 'INITIAL_PURCHASE',
        'NON_RENEWING_PURCHASE', 'REFUND_REVERSED', 'RENEWAL', 'RENEWAL', 'RENEWAL', 'RENEWAL', 'SUBSCRIPTION_PAUSED', 'TRANSFER',
      ],
      'one row per event of the account: an event delivered twice is one row',
    );
    const keptBySecond = await sql`select type from subscription_events where user_id = ${secondId}`;
    assert.deepEqual(
      keptBySecond.map((e) => e.type).sort(),
      ['BILLING_ISSUE', 'EXPIRATION', 'RENEWAL', 'TRANSFER', 'TRANSFER', 'TRANSFER'],
      'a transfer is kept with the account it reaches',
    );
    const start = kept.find((e) => e.rc_event_id === `${run}-purchase`)!;
    assert.deepEqual(
      { period: start.period_type, env: start.environment, price: start.price_usd, currency: start.currency },
      { period: 'TRIAL', env: 'SANDBOX', price: 0, currency: 'EUR' },
      'the trial start keeps its period, environment and price',
    );
    assert.equal(kept.find((e) => e.type === 'CANCELLATION')!.cancel_reason, 'UNSUBSCRIBE');
    const orphans = await sql`
      select rc_event_id, payload from subscription_events
      where user_id is null and rc_event_id in ${sql([transferId, strangerId, nowhereId])}`;
    assert.equal(orphans.length, 3, 'events for unknown accounts are kept without an account');
    for (const orphan of orphans) {
      const fields = Object.keys(orphan.payload as Record<string, unknown>);
      for (const who of ['app_user_id', 'aliases', 'transferred_from', 'transferred_to']) {
        assert.ok(!fields.includes(who), `${orphan.rc_event_id} keeps no ${who}`);
      }
    }
    await sql`delete from subscription_events where rc_event_id in ${sql([transferId, strangerId, nowhereId])}`;
    const gone = await fetch(`${BASE}/api/auth/account`, { method: 'DELETE', headers: { Authorization: `Bearer ${secondToken}` } });
    assert.equal(gone.status, 200, 'second account deleted');
    const late = await fetch(`${BASE}/api/events`, {
      method: 'POST', headers: { Authorization: `Bearer ${secondToken}`, 'Content-Type': 'application/json' }, body: JSON.stringify({ name: 'paywall.themes' }),
    });
    assert.equal(late.status, 401, 'an event sent by an account just deleted (its access token still valid) is refused, not a 500');
    assert.equal((await late.json()).code, 'account_deleted', 'with why: its session is over (chantier 9)');
  }

  // --- the webhook asks RevenueCat (chantier 9, lot 4, task 3) ---------------
  // The server's RevenueCat is its stub (REVENUECAT_STUB=on), set here.
  if (webhookSecret && sql) {
    const rcSet = async (change: Record<string, unknown>) => {
      const res = await fetch(`${BASE}/api/test/revenuecat`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(change) });
      assert.equal(res.status, 200, 'the server runs with the RevenueCat stub (REVENUECAT_STUB=on)');
      return res.json();
    };
    const run = `wh-${Date.now()}`;
    const t = Date.now();
    const year = t + 365 * 24 * 60 * 60 * 1000;
    const rowBy = async (original: string) => (await sql`select * from subscriptions where original_transaction_id = ${original}`)[0];
    const buyer = await newInvisible();
    const base = { app_user_id: buyer.id, environment: 'PRODUCTION', store: 'APP_STORE', product_id: 'premium_yearly', event_timestamp_ms: t, currency: 'EUR', country_code: 'FR' };
    await rcSet({ reset: true });

    // A purchase on an invisible account: who bought it, its carrier, counted; its RevenueCat id learnt after the commit.
    const [{ before }] = await sql`select coalesce(sum(count), 0)::int as before from sync_stats where kind = 'purchase.by_invisible'`;
    await rcSet({ customers: { [buyer.id]: [{ rcId: `${run}-a`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-A1`], product: 'premium_yearly', endsAt: year }] } });
    assert.equal(await webhook({ ...base, type: 'INITIAL_PURCHASE', id: `${run}-a1`, original_transaction_id: `${run}-A1`, transaction_id: `${run}-A1`, expiration_at_ms: year }), 200);
    let row = await rowBy(`${run}-A1`);
    assert.deepEqual([row.user_id, row.bought_by, row.latest_transaction_id, row.rc_id, row.ownership], [buyer.id, buyer.id, `${run}-A1`, `${run}-a`, 'purchased']);
    assert.deepEqual((await sql`select user_id from purchase_carriers where original_transaction_id = ${`${run}-A1`}`).map((c) => c.user_id), [buyer.id]);
    const [{ after }] = await sql`select coalesce(sum(count), 0)::int as after from sync_stats where kind = 'purchase.by_invisible'`;
    assert.equal(after, before + 1, 'a purchase by an invisible account is counted');
    assert.equal(await webhook({ ...base, environment: 'SANDBOX', type: 'INITIAL_PURCHASE', id: `${run}-sb`, original_transaction_id: `${run}-SB`, transaction_id: `${run}-SB`, expiration_at_ms: year }), 200);
    const [{ sandbox }] = await sql`select coalesce(sum(count), 0)::int as sandbox from sync_stats where kind = 'purchase.by_invisible'`;
    assert.equal(sandbox, after, 'a sandbox purchase is not counted (the purchase script reads production)');
    // A renewal: its own transaction becomes the latest.
    assert.equal(await webhook({ ...base, type: 'RENEWAL', id: `${run}-a2`, original_transaction_id: `${run}-A1`, transaction_id: `${run}-A2`, expiration_at_ms: year + 1000 }), 200);
    assert.equal((await rowBy(`${run}-A1`)).latest_transaction_id, `${run}-A2`);

    // An event of an account that is not ours updates the row it has, and never makes one.
    assert.equal(await webhook({ ...base, app_user_id: '$RCAnonymousID:wh', type: 'RENEWAL', id: `${run}-a3`, original_transaction_id: `${run}-A1`, transaction_id: `${run}-A3`, expiration_at_ms: year + 2000 }), 200);
    row = await rowBy(`${run}-A1`);
    assert.deepEqual([row.user_id, row.latest_transaction_id, row.expires_at.getTime()], [buyer.id, `${run}-A3`, year + 2000]);
    assert.equal(await webhook({ ...base, app_user_id: '$RCAnonymousID:wh', type: 'INITIAL_PURCHASE', id: `${run}-n1`, original_transaction_id: `${run}-N1`, transaction_id: `${run}-N1`, expiration_at_ms: year }), 200);
    assert.equal(await rowBy(`${run}-N1`), undefined, 'no row for no one');

    // Family Sharing is said; a subscription event without an end is no lifetime: RevenueCat is asked instead.
    assert.equal(await webhook({ ...base, type: 'INITIAL_PURCHASE', id: `${run}-f1`, is_family_share: true, original_transaction_id: `${run}-F1`, transaction_id: `${run}-F1`, expiration_at_ms: year }), 200);
    assert.equal((await rowBy(`${run}-F1`)).ownership, 'family_shared');
    await rcSet({ customers: { [buyer.id]: [
      { rcId: `${run}-a`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-A1`, `${run}-A3`], product: 'premium_yearly', endsAt: year + 2000 },
      { rcId: `${run}-e`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-E1`], product: 'premium_monthly', endsAt: year },
    ] } });
    assert.equal(await webhook({ ...base, type: 'INITIAL_PURCHASE', id: `${run}-e1`, original_transaction_id: `${run}-E1`, transaction_id: `${run}-E1`, expiration_at_ms: null }), 200);
    row = await rowBy(`${run}-E1`);
    assert.ok(row, 'RevenueCat was asked about the account');
    assert.equal(row.expires_at?.getTime(), year, 'with the end RevenueCat gives, never none');

    // A lifetime refunded: the cancellation itself ends it.
    const [{ beforeLife }] = await sql`select coalesce(sum(count), 0)::int as "beforeLife" from sync_stats where kind = 'purchase.by_invisible'`;
    assert.equal(await webhook({ ...base, type: 'NON_RENEWING_PURCHASE', id: `${run}-l1`, product_id: 'premium_lifetime', original_transaction_id: `${run}-L1`, transaction_id: `${run}-L1`, expiration_at_ms: null }), 200);
    assert.equal((await rowBy(`${run}-L1`)).expires_at, null, 'a lifetime');
    const [{ lifetimes }] = await sql`select coalesce(sum(count), 0)::int as lifetimes from sync_stats where kind = 'purchase.by_invisible'`;
    assert.equal(lifetimes, beforeLife + 1, 'a lifetime bought without an account is counted too (review of lot 4, minor 7)');
    assert.equal(await webhook({ ...base, type: 'CANCELLATION', id: `${run}-l2`, product_id: 'premium_lifetime', cancel_reason: 'CUSTOMER_SUPPORT', original_transaction_id: `${run}-L1`, transaction_id: `${run}-L1`, expiration_at_ms: null }), 200);
    row = await rowBy(`${run}-L1`);
    assert.deepEqual([row.active, row.ended_at !== null], [false, true], 'a lifetime refunded is over');

    // Two rows of one purchase (one made from RevenueCat before its events came): made one when its id is learnt.
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, latest_transaction_id, expires_at, active, rc_id)
      values (${buyer.id}, 'apple', 'premium_yearly', ${`${run}-T2`}, ${`${run}-T2`}, ${new Date(year)}, true, ${`${run}-t`})`;
    await rcSet({ customers: { [buyer.id]: [{ rcId: `${run}-t`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-T1`, `${run}-T2`, `${run}-T3`], product: 'premium_yearly', endsAt: year }] } });
    assert.equal(await webhook({ ...base, type: 'RENEWAL', id: `${run}-t3`, original_transaction_id: `${run}-T1`, transaction_id: `${run}-T3`, expiration_at_ms: year }), 200);
    const twinRows = await sql`select original_transaction_id, rc_id from subscriptions where original_transaction_id like ${`${run}-T%`}`;
    assert.deepEqual(twinRows.map((r) => [r.original_transaction_id, r.rc_id]), [[`${run}-T1`, `${run}-t`]], 'one row, with the true original id');

    // A transfer: RevenueCat says what moved; what it says stays, stays.
    const from = await newInvisible();
    const to = await newInvisible();
    for (const [tx, product] of [['P1', 'premium_yearly'], ['P2', 'premium_monthly']]) {
      assert.equal(await webhook({ ...base, app_user_id: from.id, product_id: product, type: 'INITIAL_PURCHASE', id: `${run}-${tx}`, original_transaction_id: `${run}-${tx}`, transaction_id: `${run}-${tx}`, expiration_at_ms: year }), 200);
    }
    await rcSet({ customers: {
      [from.id]: [{ rcId: `${run}-p2`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-P2`], product: 'premium_monthly', endsAt: year }],
      [to.id]: [{ rcId: `${run}-p1`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-P1`], product: 'premium_yearly', endsAt: year, originalCustomerId: from.id }],
    } });
    assert.equal(await webhook({ type: 'TRANSFER', id: `${run}-tr1`, event_timestamp_ms: t, environment: 'PRODUCTION', transferred_from: [from.id], transferred_to: [to.id] }), 200);
    assert.deepEqual([(await rowBy(`${run}-P1`)).user_id, (await rowBy(`${run}-P2`)).user_id], [to.id, from.id], 'only what RevenueCat moved moves');
    assert.deepEqual((await sql`select user_id from purchase_carriers where original_transaction_id = ${`${run}-P1`} order by since`).map((c) => c.user_id), [from.id, to.id]);

    // RevenueCat down: the transfer moves what it moved before lot 4 — never worse than before.
    await rcSet({ mode: 'down' });
    assert.equal(await webhook({ type: 'TRANSFER', id: `${run}-tr2`, event_timestamp_ms: t, environment: 'PRODUCTION', store: 'APP_STORE', transferred_from: [from.id], transferred_to: [to.id] }), 200);
    assert.equal((await rowBy(`${run}-P2`)).user_id, to.id);
    await rcSet({ mode: 'up' });

    // A purchase made under an anonymous id reaches an account of ours: RevenueCat is asked, it arrives (PRICING, point 2).
    const late = await newInvisible();
    await rcSet({ customers: { [late.id]: [{ rcId: `${run}-z`, kind: 'purchase', store: 'app_store', storeIds: [`${run}-Z1`], product: 'premium_lifetime', originalCustomerId: '$RCAnonymousID:wh' }] } });
    assert.equal(await webhook({ type: 'TRANSFER', id: `${run}-tr3`, event_timestamp_ms: t, environment: 'PRODUCTION', transferred_from: ['$RCAnonymousID:wh'], transferred_to: [late.id] }), 200);
    row = await rowBy(`${run}-Z1`);
    assert.deepEqual([row?.user_id, row?.expires_at, row?.active], [late.id, null, true], 'the lifetime arrives on the account');

    await sql`delete from users where id in ${sql([buyer.id, from.id, to.id, late.id])}`;
    await sql`delete from subscription_events where rc_event_id like ${`${run}-%`}`;
    await rcSet({ reset: true });
  }

  // --- verify, and the messages of a Premium that changes (chantier 9, lot 4, task 4)
  if (webhookSecret && sql) {
    const rcSet = async (change: Record<string, unknown>) => {
      const res = await fetch(`${BASE}/api/test/revenuecat`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(change) });
      assert.equal(res.status, 200, 'the server runs with the RevenueCat stub (REVENUECAT_STUB=on)');
    };
    const as = (token: string) => async (method: string, path: string, body?: unknown) => {
      const res = await fetch(`${BASE}${path}`, { method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` }, body: body === undefined ? undefined : JSON.stringify(body) });
      return { status: res.status, json: await res.json().catch(() => null) as Json };
    };
    const run = `vf-${Date.now()}`;
    const year = Date.now() + 365 * 24 * 60 * 60 * 1000;
    // The number a phone has seen (a fresh account at 0 would read the full copy, which says no notice).
    const seenBy = async (c: ReturnType<typeof as>) => {
      await c('PATCH', '/api/auth/settings', { theme: 'defaultTheme' });
      return (await c('GET', '/api/sync?since=0')).json.rev as number;
    };
    const life = (rcId: string, storeId: string, more: Record<string, unknown> = {}) => ({ rcId, kind: 'purchase', store: 'app_store', storeIds: [storeId], product: 'premium_lifetime', ...more });
    await rcSet({ reset: true });

    const v1 = await newInvisible();
    const v1Call = as(v1.json.accessToken);
    assert.equal((await fetch(`${BASE}/api/purchase/verify`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{"path":"purchase"}' })).status, 401);
    assert.equal((await v1Call('POST', '/api/purchase/verify', { path: 'elsewhere' })).status, 400, 'a path it does not know');

    // RevenueCat silent: nothing checked, nothing changed.
    await rcSet({ mode: 'down', customers: { [v1.id]: [life(`${run}-1`, `${run}-L1`)] } });
    let v = await v1Call('POST', '/api/purchase/verify', { path: 'purchase' });
    assert.deepEqual([v.status, v.json], [200, { checked: false }]);
    await rcSet({ mode: 'up' });

    // A purchase without an account: on the invisible account, the session that reported it kept; its last contact counted.
    await sql`update users set last_seen_at = now() - interval '2 hours' where id = ${v1.id}`;
    v = await v1Call('POST', '/api/purchase/verify', { path: 'purchase' });
    assert.equal(v.status, 200, JSON.stringify(v.json));
    assert.deepEqual([v.json.checked, v.json.premium, v.json.found, v.json.ended, v.json.double], [true, true, [{ rcId: `${run}-1`, store: 'apple', product: 'premium_lifetime', cameFrom: 'none', alreadyOwned: false }], [], null]);
    const [bought] = await sql`select bought_by, bought_session_id from subscriptions where rc_id = ${`${run}-1`}`;
    const sidOf = (token: string) => (JSON.parse(Buffer.from(token.split('.')[1], 'base64url').toString()) as { sid: string }).sid;
    assert.deepEqual([bought.bought_by, bought.bought_session_id], [v1.id, sidOf(v1.json.accessToken)]);
    const [seen] = await sql`select last_seen_at > now() - interval '1 minute' as recent from users where id = ${v1.id}`;
    assert.equal(seen.recent, true, 'verify is a contact of the app');

    // The webhook first, then the phone's verify: the session that reported it is kept all the same (review of lot 4, I2).
    const wf = await newInvisible();
    await rcSet({ customers: { [wf.id]: [life(`${run}-wf`, `${run}-LWF`)] } });
    assert.equal(await webhook({
      app_user_id: wf.id, environment: 'PRODUCTION', store: 'APP_STORE', product_id: 'premium_lifetime', event_timestamp_ms: Date.now(),
      type: 'NON_RENEWING_PURCHASE', id: `${run}-wf-buy`, original_transaction_id: `${run}-LWF`, transaction_id: `${run}-LWF`, expiration_at_ms: null,
    }), 200);
    const [early] = await sql`select rc_id, bought_by, bought_session_id from subscriptions where original_transaction_id = ${`${run}-LWF`}`;
    assert.deepEqual([early.rc_id, early.bought_by, early.bought_session_id], [`${run}-wf`, wf.id, null], 'in step already: no op will run');
    assert.equal((await as(wf.json.accessToken)('POST', '/api/purchase/verify', { path: 'purchase' })).json.premium, true);
    const [later] = await sql`select bought_session_id from subscriptions where original_transaction_id = ${`${run}-LWF`}`;
    assert.equal(later.bought_session_id, sidOf(wf.json.accessToken));
    await sql`delete from users where id = ${wf.id}`;

    // Restored on another phone without an account (case 43): the first one is told live, then by its next sync.
    const socket = new WebSocket(`${BASE.replace(/^http/, 'ws')}/ws`);
    const heard: Json[] = [];
    await new Promise<void>((resolve, reject) => {
      socket.on('open', () => socket.send(JSON.stringify({ type: 'auth', token: v1.json.accessToken })));
      socket.on('message', (raw) => {
        const m = JSON.parse(String(raw)) as Json;
        if (m.event === 'auth:ok') resolve();
        heard.push(m);
      });
      socket.on('error', reject);
    });
    const before = await seenBy(v1Call);
    const v2 = await newInvisible();
    await rcSet({ customers: { [v1.id]: [], [v2.id]: [life(`${run}-1`, `${run}-L1`, { originalCustomerId: v1.id })] } });
    v = await as(v2.json.accessToken)('POST', '/api/purchase/verify', { path: 'restore' });
    assert.deepEqual([v.json.premium, v.json.found.map((f: Json) => [f.cameFrom, f.alreadyOwned])], [true, [['invisible', true]]]);
    for (let i = 0; i < 40 && !heard.some((m) => m.event === 'premium'); i++) await new Promise((r) => setTimeout(r, 25));
    assert.deepEqual(heard.filter((m) => m.event === 'premium').map((m) => m.data), [{ premium: false }], 'the phone that lost it hears it live');
    assert.ok(heard.some((m) => m.event === 'sync'), 'and syncs');
    socket.close();
    const read = (await v1Call('GET', `/api/sync?since=${before}`)).json;
    assert.equal(read.premium, false);
    assert.deepEqual(read.notices, [{ kind: 'premium_moved', count: 0, data: { to: 'invisible', store: 'apple', canTakeBack: false } }]);
    assert.ok(read.rev > before, 'the notice has a number of its own');

    // An attached account that bought it itself loses it to a phone without an account: it may take it back (case 44).
    const buyerMail = `smoke-${run}@example.com`;
    const a1 = await codeSignIn(buyerMail);
    const a1Call = as(a1.accessToken);
    await rcSet({ customers: { [a1.userId]: [life(`${run}-2`, `${run}-L2`)] } });
    assert.equal((await a1Call('POST', '/api/purchase/verify', { path: 'purchase' })).json.premium, true);
    const a1Rev = await seenBy(a1Call);
    const v3 = await newInvisible();
    await rcSet({ customers: { [a1.userId]: [], [v3.id]: [life(`${run}-2`, `${run}-L2`, { originalCustomerId: a1.userId })] } });
    v = await as(v3.json.accessToken)('POST', '/api/purchase/verify', { path: 'restore' });
    assert.deepEqual(v.json.found.map((f: Json) => f.cameFrom), ['attached']);
    assert.deepEqual((await a1Call('GET', `/api/sync?since=${a1Rev}`)).json.notices, [{ kind: 'premium_moved', count: 0, data: { to: 'invisible', store: 'apple', canTakeBack: true } }]);
    // …one it only had by a restore may not: nothing proves it is its own.
    await rcSet({ customers: { [v2.id]: [], [a1.userId]: [life(`${run}-1`, `${run}-L1`, { originalCustomerId: v1.id })] } });
    assert.deepEqual((await a1Call('POST', '/api/purchase/verify', { path: 'restore' })).json.found.map((f: Json) => f.cameFrom), ['invisible']);
    const a1Again = await seenBy(a1Call);
    await rcSet({ customers: { [a1.userId]: [], [v2.id]: [life(`${run}-1`, `${run}-L1`, { originalCustomerId: v1.id })] } });
    await as(v2.json.accessToken)('POST', '/api/purchase/verify', { path: 'restore' });
    assert.deepEqual((await a1Call('GET', `/api/sync?since=${a1Again}`)).json.notices.map((n: Json) => n.data), [{ to: 'invisible', store: 'apple', canTakeBack: false }]);

    // A purchase that ends (case 47): an expiration, a refund — said once, with its date.
    const hour = 60 * 60 * 1000;
    const ev = { app_user_id: v3.id, environment: 'PRODUCTION', store: 'APP_STORE', product_id: 'premium_monthly', event_timestamp_ms: Date.now(), currency: 'EUR', country_code: 'FR' };
    assert.equal(await webhook({ ...ev, type: 'INITIAL_PURCHASE', id: `${run}-m1`, original_transaction_id: `${run}-M1`, transaction_id: `${run}-M1`, expiration_at_ms: Date.now() + hour }), 200);
    const v3Call = as(v3.json.accessToken);
    await rcSet({ customers: { [v3.id]: [] } });
    const v3Rev = await seenBy(v3Call);
    assert.equal(await webhook({ ...ev, app_user_id: v3.id, type: 'CANCELLATION', id: `${run}-l2-refund`, product_id: 'premium_lifetime', cancel_reason: 'CUSTOMER_SUPPORT', original_transaction_id: `${run}-L2`, transaction_id: `${run}-L2`, expiration_at_ms: null }), 200);
    const stillPremium = (await v3Call('GET', `/api/sync?since=${v3Rev}`)).json;
    assert.deepEqual([stillPremium.premium, stillPremium.notices], [true, []], 'the monthly one still runs: no notice');
    const endsAt = Date.now() - 1000;
    await sql`update subscriptions set expires_at = ${new Date(endsAt)} where original_transaction_id = ${`${run}-M1`}`;
    assert.equal(await webhook({ ...ev, type: 'EXPIRATION', id: `${run}-m1-end`, original_transaction_id: `${run}-M1`, transaction_id: `${run}-M1`, expiration_at_ms: endsAt }), 200);
    const ended = (await v3Call('GET', `/api/sync?since=${v3Rev}`)).json;
    assert.deepEqual(ended.notices, [{ kind: 'premium_ended', count: 0, data: { at: new Date(endsAt).toISOString(), refunded: false } }]);
    assert.equal(await webhook({ ...ev, type: 'EXPIRATION', id: `${run}-m1-end-again`, original_transaction_id: `${run}-M1`, transaction_id: `${run}-M1`, expiration_at_ms: endsAt }), 200);
    assert.deepEqual((await v3Call('GET', `/api/sync?since=${ended.rev}`)).json.notices, [], 'an end already said is not said again');
    // A purchase event that names another account of ours takes the purchase there: the account it left is told.
    const v5 = await newInvisible();
    const v5Call = as(v5.json.accessToken);
    assert.equal(await webhook({ ...ev, app_user_id: v5.id, type: 'INITIAL_PURCHASE', id: `${run}-m5`, original_transaction_id: `${run}-M5`, transaction_id: `${run}-M5`, expiration_at_ms: year }), 200);
    const v5Rev = await seenBy(v5Call);
    const v6 = await newInvisible();
    assert.equal(await webhook({ ...ev, app_user_id: v6.id, type: 'RENEWAL', id: `${run}-m5b`, original_transaction_id: `${run}-M5`, transaction_id: `${run}-M5b`, expiration_at_ms: year + 1000 }), 200);
    assert.deepEqual((await v5Call('GET', `/api/sync?since=${v5Rev}`)).json.notices.map((n: Json) => [n.kind, n.data.to]), [['premium_moved', 'invisible']]);
    // A refund, on the account that has nothing else.
    const v4 = await newInvisible();
    assert.equal(await webhook({ ...ev, app_user_id: v4.id, type: 'NON_RENEWING_PURCHASE', id: `${run}-l4`, product_id: 'premium_lifetime', original_transaction_id: `${run}-L4`, transaction_id: `${run}-L4`, expiration_at_ms: null }), 200);
    const v4Call = as(v4.json.accessToken);
    const v4Rev = await seenBy(v4Call);
    assert.equal(await webhook({ ...ev, app_user_id: v4.id, type: 'CANCELLATION', id: `${run}-l4-refund`, product_id: 'premium_lifetime', cancel_reason: 'CUSTOMER_SUPPORT', original_transaction_id: `${run}-L4`, transaction_id: `${run}-L4`, expiration_at_ms: null }), 200);
    const refunded = (await v4Call('GET', `/api/sync?since=${v4Rev}`)).json.notices;
    assert.deepEqual(refunded.map((n: Json) => [n.kind, n.data.refunded]), [['premium_ended', true]]);

    // Two purchases on one account (case 26): the one too many is named, with where to cancel it.
    await rcSet({ customers: { [v4.id]: [life(`${run}-4`, `${run}-L4b`), { rcId: `${run}-5`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-S5`], product: 'premium_monthly', endsAt: year }] } });
    v = await v4Call('POST', '/api/purchase/verify', { path: 'restore' });
    assert.deepEqual(v.json.double, { store: 'apple', product: 'premium_monthly', cancelUrl: 'https://apps.apple.com/account/subscriptions' });

    // A purchase event moving a purchase while the phone that held it verifies: both answer,
    // whatever order their locks come in (review of lot 4, minor 1).
    const vA = await newInvisible();
    const vB = await newInvisible();
    for (let round = 0; round < 8; round++) {
      const holderNow = round % 2 === 0 ? vA : vB;
      const named = round % 2 === 0 ? vB : vA;
      await rcSet({ delayMs: 0, customers: { [holderNow.id]: [{ rcId: `${run}-race`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-RACE`], product: 'premium_yearly', endsAt: year }], [named.id]: [] } });
      const answers = await Promise.all([
        webhook({ ...ev, app_user_id: named.id, type: 'RENEWAL', id: `${run}-race-${round}`, original_transaction_id: `${run}-RACE`, transaction_id: `${run}-RACE-${round}`, expiration_at_ms: year }),
        as(holderNow.json.accessToken)('POST', '/api/purchase/verify', { path: 'restore' }).then((x) => x.status),
      ]);
      assert.deepEqual(answers, [200, 200], `round ${round}`);
    }
    await sql`delete from users where id in ${sql([vA.id, vB.id])}`;

    // Per account, a budget.
    let limited = 0;
    for (let i = 0; i < 40 && limited === 0; i++) if ((await v4Call('POST', '/api/purchase/verify', { path: 'arrival' })).status === 429) limited = i;
    assert.ok(limited > 0, 'verify has a budget per account');

    // An account deleted is no buyer any more of a purchase another account holds (review of lot 4, minor 9).
    assert.equal((await sql`select bought_by from subscriptions where rc_id = ${`${run}-1`}`)[0].bought_by, v1.id);
    assert.equal((await v1Call('DELETE', '/api/auth/account')).status, 200);
    assert.equal((await sql`select bought_by from subscriptions where rc_id = ${`${run}-1`}`)[0].bought_by, null);
    await sql`delete from users where id in ${sql([v2.id, v3.id, v4.id, v5.id, v6.id, a1.userId])}`;
    await sql`delete from subscription_events where rc_event_id like ${`${run}-%`}`;
    await rcSet({ reset: true });
  }

  // --- attach, join, delete with a purchase; « Reprendre mon Premium » (chantier 9, lot 4, task 5)
  if (webhookSecret && sql) {
    const rcSet = async (change: Record<string, unknown>) => {
      const res = await fetch(`${BASE}/api/test/revenuecat`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(change) });
      assert.equal(res.status, 200, 'the server runs with the RevenueCat stub (REVENUECAT_STUB=on)');
      return res.json() as Promise<Json>;
    };
    const as = (token: string) => async (method: string, path: string, body?: unknown) => {
      const res = await fetch(`${BASE}${path}`, { method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Forwarded-For': someNet() }, body: body === undefined ? undefined : JSON.stringify(body) });
      return { status: res.status, json: await res.json().catch(() => null) as Json };
    };
    const proveWith = async (c: ReturnType<typeof as>, mail: string) => {
      await knownCode(mail, '123456');
      return (await c('POST', '/api/auth/identity/prove', { email: mail, code: '123456', requestId: randomUUID() })).json;
    };
    const run = `jn-${Date.now()}`;
    const year = Date.now() + 365 * 24 * 60 * 60 * 1000;
    const life = (rcId: string, storeId: string, more: Record<string, unknown> = {}) => ({ rcId, kind: 'purchase', store: 'app_store', storeIds: [storeId], product: 'premium_lifetime', ...more });
    const buyerOf = async (rcId: string) => (await sql`select user_id, bought_by from subscriptions where rc_id = ${rcId}`)[0];
    await rcSet({ reset: true });

    // Attached from the phone that bought: it stays the buyer; its memory of carrying it goes.
    const v = await newInvisible();
    const vCall = as(v.json.accessToken);
    await rcSet({ customers: { [v.id]: [life(`${run}-1`, `${run}-L1`)] } });
    assert.equal((await vCall('POST', '/api/purchase/verify', { path: 'purchase' })).json.premium, true);
    assert.equal((await sql`select count(*)::int as n from purchase_carriers where user_id = ${v.id}`)[0].n, 1);
    const vProof = await proveWith(vCall, `smoke-${run}-v@example.com`);
    assert.equal((await vCall('POST', '/api/auth/attach', { token: vProof.token })).status, 200);
    assert.deepEqual(await buyerOf(`${run}-1`), { user_id: v.id, bought_by: v.id });
    assert.equal((await sql`select count(*)::int as n from purchase_carriers where user_id = ${v.id}`)[0].n, 0, 'an account with an identity carries nothing for anyone');
    // From another phone of the account (opened by its key): nothing proves the purchase is its own.
    const w = await newInvisible();
    await rcSet({ customers: { [w.id]: [life(`${run}-2`, `${run}-L2`)] } });
    assert.equal((await as(w.json.accessToken)('POST', '/api/purchase/verify', { path: 'purchase' })).json.premium, true);
    const wOther = (await postJson('/api/auth/key', { id: w.id, key: w.key })).json.accessToken as string;
    const wProof = await proveWith(as(wOther), `smoke-${run}-w@example.com`);
    assert.equal((await as(wOther)('POST', '/api/auth/attach', { token: wProof.token })).status, 200);
    assert.deepEqual(await buyerOf(`${run}-2`), { user_id: w.id, bought_by: null });

    // Joining with a purchase (case 25): it follows here and at RevenueCat; two purchases are said (case 26).
    const tMail = `smoke-${run}-t@example.com`;
    const t = await codeSignIn(tMail);
    const j = await newInvisible();
    const jCall = as(j.json.accessToken);
    await rcSet({ customers: {
      [j.id]: [life(`${run}-3`, `${run}-L3`)],
      [t.userId]: [{ rcId: `${run}-4`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-S4`], product: 'premium_monthly', endsAt: year }],
    } });
    assert.equal((await jCall('POST', '/api/purchase/verify', { path: 'purchase' })).json.premium, true);
    const jProof = await proveWith(jCall, tMail);
    const jRequest = randomUUID();
    let joined = await jCall('POST', '/api/auth/join', { token: jProof.token, requestId: jRequest, key: j.key });
    assert.equal(joined.status, 200, JSON.stringify(joined.json));
    assert.deepEqual([joined.json.purchaseFollowed, joined.json.double], [true, { store: 'apple', product: 'premium_monthly', cancelUrl: 'https://apps.apple.com/account/subscriptions' }]);
    assert.deepEqual(await buyerOf(`${run}-3`), { user_id: t.userId, bought_by: t.userId }, 'the buyer, joined from the phone that bought');
    let stub = await rcSet({});
    assert.ok(stub.calls.some((c: Json) => c.op === 'transfer' && c.from === j.id && c.to === t.userId && c.appIds === null), 'RevenueCat moves it too');
    assert.deepEqual(stub.customers[t.userId].map((i: Json) => i.rcId).sort(), [`${run}-3`, `${run}-4`]);
    const replay = await fetch(`${BASE}/api/auth/join`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ requestId: jRequest, id: j.id, key: j.key }) });
    const replayed = await replay.json() as Json;
    assert.deepEqual([replay.status, replayed.purchaseFollowed, replayed.double?.product], [200, true, 'premium_monthly'], 'a replay says the same');

    // RevenueCat down at the join: ours follows all the same; the app is told to sync its purchases.
    const uMail = `smoke-${run}-u@example.com`;
    const u = await codeSignIn(uMail);
    const k = await newInvisible();
    const kCall = as(k.json.accessToken);
    await rcSet({ customers: { [k.id]: [life(`${run}-5`, `${run}-L5`)] } });
    assert.equal((await kCall('POST', '/api/purchase/verify', { path: 'purchase' })).json.premium, true);
    await rcSet({ mode: 'down' });
    joined = await kCall('POST', '/api/auth/join', { token: (await proveWith(kCall, uMail)).token, requestId: randomUUID(), key: k.key });
    assert.deepEqual([joined.status, joined.json.purchaseFollowed, joined.json.double], [200, false, null]);
    assert.equal((await buyerOf(`${run}-5`)).user_id, u.userId, 'never free between the two');
    await rcSet({ mode: 'up' });

    // Joined from the other phone of the invisible account (opened by its key): the buyer is not known any more.
    const xMail = `smoke-${run}-x@example.com`;
    const x = await codeSignIn(xMail);
    const y = await newInvisible();
    await rcSet({ customers: { [y.id]: [life(`${run}-7`, `${run}-L7`)] } });
    assert.equal((await as(y.json.accessToken)('POST', '/api/purchase/verify', { path: 'purchase' })).json.premium, true);
    const yOther = as((await postJson('/api/auth/key', { id: y.id, key: y.key })).json.accessToken as string);
    assert.equal((await yOther('POST', '/api/auth/join', { token: (await proveWith(yOther, xMail)).token, requestId: randomUUID(), key: y.key })).status, 200);
    assert.deepEqual(await buyerOf(`${run}-7`), { user_id: x.userId, bought_by: null });

    // « Reprendre mon Premium » (case 44): the attached account that bought it takes it back.
    const aCall = as(t.accessToken);
    const holder = await newInvisible();
    stub = await rcSet({});
    await rcSet({ customers: { [t.userId]: stub.customers[t.userId].filter((i: Json) => i.rcId !== `${run}-3`), [holder.id]: [life(`${run}-3`, `${run}-L3`, { originalCustomerId: t.userId })] } });
    assert.equal((await as(holder.json.accessToken)('POST', '/api/purchase/verify', { path: 'restore' })).json.premium, true);
    assert.equal((await buyerOf(`${run}-3`)).user_id, holder.id);
    assert.equal((await as(holder.json.accessToken)('POST', '/api/purchase/take-back-premium')).status, 403, 'only the account that bought it');
    // The holder has another purchase in the app: moving them all would take it too — the phrase instead.
    await rcSet({ customers: { [holder.id]: [life(`${run}-3`, `${run}-L3`, { originalCustomerId: t.userId }), life(`${run}-6`, `${run}-L6`)] } });
    let back = await aCall('POST', '/api/purchase/take-back-premium');
    assert.deepEqual([back.status, back.json], [200, { ok: false, code: 'fallback', store: 'apple' }]);
    await rcSet({ mode: 'down' });
    back = await aCall('POST', '/api/purchase/take-back-premium');
    assert.deepEqual(back.json, { ok: false, code: 'fallback', store: 'apple' }, 'RevenueCat silent: the phrase');
    // The holder also has a purchase in the other store's app: only this store's app moves (the key reads the apps).
    await rcSet({ mode: 'up', customers: { [holder.id]: [life(`${run}-3`, `${run}-L3`, { originalCustomerId: t.userId }), life(`${run}-9`, `${run}-L9`, { store: 'play_store' })] } });
    const [{ takenBefore }] = await sql`select coalesce(sum(count), 0)::int as "takenBefore" from sync_stats where kind = 'account.taken_back'`;
    // RevenueCat answers the transfer but moves nothing: no « Premium repris. », nothing counted (review of 8249de3, minor 1).
    await rcSet({ transfersIgnored: true });
    back = await aCall('POST', '/api/purchase/take-back-premium');
    assert.deepEqual(back.json, { ok: false, code: 'fallback', store: 'apple' }, 'a transfer that moved nothing');
    assert.equal((await buyerOf(`${run}-3`)).user_id, holder.id);
    await rcSet({ transfersIgnored: false });
    back = await aCall('POST', '/api/purchase/take-back-premium');
    assert.deepEqual([back.status, back.json], [200, { ok: true, premium: true }]);
    assert.equal((await buyerOf(`${run}-3`)).user_id, t.userId, 'back on the account that bought it');
    stub = await rcSet({});
    const moved = stub.calls.filter((c: Json) => c.op === 'transfer' && c.from === holder.id && c.to === t.userId);
    assert.deepEqual(moved.map((c: Json) => c.appIds), [['appstub_apple'], ['appstub_apple']], 'restricted to the App Store app (the ignored attempt, then this one)');
    assert.deepEqual(stub.customers[holder.id].map((i: Json) => i.rcId), [`${run}-9`], 'its own Play purchase stays');
    const [{ takenAfter }] = await sql`select coalesce(sum(count), 0)::int as "takenAfter" from sync_stats where kind = 'account.taken_back'`;
    assert.equal(takenAfter, takenBefore + 1);

    // Case 35: a restore that finds nothing, on an attached account whose purchase went elsewhere, offers it back.
    await rcSet({ customers: { [t.userId]: stub.customers[t.userId].filter((i: Json) => i.rcId !== `${run}-3` && i.rcId !== `${run}-4`), [holder.id]: [life(`${run}-3`, `${run}-L3`, { originalCustomerId: t.userId })] } });
    await as(holder.json.accessToken)('POST', '/api/purchase/verify', { path: 'restore' });
    const restored = (await aCall('POST', '/api/purchase/verify', { path: 'restore' })).json;
    assert.deepEqual([restored.found, restored.takeBack], [[], { store: 'apple' }]);

    // A restore racing the TRANSFER webhook: the webhook moved it first, the restore still says
    // where it was — on an attached account (case 34; review of lot 4, minor 4).
    const racer = await newInvisible();
    stub = await rcSet({});
    await rcSet({ customers: { [holder.id]: [], [racer.id]: [life(`${run}-3`, `${run}-L3`, { originalCustomerId: t.userId })] } });
    assert.equal((await as(holder.json.accessToken)('POST', '/api/purchase/verify', { path: 'arrival' })).status, 200);
    await rcSet({ customers: { [racer.id]: [], [t.userId]: [life(`${run}-3`, `${run}-L3`)] } });
    await aCall('POST', '/api/purchase/verify', { path: 'restore' });
    await rcSet({ customers: { [t.userId]: [], [racer.id]: [life(`${run}-3`, `${run}-L3`, { originalCustomerId: t.userId })] } });
    assert.equal(await webhook({ type: 'TRANSFER', id: `${run}-race`, event_timestamp_ms: Date.now(), environment: 'PRODUCTION', transferred_from: [t.userId], transferred_to: [racer.id] }), 200);
    assert.equal((await buyerOf(`${run}-3`)).user_id, racer.id, 'the webhook moved it first');
    const raced = (await as(racer.json.accessToken)('POST', '/api/purchase/verify', { path: 'restore' })).json;
    assert.deepEqual(raced.found.map((f: Json) => f.cameFrom), ['attached']);
    await sql`delete from users where id = ${racer.id}`;

    // A deletion asked for forgets the RevenueCat customer; an account absorbed is never forgotten there.
    assert.equal((await as(holder.json.accessToken)('DELETE', '/api/auth/account')).status, 200);
    stub = await rcSet({});
    assert.ok(stub.calls.some((c: Json) => c.op === 'delete' && c.id === holder.id), 'the deleted account\'s RevenueCat customer is deleted');
    assert.ok(!stub.calls.some((c: Json) => c.op === 'delete' && (c.id === j.id || c.id === k.id)), 'not an absorbed one');

    await sql`delete from users where id in ${sql([v.id, w.id, t.userId, u.userId, x.userId])}`;
    await rcSet({ reset: true });
  }

  // --- taking trackers back by the purchase (chantier 9, lot 4, task 6, cases 37 to 41)
  if (webhookSecret && sql) {
    const rcSet = async (change: Record<string, unknown>) => {
      const res = await fetch(`${BASE}/api/test/revenuecat`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(change) });
      assert.equal(res.status, 200, 'the server runs with the RevenueCat stub (REVENUECAT_STUB=on)');
    };
    const as = (token: string) => async (method: string, path: string, body?: unknown) => {
      const res = await fetch(`${BASE}${path}`, { method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Forwarded-For': someNet() }, body: body === undefined ? undefined : JSON.stringify(body) });
      return { status: res.status, json: await res.json().catch(() => null) as Json };
    };
    const addTrackerTo = async (userId: string, title: string, days: [number, string][]) => {
      const [{ rev }] = await sql`update users set rev = rev + 1 where id = ${userId} returning rev`;
      const [page] = await sql`insert into pages (user_id, title, position, rev, edit_rev, content_rev) values (${userId}, ${title}, ${rev}, ${rev}, ${rev}, ${rev}) returning id`;
      await sql`insert into legends (page_id, color, label, position, rev, edit_rev) values (${page.id}, '#AAAAAA', 'Oui', 0, ${rev}, ${rev})`;
      for (const [day, color] of days) await sql`insert into cells (page_id, year, month, day, color, rev, edit_rev) values (${page.id}, 2026, 1, ${day}, ${color}, ${rev}, ${rev})`;
      return page.id as string;
    };
    const seenBy = async (c: ReturnType<typeof as>) => {
      await c('PATCH', '/api/auth/settings', { theme: 'defaultTheme' });
      return (await c('GET', '/api/sync?since=0')).json.rev as number;
    };
    const run = `tb-${Date.now()}`;
    const life = (rcId: string, more: Record<string, unknown> = {}) => ({ rcId, kind: 'purchase', store: 'app_store', storeIds: [`${rcId}-L`], product: 'premium_lifetime', ...more });
    await rcSet({ reset: true });

    // A phone without an account bought Premium and has trackers; a new phone restores the purchase (case 33).
    const o = await newInvisible();
    const oCall = as(o.json.accessToken);
    await addTrackerTo(o.id, 'Sport', [[1, '#AAAAAA'], [2, '#AAAAAA']]);
    await addTrackerTo(o.id, 'Lecture', [[3, '#AAAAAA']]);
    await addTrackerTo(o.id, 'Humeur', [[4, '#AAAAAA']]);
    await rcSet({ customers: { [o.id]: [life(`${run}-1`)] } });
    assert.equal((await oCall('POST', '/api/purchase/verify', { path: 'purchase' })).json.premium, true);
    const oSeen = await seenBy(oCall);
    const n = await newInvisible();
    const nCall = as(n.json.accessToken);
    await addTrackerTo(n.id, 'Sport', [[1, '#AAAAAA'], [2, '#AAAAAA']]); // identical: not proposed
    await addTrackerTo(n.id, 'Humeur', [[9, '#AAAAAA']]); // same name, not the same tracker: proposed, and said
    const nOther = as((await postJson('/api/auth/key', { id: n.id, key: n.key })).json.accessToken as string);
    const nSeen = await seenBy(nOther);
    await rcSet({ customers: { [o.id]: [], [n.id]: [life(`${run}-1`, { originalCustomerId: o.id })] } });
    let v = (await nCall('POST', '/api/purchase/verify', { path: 'restore' })).json;
    assert.deepEqual(v.offer, { trackers: 2, points: 2, sameName: 1, deadline: null, declined: false }, 'Lecture and the other Humeur');
    assert.deepEqual((await nCall('GET', '/api/purchase/offer')).json, { available: { trackers: 2, points: 2, sameName: 1, deadline: null, declined: false }, movedToAccount: false });

    // « Non, Premium seulement » (case 39): nothing copied, the offer stays.
    assert.equal((await nCall('POST', '/api/purchase/offer/decline')).status, 200);
    assert.equal((await nCall('GET', '/api/purchase/offer')).json.available.declined, true);

    // Chantier 5: a tracker's settings come with it.
    await sql`update pages set cadence = 'occasional', scale = true, reminder = 'none', template = 'reading', template_form = 'old', estimate = true,
      health_consent_at = '2026-12-02T08:15:00Z' where user_id = ${o.id} and title = 'Lecture'`;
    await sql`update legends set in_scale = false, nothing = true, template_slot = 3 where page_id = (select id from pages where user_id = ${o.id} and title = 'Lecture')`;

    // « Reprendre mes trackers » (case 38): a copy after the account's own, once; both sides told once (case 40).
    const requestId = randomUUID();
    let taken = await nCall('POST', '/api/purchase/take-back', { requestId });
    assert.deepEqual([taken.status, taken.json.taken], [200, 2], JSON.stringify(taken.json));
    const nTitles = (await sql`select title, id from pages where user_id = ${n.id} order by position`).map((r) => r.title);
    assert.deepEqual(nTitles, ['Sport', 'Humeur', 'Lecture', 'Humeur'], 'after the account\'s own');
    assert.equal((await sql`select count(*)::int as n from pages where user_id = ${o.id}`)[0].n, 3, 'the origin keeps its own, unchanged');
    const [copy] = await sql`select p.id, count(c.*)::int as points from pages p join cells c on c.page_id = p.id where p.user_id = ${n.id} and p.title = 'Lecture' group by p.id`;
    assert.equal(copy.points, 1, 'with its points');
    const [kept] = await sql`select cadence, scale, reminder, template, template_form, estimate from pages where id = ${copy.id}`;
    assert.deepEqual({ ...kept }, { cadence: 'occasional', scale: true, reminder: 'none', template: 'reading', template_form: 'old', estimate: true }, 'and its settings (chantier 5)');
    assert.equal(new Date((await sql`select health_consent_at from pages where id = ${copy.id}`)[0].health_consent_at).toISOString(), '2026-12-02T08:15:00.000Z', 'and a consent (open points)');
    const keptLegends = await sql`select in_scale, nothing, template_slot from legends where page_id = ${copy.id}`;
    assert.ok(keptLegends.length > 0 && keptLegends.every((l) => !l.in_scale && l.nothing && l.template_slot === 3), 'and its legends\' settings');
    assert.equal((await sql`select 1 from pages where id = ${copy.id} and user_id = ${o.id}`).length, 0, 'a copy, under new ids');
    taken = await nCall('POST', '/api/purchase/take-back', { requestId });
    assert.deepEqual([taken.status, taken.json.taken], [200, 2], 'the same request again: the same answer');
    assert.equal((await sql`select count(*)::int as n from pages where user_id = ${n.id}`)[0].n, 4, 'and no second copy');
    assert.deepEqual((await nOther('GET', `/api/sync?since=${nSeen}`)).json.notices, [{ kind: 'trackers_added', count: 2 }], 'the account\'s other phone, once');
    assert.deepEqual((await oCall('GET', `/api/sync?since=${oSeen}`)).json.notices.map((x: Json) => [x.kind, x.data]), [
      ['premium_moved', { to: 'invisible', store: 'apple', canTakeBack: false }],
      ['purchase_taken', { store: 'apple' }],
    ], 'the origin phone: its Premium went, and a copy of its trackers was taken (case 40)');

    // Nothing left to take; the origin phone goes on, and the offer comes back with what is new.
    assert.equal((await nCall('GET', '/api/purchase/offer')).json.available, null);
    await addTrackerTo(o.id, 'Nouveau', [[5, '#AAAAAA']]);
    assert.equal((await nCall('GET', '/api/purchase/offer')).json.available.trackers, 1);

    // The purchase ends: the offer stays, dated by the origin's erasure (case 39, 47).
    await sql`update users set last_seen_at = '2026-10-01T00:00:00Z' where id = ${o.id}`;
    assert.equal(await webhook({ app_user_id: n.id, environment: 'PRODUCTION', store: 'APP_STORE', product_id: 'premium_lifetime', event_timestamp_ms: Date.parse('2026-11-30T00:00:00Z'), type: 'CANCELLATION', id: `${run}-refund`, cancel_reason: 'CUSTOMER_SUPPORT', original_transaction_id: `${run}-1-L`, transaction_id: `${run}-1-L`, expiration_at_ms: Date.parse('2026-11-30T00:00:00Z') }), 200);
    assert.equal((await nCall('GET', '/api/purchase/offer')).json.available.deadline, '2027-11-30T00:00:00.000Z');

    // A purchase shared by Family Sharing never offers anything.
    const o2 = await newInvisible();
    await addTrackerTo(o2.id, 'Famille', [[1, '#AAAAAA']]);
    await rcSet({ customers: { [o2.id]: [life(`${run}-2`, { ownership: 'family_shared' })] } });
    await as(o2.json.accessToken)('POST', '/api/purchase/verify', { path: 'purchase' });
    const n2 = await newInvisible();
    await rcSet({ customers: { [o2.id]: [], [n2.id]: [life(`${run}-2`, { ownership: 'family_shared', originalCustomerId: o2.id })] } });
    v = (await as(n2.json.accessToken)('POST', '/api/purchase/verify', { path: 'restore' })).json;
    assert.deepEqual([v.premium, v.offer], [true, null]);

    // The offer follows a join of the account that has it.
    const tMail = `smoke-${run}-t@example.com`;
    const t = await codeSignIn(tMail);
    await knownCode(tMail, '123456');
    const proof = (await nCall('POST', '/api/auth/identity/prove', { email: tMail, code: '123456', requestId: randomUUID() })).json;
    assert.equal((await nCall('POST', '/api/auth/join', { token: proof.token, requestId: randomUUID(), key: n.key })).status, 200);
    const tCall = as(t.accessToken);
    assert.equal((await tCall('GET', '/api/purchase/offer')).json.available.trackers, 1, 'the line stays after joining (case 39)');

    // The origin gets an identity: its trackers open only through it now, said once (case 39).
    await knownCode(`smoke-${run}-o@example.com`, '123456');
    const oProof = (await oCall('POST', '/api/auth/identity/prove', { email: `smoke-${run}-o@example.com`, code: '123456', requestId: randomUUID() })).json;
    assert.equal((await oCall('POST', '/api/auth/attach', { token: oProof.token })).status, 200);
    assert.deepEqual((await tCall('GET', '/api/purchase/offer')).json, { available: null, movedToAccount: true });
    assert.deepEqual((await tCall('POST', '/api/purchase/take-back', { requestId: randomUUID() })).json.taken, 0, 'nothing of it any more');
    assert.equal((await tCall('POST', '/api/purchase/offer/moved/seen')).status, 200);
    assert.deepEqual((await tCall('GET', '/api/purchase/offer')).json, { available: null, movedToAccount: false });

    // An origin deleted takes its offer with it.
    const o3 = await newInvisible();
    await addTrackerTo(o3.id, 'Trois', [[1, '#AAAAAA']]);
    await rcSet({ customers: { [o3.id]: [life(`${run}-3`)] } });
    await as(o3.json.accessToken)('POST', '/api/purchase/verify', { path: 'purchase' });
    await rcSet({ customers: { [o3.id]: [], [t.userId]: [life(`${run}-3`, { originalCustomerId: o3.id })] } });
    assert.equal((await tCall('POST', '/api/purchase/verify', { path: 'restore' })).json.offer.trackers, 1);
    assert.equal((await as(o3.json.accessToken)('DELETE', '/api/auth/account')).status, 200);
    assert.equal((await tCall('GET', '/api/purchase/offer')).json.available, null);
    assert.equal((await sql`select count(*)::int as n from purchase_offers where origin_user_id = ${o3.id}`)[0].n, 0);

    await sql`delete from users where id in ${sql([o.id, o2.id, n2.id, t.userId])}`;
    await rcSet({ reset: true });
  }

  // --- who holds which purchase: the reconciliation (chantier 9, lot 4) ------
  // Run here, in the suite's process, against a RevenueCat stub of its own
  // and the server's database: what it writes is what the server would.
  if (sql) {
    const { startRevenueCat, rcStub } = await import('../src/lib/revenuecat.js');
    const { reconcile } = await import('../src/lib/purchases.js');
    startRevenueCat({ key: '', projectId: 'projsmoke', stub: true, nodeEnv: 'test' });
    const stub = rcStub()!;
    const run = `rec-${Date.now()}`;
    const rowOf = async (rcId: string) => (await sql`select * from subscriptions where rc_id = ${rcId}`)[0];
    const carriersOf = async (original: string) => (await sql`select user_id, subscription_id, rc_id from purchase_carriers where original_transaction_id = ${original} order by since`);
    const isPremium = async (id: string) => (await sql`select 1 from subscriptions where user_id = ${id} and active and (expires_at is null or expires_at > now())`).length > 0;
    const year = Date.now() + 365 * 24 * 60 * 60 * 1000;

    // A lifetime bought on an invisible account that the webhook never told us of.
    const a = await newInvisible();
    stub.apply({ customers: { [a.id]: [{ rcId: `${run}-life`, kind: 'purchase', store: 'app_store', storeIds: [`${run}-L1`], product: 'premium_lifetime' }] } });
    let rec = await reconcile(a.id, { path: 'purchase', sessionId: randomUUID() });
    assert.deepEqual([rec.checked, rec.premium], [true, true], 'a purchase RevenueCat gives the account arrives on it');
    assert.deepEqual(rec.found.map((f) => [f.cameFrom, f.alreadyOwned]), [['none', false]]);
    let life = await rowOf(`${run}-life`);
    assert.deepEqual([life.user_id, life.original_transaction_id, life.latest_transaction_id, life.bought_by, life.expires_at], [a.id, `${run}-L1`, `${run}-L1`, a.id, null]);
    assert.ok(life.bought_session_id, 'the session that reported the purchase is kept (case 44)');
    assert.deepEqual((await carriersOf(`${run}-L1`)).map((c) => c.user_id), [a.id], 'an invisible account that carries it is remembered');
    rec = await reconcile(a.id, { path: 'restore' });
    assert.equal((await rowOf(`${run}-life`)).updated_at.getTime(), life.updated_at.getTime(), 'in step: nothing is written again');
    // The purchase script's last check lists rows changed with no event kept: a row the
    // reconciliation wrote is not one of those (review of lot 4, minor 7).
    const script = readFileSync(new URL('./prod-purchases.sql', import.meta.url), 'utf8');
    const lastCheck = script.slice(script.lastIndexOf('SELECT s.original_transaction_id AS transaction'));
    const listed = (await sql.unsafe(lastCheck.replace(/;\s*$/, ''))).map((r) => r.transaction);
    assert.ok(!listed.includes(`${run}-L1`), 'a purchase the reconciliation created is no missing webhook event');
    assert.deepEqual(rec.found.map((f) => f.cameFrom), ['here']);

    // Restored on another phone without an account: it moves there (case 45), both carried it.
    const b = await newInvisible();
    stub.apply({ customers: { [a.id]: [], [b.id]: [{ rcId: `${run}-life`, kind: 'purchase', store: 'app_store', storeIds: [`${run}-L1`], product: 'premium_lifetime', originalCustomerId: a.id }] } });
    rec = await reconcile(b.id, { path: 'restore' });
    assert.deepEqual(rec.found.map((f) => [f.cameFrom, f.alreadyOwned]), [['invisible', true]]);
    assert.deepEqual([(await rowOf(`${run}-life`)).user_id, await isPremium(a.id), await isPremium(b.id)], [b.id, false, true]);
    assert.deepEqual(rec.transitions.map((t) => [t.userId, t.before, t.after]).sort(), [[a.id, true, false], [b.id, false, true]].sort());
    assert.deepEqual((await carriersOf(`${run}-L1`)).map((c) => c.user_id), [a.id, b.id]);

    // RevenueCat down: nothing changes, and it says it did not check.
    stub.apply({ mode: 'down' });
    rec = await reconcile(b.id, { path: 'restore' });
    assert.deepEqual([rec.checked, await isPremium(b.id)], [false, true], 'no answer: nothing is taken away');
    stub.apply({ mode: 'up' });

    // A row RevenueCat cannot find anywhere (an empty search) is kept: never ended on an absence.
    const c = await newInvisible();
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, expires_at, active)
      values (${c.id}, 'apple', 'premium_yearly', ${`${run}-lost`}, ${new Date(year)}, true)`;
    stub.apply({ customers: { [c.id]: [] } });
    rec = await reconcile(c.id, { path: 'restore' });
    assert.deepEqual([rec.checked, rec.premium], [true, true], 'an empty search changes nothing');
    // …nor when RevenueCat names a holder that is not ours (a device not logged in).
    stub.apply({ customers: { '$RCAnonymousID:smoke': [{ rcId: `${run}-anon`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-lost`], product: 'premium_yearly', endsAt: year }] } });
    rec = await reconcile(c.id, { path: 'restore' });
    assert.deepEqual([rec.premium, (await sql`select rc_id from subscriptions where original_transaction_id = ${`${run}-lost`}`)[0].rc_id], [true, `${run}-anon`], 'kept, and its RevenueCat id learnt');
    // …nor when the holder is an account absorbed into this one.
    const absorbed = randomUUID();
    await sql`insert into deleted_accounts (user_id, reason, merged_into) values (${absorbed}, 'joined', ${c.id})`;
    stub.apply({ remove: ['$RCAnonymousID:smoke'], customers: { [absorbed]: [{ rcId: `${run}-anon`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-lost`], product: 'premium_yearly', endsAt: year }] } });
    rec = await reconcile(c.id, { path: 'restore' });
    assert.deepEqual([rec.premium, (await rowOf(`${run}-anon`)).user_id], [true, c.id], 'the trace of the join explains it');
    await sql`delete from deleted_accounts where user_id = ${absorbed}`;

    // The Apple reviewer buys in the sandbox against production: never turned off for that.
    stub.apply({ customers: { [absorbed]: [], [c.id]: [{ rcId: `${run}-anon`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-lost`], product: 'premium_yearly', endsAt: year, environment: 'sandbox' }] } });
    rec = await reconcile(c.id, { path: 'restore' });
    assert.deepEqual([rec.premium, rec.found.map((f) => f.cameFrom)], [true, ['here']], 'a sandbox purchase counts');

    // A renewed subscription restored on another account is still one row (found by its first transaction).
    const d = await newInvisible();
    const e = await newInvisible();
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, latest_transaction_id, expires_at, active)
      values (${d.id}, 'apple', 'premium_monthly', ${`${run}-R1`}, ${`${run}-R1`}, ${new Date(year)}, true)`;
    stub.apply({ customers: { [d.id]: [], [e.id]: [{ rcId: `${run}-renewed`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-R1`, `${run}-R2`, `${run}-R3`], product: 'premium_monthly', endsAt: year, originalCustomerId: d.id }] } });
    rec = await reconcile(e.id, { path: 'restore' });
    const renewed = await sql`select user_id, rc_id, latest_transaction_id from subscriptions where original_transaction_id like ${`${run}-R%`}`;
    assert.deepEqual(renewed.map((r) => [r.user_id, r.rc_id, r.latest_transaction_id]), [[e.id, `${run}-renewed`, `${run}-R3`]], 'one row, moved, learnt');
    assert.deepEqual(rec.found.map((f) => f.cameFrom), ['invisible']);

    // A lifetime refunded: RevenueCat finds it, it gives no access: ended, and said.
    stub.apply({ customers: { [b.id]: [{ rcId: `${run}-life`, kind: 'purchase', store: 'app_store', storeIds: [`${run}-L1`], product: 'premium_lifetime', refunded: true }] } });
    rec = await reconcile(b.id, { path: 'restore' });
    life = await rowOf(`${run}-life`);
    assert.deepEqual([rec.premium, rec.ended, life.active, life.ended_at !== null], [false, [{ rcId: `${run}-life`, refunded: true }], false, true]);

    // The memory of an invisible carrier outlives the row of the account that holds the purchase now.
    stub.apply({ customers: { [b.id]: [{ rcId: `${run}-life`, kind: 'purchase', store: 'app_store', storeIds: [`${run}-L1`], product: 'premium_lifetime' }] } });
    await reconcile(b.id, { path: 'restore' });
    const holderMail = `smoke-${run}@example.com`;
    const holder = await codeSignIn(holderMail);
    stub.apply({ customers: { [b.id]: [], [holder.userId]: [{ rcId: `${run}-life`, kind: 'purchase', store: 'app_store', storeIds: [`${run}-L1`], product: 'premium_lifetime', originalCustomerId: a.id }] } });
    rec = await reconcile(holder.userId, { path: 'restore' });
    assert.deepEqual(rec.found.map((f) => f.cameFrom), ['invisible']);
    assert.deepEqual((await carriersOf(`${run}-L1`)).map((c) => c.user_id), [a.id, b.id], 'an attached account is no carrier');
    const holderGone = await fetch(`${BASE}/api/auth/account`, { method: 'DELETE', headers: { Authorization: `Bearer ${holder.accessToken}` } });
    assert.equal(holderGone.status, 200);
    assert.equal(await rowOf(`${run}-life`), undefined, 'the row went with the account that held it');
    assert.deepEqual((await carriersOf(`${run}-L1`)).map((c) => [c.user_id, c.subscription_id, c.rc_id]), [[a.id, null, `${run}-life`], [b.id, null, `${run}-life`]], 'its carriers stay');
    stub.apply({ customers: { [holder.userId]: [], [a.id]: [{ rcId: `${run}-life`, kind: 'purchase', store: 'app_store', storeIds: [`${run}-L1`], product: 'premium_lifetime' }] } });
    rec = await reconcile(a.id, { path: 'restore' });
    life = await rowOf(`${run}-life`);
    assert.deepEqual((await carriersOf(`${run}-L1`)).map((c) => c.subscription_id), [life.id, life.id], 'linked again when the purchase comes back');

    // Two rows found for one purchase are made one; the carriers and the buyer follow.
    const g = await newInvisible();
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, latest_transaction_id, expires_at, active, rc_id)
      values (${g.id}, 'apple', 'premium_yearly', ${`${run}-S2`}, ${`${run}-S2`}, ${new Date(year)}, true, ${`${run}-twin`})`;
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, latest_transaction_id, expires_at, active, bought_by)
      values (${g.id}, 'apple', 'premium_yearly', ${`${run}-S1`}, ${`${run}-S1`}, ${new Date(year)}, true, ${g.id})`;
    await sql`insert into purchase_carriers (user_id, original_transaction_id, subscription_id, rc_id)
      select ${g.id}, original_transaction_id, id, rc_id from subscriptions where original_transaction_id = ${`${run}-S2`}`;
    stub.apply({ customers: { [g.id]: [{ rcId: `${run}-twin`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-S1`, `${run}-S2`], product: 'premium_yearly', endsAt: year }] } });
    await reconcile(g.id, { path: 'restore' });
    const twins = await sql`select id, original_transaction_id, bought_by from subscriptions where original_transaction_id like ${`${run}-S%`}`;
    assert.deepEqual(twins.map((t) => [t.original_transaction_id, t.bought_by]), [[`${run}-S1`, g.id]], 'the row of the true first transaction stays');
    assert.deepEqual((await sql`select subscription_id from purchase_carriers where user_id = ${g.id}`).map((c) => c.subscription_id), [twins[0].id]);

    // …and when the row that goes is the one updated last, its state and its buyer are what stay.
    const h = await newInvisible();
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, latest_transaction_id, expires_at, active, updated_at)
      values (${h.id}, 'apple', 'premium_yearly', ${`${run}-H1`}, ${`${run}-H3`}, ${new Date(Date.now() - 1000)}, false, now() - interval '1 day')`;
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, latest_transaction_id, expires_at, active, rc_id, bought_by)
      values (${h.id}, 'apple', 'premium_yearly', ${`${run}-H2`}, ${`${run}-H2`}, ${new Date(year)}, true, ${`${run}-h`}, ${h.id})`;
    stub.apply({ customers: { [h.id]: [], '$RCAnonymousID:smoke-h': [{ rcId: `${run}-h`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-H1`, `${run}-H2`, `${run}-H3`], product: 'premium_yearly', endsAt: year }] } });
    rec = await reconcile(h.id, { path: 'restore' });
    const merged = await sql`select original_transaction_id, active, expires_at, bought_by, rc_id from subscriptions where original_transaction_id like ${`${run}-H%`}`;
    assert.deepEqual(merged.map((m) => [m.original_transaction_id, m.active, m.expires_at.getTime(), m.bought_by, m.rc_id]), [[`${run}-H1`, true, year, h.id, `${run}-h`]]);
    assert.equal(rec.premium, true);

    // Two reconciliations of one account at once (a restore and the arrival
    // the SDK announces): one writes, the other finds the rows changed, takes
    // one more pass, and both answer; still one row, on the account.
    const k = await newInvisible();
    const l = await newInvisible();
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, latest_transaction_id, expires_at, active)
      values (${l.id}, 'apple', 'premium_yearly', ${`${run}-K1`}, ${`${run}-K1`}, ${new Date(year)}, true)`;
    stub.apply({ customers: { [l.id]: [], [k.id]: [
      { rcId: `${run}-k`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-K1`, `${run}-K1b`], product: 'premium_yearly', endsAt: year },
      { rcId: `${run}-k2`, kind: 'purchase', store: 'app_store', storeIds: [`${run}-K2`], product: 'premium_lifetime' },
    ] } });
    stub.apply({ delayMs: 150 });
    const both = await Promise.all([reconcile(k.id, { path: 'restore' }), reconcile(k.id, { path: 'arrival' })]);
    stub.apply({ delayMs: 0 });
    assert.deepEqual(both.map((x) => [x.checked, x.premium]), [[true, true], [true, true]]);
    const kRows = await sql`select user_id from subscriptions where original_transaction_id in ${sql([`${run}-K1`, `${run}-K2`])}`;
    assert.deepEqual(kRows.map((x) => x.user_id), [k.id, k.id]);

    // A subscription that lapsed weeks ago is said to have ended then, not today (review of lot 4, minor 5).
    const lapsedAt = Date.now() - 21 * 24 * 60 * 60 * 1000;
    const en = await newInvisible();
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, latest_transaction_id, expires_at, active, rc_id)
      values (${en.id}, 'apple', 'premium_monthly', ${`${run}-EN`}, ${`${run}-EN`}, ${new Date(year)}, true, ${`${run}-en`})`;
    stub.apply({ customers: { [en.id]: [{ rcId: `${run}-en`, kind: 'subscription', store: 'app_store', storeIds: [`${run}-EN`], product: 'premium_monthly', endsAt: lapsedAt, givesAccess: false }] } });
    await reconcile(en.id, { path: 'restore' });
    const [lapsed] = await sql`select active, ended_at from subscriptions where rc_id = ${`${run}-en`}`;
    assert.deepEqual([lapsed.active, lapsed.ended_at.getTime()], [false, lapsedAt]);
    const [endNotice] = await sql`select data from account_notices where user_id = ${en.id} and kind = 'premium_ended'`;
    assert.equal(endNotice.data.at, new Date(lapsedAt).toISOString());

    // The suite's accounts go; RevenueCat's stub forgets them.
    await sql`delete from users where id in ${sql([a.id, b.id, c.id, d.id, e.id, g.id, h.id, k.id, l.id, en.id])}`;
    stub.apply({ reset: true });
  }

  // --- automatic erasures of invisible accounts (chantier 9, lot 4, task 7, cases 61, 62)
  if (sql) {
    const { startRevenueCat, rcStub } = await import('../src/lib/revenuecat.js');
    const { eraseInvisibleAccounts } = await import('../src/lib/retention.js');
    startRevenueCat({ key: '', projectId: 'projsmoke', stub: true, nodeEnv: 'test' });
    const stub = rcStub()!;
    const run = `er-${Date.now()}`;
    const ago = (days: number) => new Date(Date.now() - days * 24 * 60 * 60 * 1000);
    const months = (n: number) => { const d = new Date(); d.setUTCMonth(d.getUTCMonth() - n); return d; };
    const exists = async (id: string) => (await sql`select 1 from users where id = ${id}`).length === 1;
    const withPoint = async (id: string) => {
      const [page] = await sql`insert into pages (user_id, title) values (${id}, 'Ancien') returning id`;
      await sql`insert into cells (page_id, year, month, day, color) values (${page.id}, 2025, 1, 1, '#AAAAAA')`;
    };
    const lastSeen = (id: string, at: Date) => sql`update users set last_seen_at = ${at} where id = ${id}`;
    const counted = async (kind: string) => (await sql`select coalesce(sum(count), 0)::int as n from sync_stats where kind = ${kind}`)[0].n as number;
    const before12 = await counted('account.purged.12m');
    const before30 = await counted('account.purged.30d');

    const old = await newInvisible(); await withPoint(old.id); await lastSeen(old.id, months(13));
    const recent = await newInvisible(); await withPoint(recent.id); await lastSeen(recent.id, months(11));
    const empty = await newInvisible(); await lastSeen(empty.id, ago(31));
    const emptyRecent = await newInvisible(); await lastSeen(emptyRecent.id, ago(29));
    const attached = await codeSignIn(`smoke-${run}@example.com`);
    await lastSeen(attached.userId, months(30));
    // A carrier whose purchase runs elsewhere: the one who pays is never erased.
    const payer = await newInvisible(); await withPoint(payer.id); await lastSeen(payer.id, months(30));
    const holder = await newInvisible();
    const [running] = await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, active) values (${holder.id}, 'apple', 'premium_lifetime', ${`${run}-run`}, true) returning id`;
    await sql`insert into purchase_carriers (user_id, original_transaction_id, subscription_id) values (${payer.id}, ${`${run}-run`}, ${running.id})`;
    // Carriers of a purchase that ended 11 and 13 months ago.
    const endedRecently = await newInvisible(); await withPoint(endedRecently.id); await lastSeen(endedRecently.id, months(30));
    const endedLongAgo = await newInvisible(); await withPoint(endedLongAgo.id); await lastSeen(endedLongAgo.id, months(30));
    for (const [carrier, at, tx] of [[endedRecently.id, months(11), `${run}-e11`], [endedLongAgo.id, months(13), `${run}-e13`]] as const) {
      const [row] = await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, active, ended_at) values (${holder.id}, 'apple', 'premium_yearly', ${tx}, false, ${at}) returning id`;
      await sql`insert into purchase_carriers (user_id, original_transaction_id, subscription_id) values (${carrier}, ${tx}, ${row.id})`;
    }
    // An offer of the old account's trackers goes with it, and so does it as the buyer of a purchase held elsewhere.
    await sql`insert into purchase_offers (user_id, origin_user_id) values (${holder.id}, ${old.id})`;
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, active, ended_at, bought_by)
      values (${holder.id}, 'apple', 'premium_yearly', ${`${run}-ob`}, false, ${months(20)}, ${old.id})`;
    stub.apply({ reset: true });
    await eraseInvisibleAccounts(new Date());
    assert.deepEqual(
      await Promise.all([old, recent, empty, emptyRecent, payer, endedRecently, endedLongAgo].map((a) => exists(a.id))),
      [false, true, false, true, true, true, false],
    );
    assert.equal(await exists(attached.userId), true, 'an attached account is never chosen');
    assert.deepEqual((await sql`select reason from deleted_accounts where user_id = ${old.id}`).map((r) => r.reason), ['purged']);
    // Other accounts of this database may have come due too: at least these.
    assert.ok(await counted('account.purged.12m') >= before12 + 2, 'counted, 12 months');
    assert.ok(await counted('account.purged.30d') >= before30 + 1, 'counted, 30 days without a point');

    // Carriers whose purchase's row went with the account that held it: RevenueCat is asked.
    const goneRunning = await newInvisible(); await withPoint(goneRunning.id); await lastSeen(goneRunning.id, months(30));
    const goneUnknown = await newInvisible(); await withPoint(goneUnknown.id); await lastSeen(goneUnknown.id, months(30));
    await sql`insert into purchase_carriers (user_id, original_transaction_id, subscription_id, rc_id) values (${goneRunning.id}, ${`${run}-gr`}, null, ${`${run}-gr`}), (${goneUnknown.id}, ${`${run}-gu`}, null, ${`${run}-gu`})`;
    stub.apply({ customers: { '$RCAnonymousID:er': [{ rcId: `${run}-gr`, kind: 'purchase', store: 'app_store', storeIds: [`${run}-gr`], product: 'premium_lifetime' }] } });
    stub.apply({ mode: 'down' });
    await eraseInvisibleAccounts(new Date());
    assert.deepEqual([await exists(goneRunning.id), await exists(goneUnknown.id)], [true, true], 'RevenueCat silent: kept for this pass');
    stub.apply({ mode: 'up' });
    await eraseInvisibleAccounts(new Date());
    assert.deepEqual([await exists(goneRunning.id), await exists(goneUnknown.id)], [true, false], 'running elsewhere: kept; unknown to RevenueCat: erased');
    assert.equal((await sql`select count(*)::int as n from purchase_offers where origin_user_id = ${old.id}`)[0].n, 0, 'its offer went with it');
    assert.equal((await sql`select bought_by from subscriptions where original_transaction_id = ${`${run}-ob`}`)[0].bought_by, null, 'no buyer any more');
    assert.ok(stub.state().calls.some((c) => c.op === 'delete' && c.id === old.id), 'its RevenueCat customer is forgotten');

    // Over several batches: every due account is reached, each candidate looked at once (review of lot 4, I1).
    const due = await Promise.all([1, 2, 3].map(async () => {
      const x = await newInvisible();
      await lastSeen(x.id, ago(40));
      return x.id;
    }));
    const notDue = await newInvisible(); await withPoint(notDue.id); await lastSeen(notDue.id, months(6));
    const [{ eligible }] = await sql`select count(*)::int as eligible from users u
      where u.email is null and u.password_hash is null and not exists (select 1 from oauth_accounts o where o.user_id = u.id)
        and (u.last_seen_at < now() - interval '12 months'
             or (u.last_seen_at < now() - interval '30 days' and not exists (select 1 from cells c join pages p on p.id = c.page_id where p.user_id = u.id)))`;
    const pass = await eraseInvisibleAccounts(new Date(), { batch: 1 });
    assert.deepEqual(await Promise.all(due.map(exists)), [false, false, false], 'every due account, whatever the batch');
    assert.equal(await exists(notDue.id), true, 'an account with points unseen for 6 months is not even a candidate');
    assert.ok(pass.looked <= eligible, `each candidate once: looked ${pass.looked}, eligible ${eligible}`);
    await sql`delete from users where id = ${notDue.id}`;

    // The phone that comes back is told `purged`, and keeps its copy (its return is lot 5).
    const byKey = await postJson('/api/auth/key', { id: old.id, key: old.key });
    assert.deepEqual([byKey.status, byKey.json.code], [401, 'purged']);
    assert.equal((await postJson('/api/auth/invisible', { id: old.id, key: old.key })).json.code, 'purged');
    const renewed = await postJson('/api/auth/refresh', { refreshToken: old.json.refreshToken });
    assert.deepEqual([renewed.status, renewed.json.code], [401, 'purged']);
    const read = await fetch(`${BASE}/api/sync?since=0`, { headers: { Authorization: `Bearer ${old.json.accessToken}` } });
    assert.deepEqual([read.status, ((await read.json()) as Json).code], [401, 'purged']);

    await sql`delete from users where id in ${sql([recent.id, emptyRecent.id, attached.userId, payer.id, endedRecently.id, goneRunning.id, holder.id])}`;
    stub.apply({ reset: true });
  }

  // --- lot 5: the devices of an account (case 79) ----------------------------
  {
    const dev = (device: string | null): Record<string, string> => (device === null ? {} : { 'X-Device': device });
    const devices = async (token: string, device: string | null = null) =>
      ((await (await fetch(`${BASE}/api/auth/devices`, { headers: { Authorization: `Bearer ${token}`, ...dev(device) } })).json()) as Json).devices as Json[];
    const id = randomUUID();
    const key = randomBytes(32).toString('base64url');
    const first = await postJson('/api/auth/invisible', { id, key }, dev('iphone'));
    assert.equal(first.status, 201);
    let list = await devices(first.json.accessToken);
    assert.deepEqual(list.map((d) => [d.current, d.device]), [[true, 'iphone']], 'the session knows its device from its opening');
    assert.ok(Math.abs(Date.parse(list[0].lastSeenAt) - Date.now()) < 60_000, 'and when it was last seen');

    // A second device opens the account by its key; an app 1.4.0 names no device; an unknown one is « other ».
    const second = await postJson('/api/auth/key', { id, key }, dev('ipad'));
    const third = await postJson('/api/auth/key', { id, key });
    await postJson('/api/auth/key', { id, key }, dev('toaster'));
    list = await devices(second.json.accessToken);
    assert.deepEqual(list.map((d) => String(d.device)).sort(), ['ipad', 'iphone', 'null', 'other']);
    assert.deepEqual(list.filter((d) => d.current).map((d) => d.device), ['ipad'], 'only the asking session is the current one');

    // A renewal is a contact of that session: a session that named no device learns it there.
    const renewed = await postJson('/api/auth/refresh', { refreshToken: third.json.refreshToken }, dev('android'));
    assert.equal(renewed.status, 200);
    list = await devices(renewed.json.accessToken);
    assert.deepEqual(list.filter((d) => d.current).map((d) => d.device), ['android']);
    assert.equal(list.length, 4, 'the same session, not one more');

    if (sql) {
      // The most recently seen first; a sync read is a contact too, and says the device again.
      await sql`update sessions set last_seen_at = now() - interval '3 days' where user_id = ${id} and device = 'iphone'`;
      list = await devices(second.json.accessToken);
      assert.equal(list[list.length - 1].device, 'iphone', 'the oldest contact last');
      const read = await fetch(`${BASE}/api/sync?since=0`, { headers: { Authorization: `Bearer ${first.json.accessToken}`, ...dev('ipad') } });
      assert.equal(read.status, 200);
      let seen: Json = null;
      for (let i = 0; i < 40 && !(seen && seen.ago < 60); i++) {
        await new Promise((resolve) => setTimeout(resolve, 50));
        [seen] = await sql`select device, extract(epoch from now() - last_seen_at)::int as ago from sessions where user_id = ${id} order by created_at limit 1`;
      }
      assert.deepEqual([seen.device, seen.ago < 60], ['ipad', true], 'the read moved its date and its device');
    }

    // A phone that still holds a session of this account (an app reinstalled: the keychain kept its
    // token) and reopens the account by its key says so: that session is replaced, not left open as
    // « another device » for 18 months (review of lot 5, I5). A token of another account closes nothing.
    const other = await newInvisible();
    const before = (await devices(second.json.accessToken)).length;
    const replaced = await postJson('/api/auth/key', { id, key, previous: second.json.refreshToken }, dev('ipad'));
    assert.equal(replaced.status, 200, JSON.stringify(replaced.json));
    list = await devices(replaced.json.accessToken);
    assert.equal(list.length, before, 'one session in place of the other');
    assert.equal((await postJson('/api/auth/refresh', { refreshToken: second.json.refreshToken })).status, 401, 'the session it replaces is gone: its token renews nothing');
    const foreign = await postJson('/api/auth/key', { id, key, previous: other.json.refreshToken });
    assert.equal(foreign.status, 200);
    assert.equal((await devices(other.json.accessToken)).length, 1, 'a session of another account is never closed by it');
    assert.equal((await postJson('/api/auth/key', { id, key, previous: 'not-a-token' })).status, 200, 'an unknown token changes nothing');

    // Never another account's devices; no session, no list.
    assert.equal((await devices(other.json.accessToken)).length, 1);
    assert.equal((await fetch(`${BASE}/api/auth/devices`)).status, 401);
    if (sql) await sql`delete from users where id in ${sql([id, other.id])}`;
  }

  // --- lot 5: several keys per account, what a key is worth, joining by the key (cases 80 to 82)
  if (webhookSecret && sql) {
    const rcSet = async (change: Record<string, unknown>) => {
      const res = await fetch(`${BASE}/api/test/revenuecat`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(change) });
      assert.equal(res.status, 200, 'the server runs with the RevenueCat stub (REVENUECAT_STUB=on)');
      return res.json() as Promise<Json>;
    };
    const as = (token: string) => async (method: string, path: string, body?: unknown) => {
      const res = await fetch(`${BASE}${path}`, { method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Forwarded-For': someNet() }, body: body === undefined ? undefined : JSON.stringify(body) });
      return { status: res.status, json: await res.json().catch(() => null) as Json };
    };
    const tracker = async (c: ReturnType<typeof as>, title: string, days: number[]) => {
      const id = randomUUID();
      const sent = await c('POST', '/api/sync/mutations', { mutations: [
        { id: randomUUID(), kind: 'page.create', waited: true, base: null, data: { id, title } },
        ...days.map((day) => ({ id: randomUUID(), kind: 'cell.set', waited: true, base: null, data: { pageId: id, year: 2026, month: 3, day, color: '#8CE99A' } })),
      ] });
      assert.equal(sent.status, 200, JSON.stringify(sent.json));
      return id;
    };
    const wrong = randomBytes(32).toString('base64url');
    const count = async (kind: string) => (await sql`select coalesce(sum(count), 0)::int as n from sync_stats where kind = ${kind}`)[0].n as number;
    const join = (from: Json, into: Json, requestId: string = randomUUID()) => postJson('/api/auth/keys/join', { from, into, requestId });
    await rcSet({ reset: true });

    // X is the phone's own account; Y the one whose key it found (another Apple device of the person).
    const x = await newInvisible();
    const X = { id: x.id, key: x.key };
    const Y = { id: randomUUID(), key: randomBytes(32).toString('base64url') };
    const y = await postJson('/api/auth/invisible', Y, { 'X-Device': 'ipad' });
    assert.equal(y.status, 201);
    const xCall = as(x.json.accessToken);
    const yCall = as(y.json.accessToken);
    await tracker(xCall, 'Sport', [1, 2]);
    await tracker(yCall, 'Lecture', [1]);

    // What a key is worth: the account it opens, without opening it. A wrong key learns nothing of an account.
    const attached = await codeSignIn(`smoke-k-${Date.now()}@example.com`);
    const deleted = await newInvisible();
    assert.equal((await as(deleted.json.accessToken)('DELETE', '/api/auth/account')).status, 200);
    const purgedId = randomUUID();
    await sql`insert into deleted_accounts (user_id, reason) values (${purgedId}, 'purged')`;
    await sql`update users set last_seen_at = now() - interval '3 hours' where id = ${Y.id}`;
    const peek = await postJson('/api/auth/keys/peek', { keys: [
      Y, { id: Y.id, key: wrong }, { id: randomUUID(), key: wrong }, { id: attached.userId, key: wrong }, { id: deleted.id, key: deleted.key }, { id: purgedId, key: wrong },
    ] });
    assert.equal(peek.status, 200, JSON.stringify(peek.json));
    assert.deepEqual(peek.json.keys.map((k: Json) => k.state), ['invisible', 'unknown', 'unknown', 'attached', 'deleted', 'purged']);
    const seen = peek.json.keys[0];
    assert.deepEqual([seen.id, seen.trackers, seen.points, seen.lastDevice], [Y.id, 1, 1, 'ipad']);
    assert.deepEqual(Object.keys(peek.json.keys[1]), ['state'], 'a wrong key learns nothing of the account');
    assert.ok(Date.now() - Date.parse(seen.lastSeenAt) > 2 * 3600_000, 'its last contact, as it was');
    assert.ok((await sql`select extract(epoch from now() - last_seen_at)::int as ago from users where id = ${Y.id}`)[0].ago > 7200, 'looking is not a contact');
    assert.equal((await postJson('/api/auth/keys/peek', { keys: Array.from({ length: 11 }, () => ({ id: randomUUID(), key: wrong })) })).status, 400, 'ten keys at most');

    // « Ce compte existe déjà », by the key: what is on each side. Changes nothing.
    const preview = await xCall('POST', '/api/auth/keys/preview', Y);
    assert.equal(preview.status, 200, JSON.stringify(preview.json));
    assert.deepEqual([preview.json.phone.trackers, preview.json.phone.points, preview.json.account.trackers, preview.json.added, preview.json.identical], [1, 2, 1, 1, 0]);
    assert.equal((await xCall('POST', '/api/auth/keys/preview', { id: Y.id, key: wrong })).json.code, 'invalid_key');
    assert.equal((await xCall('POST', '/api/auth/keys/preview', X)).json.code, 'same');
    assert.equal((await as(attached.accessToken)('POST', '/api/auth/keys/preview', Y)).json.code, 'not_invisible');

    // Refused: a wrong key on either side, the same account twice, an attached account (it has no key).
    assert.deepEqual([(await join({ ...X, key: wrong }, Y)).json.code, (await join(X, { ...Y, key: wrong })).json.code], ['invalid_key', 'invalid_key']);
    assert.equal((await join(X, X)).json.code, 'same');
    assert.equal((await join(X, { id: attached.userId, key: wrong })).json.code, 'invalid_key');
    assert.equal((await xCall('GET', '/api/auth/me')).status, 200, 'nothing changed');

    // X holds a lifetime purchase, carried another whose row is elsewhere, and is the origin of an offer made to Z.
    const z = await newInvisible();
    const run = `km-${Date.now()}`;
    await rcSet({ customers: { [x.id]: [{ rcId: `${run}-1`, kind: 'purchase', store: 'app_store', storeIds: [`${run}-L1`], product: 'premium_lifetime' }] } });
    assert.equal((await xCall('POST', '/api/purchase/verify', { path: 'purchase' })).json.premium, true);
    await sql`insert into purchase_carriers (user_id, original_transaction_id) values (${x.id}, ${`${run}-elsewhere`})`;
    await sql`insert into purchase_offers (user_id, origin_user_id) values (${z.id}, ${x.id})`;
    const mergedBefore = await count('account.keys_merged');

    // The phone's account goes into the one whose key it holds: its trackers after the account's, its purchase with it.
    const requestId = randomUUID();
    const joined = await join(X, Y, requestId);
    assert.equal(joined.status, 200, JSON.stringify(joined.json));
    assert.deepEqual([joined.json.userId, joined.json.kind, joined.json.added, joined.json.purchaseFollowed, joined.json.double, joined.json.premium], [Y.id, 'invisible', 1, true, null, true]);
    const landed = as(joined.json.accessToken);
    assert.deepEqual((await landed('GET', '/api/sync?since=0')).json.pages.map((p: Json) => p.title), ['Lecture', 'Sport']);

    // The account that went: its sessions say why, and its key now opens the account that stays.
    const refusedX = await xCall('GET', '/api/auth/me');
    assert.deepEqual([refusedX.status, refusedX.json.code], [401, 'keys_merged']);
    assert.equal((await postJson('/api/auth/refresh', { refreshToken: x.json.refreshToken })).json.code, 'keys_merged');
    assert.equal((await postJson('/api/auth/invisible', X)).json.code, 'keys_merged');
    const byOldKey = await postJson('/api/auth/key', X);
    assert.deepEqual([byOldKey.status, byOldKey.json.userId, byOldKey.json.moved], [200, Y.id, true], 'another device of X goes on, on the account that stays');
    assert.equal((await postJson('/api/auth/key', { id: Y.id, key: x.key })).status, 200, 'filed under the account that stays, the key opens it too');
    const byOwnKey = await postJson('/api/auth/key', Y);
    assert.deepEqual([byOwnKey.status, byOwnKey.json.userId, byOwnKey.json.moved], [200, Y.id, undefined]);
    assert.equal((await postJson('/api/auth/key', { ...X, key: wrong })).json.code, 'invalid');
    assert.deepEqual((await postJson('/api/auth/keys/peek', { keys: [X] })).json.keys.map((k: Json) => [k.state, k.id, k.trackers]), [['invisible', Y.id, 2]], 'a key of the account that went shows the one that stays');

    // What X was remembered for follows: the purchase and who bought it, what it carried, the offer of its trackers.
    const [sub] = await sql`select user_id, bought_by from subscriptions where rc_id = ${`${run}-1`}`;
    assert.deepEqual([sub.user_id, sub.bought_by], [Y.id, Y.id]);
    const carried = (await sql`select original_transaction_id from purchase_carriers where user_id = ${Y.id}`).map((r) => r.original_transaction_id as string);
    assert.ok(carried.length === 2 && carried.includes(`${run}-elsewhere`), `what it carried: ${carried}`);
    const [offer] = await sql`select origin_user_id, origin_attached_at from purchase_offers where user_id = ${z.id}`;
    assert.deepEqual([offer.origin_user_id, offer.origin_attached_at], [Y.id, null], 'the offer of its trackers names the account that holds them now');
    const [gone] = await sql`select reason, merged_into from deleted_accounts where user_id = ${x.id}`;
    assert.deepEqual([gone.reason, gone.merged_into], ['keys_merged', Y.id]);
    assert.equal(await count('account.keys_merged'), mergedBefore + 1);
    assert.ok((await rcSet({})).calls.some((c: Json) => c.op === 'transfer' && c.from === x.id && c.to === Y.id), 'RevenueCat moves the purchase too');

    // The answer was lost: the same request again gets the same answer, and a session in place of the lost one.
    const again = await join(X, Y, requestId);
    assert.deepEqual([again.status, again.json.userId, again.json.added, again.json.purchaseFollowed], [200, Y.id, 1, true], JSON.stringify(again.json));
    assert.notEqual(again.json.accessToken, joined.json.accessToken);
    assert.equal((await landed('GET', '/api/auth/me')).status, 401, 'the session of the lost answer is closed');
    assert.equal(await count('account.keys_merged'), mergedBefore + 1, 'counted once');
    assert.equal((await join(X, Y)).json.code, 'same', 'another request: both keys open the same account now');

    // The same request twice at once (a tap sent twice, a retry that crosses its first try): one makes the
    // join, the other finds it made — never « invalid_key » for a join that was done (review of lot 5, M13).
    for (let round = 0; round < 3; round++) {
      const one = await newInvisible();
      const two = await newInvisible();
      const twice = randomUUID();
      const from = { id: one.id, key: one.key };
      const into = { id: two.id, key: two.key };
      const both = await Promise.all([join(from, into, twice), join(from, into, twice), join(from, into, twice)]);
      assert.deepEqual(both.map((r) => [r.status, r.json.userId ?? r.json.code]), [[200, two.id], [200, two.id], [200, two.id]], `round ${round}`);
      await sql`delete from users where id = ${two.id}`;
    }

    // « Les retrouver ici » is counted, by where the key was.
    const foundBefore = await count('account.found_by_key.synced');
    assert.equal((await postJson('/api/auth/key', { ...Y, found: 'synced' })).status, 200);
    assert.equal(await count('account.found_by_key.synced'), foundBefore + 1);

    // The account that stays gets an identity: every key is spent, and the old one says where it led.
    const yNow = as(again.json.accessToken);
    const mail = `smoke-k2-${Date.now()}@example.com`;
    await knownCode(mail, '123456');
    const proof = (await yNow('POST', '/api/auth/identity/prove', { email: mail, code: '123456', requestId: randomUUID() })).json;
    assert.equal((await yNow('POST', '/api/auth/attach', { token: proof.token })).status, 200);
    assert.deepEqual([(await postJson('/api/auth/key', X)).json.code, (await postJson('/api/auth/key', Y)).json.code], ['identity_added', 'identity_added']);
    assert.equal((await postJson('/api/auth/keys/peek', { keys: [X] })).json.keys[0].state, 'attached');

    await sql`delete from users where id in ${sql([Y.id, z.id, attached.userId])}`;
    await sql`delete from deleted_accounts where user_id in ${sql([x.id, deleted.id, purgedId])}`;
    await rcSet({ reset: true });
  }

  // --- lot 5: a copy's fate, an account made from a copy, the origin of its trackers (cases 85, 86, 61)
  if (webhookSecret && sql) {
    const as = (token: string) => async (method: string, path: string, body?: unknown) => {
      const res = await fetch(`${BASE}${path}`, { method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Forwarded-For': someNet() }, body: body === undefined ? undefined : JSON.stringify(body) });
      return { status: res.status, json: await res.json().catch(() => null) as Json };
    };
    const tracker = async (c: ReturnType<typeof as>, title: string, days: number[]) => {
      const id = randomUUID();
      const sent = await c('POST', '/api/sync/mutations', { mutations: [
        { id: randomUUID(), kind: 'page.create', waited: true, base: null, data: { id, title } },
        ...days.map((day) => ({ id: randomUUID(), kind: 'cell.set', waited: true, base: null, data: { pageId: id, year: 2026, month: 3, day, color: '#8CE99A' } })),
      ] });
      assert.equal(sent.status, 200, JSON.stringify(sent.json));
      return id;
    };
    const account = () => ({ id: randomUUID(), key: randomBytes(32).toString('base64url') });
    type T = { id?: string; origin?: string; title: string; days: number[]; keepFree?: boolean };
    const copyOf = (who: { id: string; key: string }, origin: string, trackers: T[], more: Record<string, unknown> = {}) => ({
      id: who.id, key: who.key, origin,
      pages: trackers.map((t) => ({
        id: t.id ?? randomUUID(), ...(t.origin ? { origin: t.origin } : {}), title: t.title, keepFree: t.keepFree ?? false,
        legends: [{ id: randomUUID(), color: '#8CE99A', label: 'Oui' }], cells: t.days.map((d) => [2026, 3, d, '#8CE99A', null]),
      })),
      ...more,
    });
    const send = (body: unknown) => postJson('/api/auth/copy', body);
    const fate = async (id: string) => (await postJson('/api/auth/copy/status', { id })).json;
    const count = async (kind: string) => (await sql`select coalesce(sum(count), 0)::int as n from sync_stats where kind = ${kind}`)[0].n as number;
    const titles = async (token: string) => ((await as(token)('GET', '/api/sync?since=0')).json.pages as Json[]).map((p) => p.title as string);

    // The original: an invisible account with one tracker.
    const a = await newInvisible();
    const aCall = as(a.json.accessToken);
    const sport = await tracker(aCall, 'Sport', [1, 2]);

    // What became of the account a copy comes from.
    const attached = await codeSignIn(`smoke-c-${Date.now()}@example.com`);
    const deleted = await newInvisible();
    assert.equal((await as(deleted.json.accessToken)('DELETE', '/api/auth/account')).status, 200);
    const purged = account();
    await sql`insert into deleted_accounts (user_id, reason) values (${purged.id}, 'purged')`;
    const idle = await newInvisible();
    await sql`update users set last_seen_at = now() - interval '31 days' where id = ${idle.id}`;
    assert.deepEqual(await fate(a.id), { state: 'invisible', id: a.id, idle: false });
    assert.deepEqual(await fate(idle.id), { state: 'invisible', id: idle.id, idle: true });
    assert.deepEqual(await fate(attached.userId), { state: 'attached' });
    const gone = await fate(deleted.id);
    assert.deepEqual([gone.state, Math.abs(Date.parse(gone.at) - Date.now()) < 60_000], ['deleted', true]);
    assert.deepEqual([await fate(purged.id), await fate(randomUUID())], [{ state: 'purged' }, { state: 'unknown' }]);
    assert.ok((await sql`select extract(epoch from now() - last_seen_at)::int as ago from users where id = ${idle.id}`)[0].ago > 30 * 86400, 'asking is not a contact');

    // Case 86: data deleted on request never comes back — under its own id or another.
    const refusedBefore = await count('account.copy.refused_deleted');
    const revive = await send(copyOf(account(), deleted.id, [{ title: 'Sport', days: [1] }]));
    assert.deepEqual([revive.status, revive.json.code, typeof revive.json.at], [409, 'deleted', 'string']);
    assert.equal((await send(copyOf({ id: deleted.id, key: deleted.key }, deleted.id, [{ title: 'Sport', days: [1] }]))).json.code, 'account_deleted');
    assert.equal(await count('account.copy.refused_deleted'), refusedBefore + 1);
    // …and counted where the app learns it: it asks what became of the account first, and never sends
    // the copy of deleted data (review of lot 5, I8). A question that is not a copy's is not counted.
    assert.equal((await postJson('/api/auth/copy/status', { id: deleted.id, copy: true })).json.state, 'deleted');
    assert.equal(await count('account.copy.refused_deleted'), refusedBefore + 2);
    await postJson('/api/auth/copy/status', { id: deleted.id });
    await postJson('/api/auth/copy/status', { id: purged.id, copy: true });
    assert.equal(await count('account.copy.refused_deleted'), refusedBefore + 2);

    // A copy of an attached account is not made an account… unless the person asked (case 55's second button).
    const ofAttached = account();
    assert.deepEqual([(await send(copyOf(ofAttached, attached.userId, [{ title: 'Sport', days: [1] }]))).status, (await send(copyOf(ofAttached, attached.userId, []))).json.code], [409, 'attached']);
    const askedFor = await send(copyOf(ofAttached, attached.userId, [{ title: 'Sport', days: [1] }], { asked: true }));
    assert.deepEqual([askedFor.status, askedFor.json.kind, askedFor.json.copyOf, askedFor.json.provisional], [201, 'invisible', attached.userId, false]);

    // Case 85: the original is an invisible account that still exists — a provisional account, its trackers
    // under new ids that remember where they come from. Never refused for the free limit.
    const createdBefore = await count('account.created.copy');
    const p = account();
    const body = copyOf(p, a.id, [
      { origin: sport, title: 'Sport', days: [1, 2, 3], keepFree: true },
      { origin: randomUUID(), title: 'Créé hors ligne avant la sauvegarde', days: [4] },
      { title: 'Deux', days: [] }, { title: 'Trois', days: [5] },
    ], { settings: { theme: 'ocean', language: 'fr' } });
    const made = await send(body);
    assert.equal(made.status, 201, JSON.stringify(made.json));
    assert.deepEqual([made.json.userId, made.json.kind, made.json.copyOf, made.json.provisional, made.json.theme, made.json.language], [p.id, 'invisible', a.id, true, 'ocean', 'fr']);
    const pCall = as(made.json.accessToken);
    const read = (await pCall('GET', '/api/sync?since=0')).json;
    assert.deepEqual(read.pages.map((x: Json) => [x.title, x.keepFree, x.rev, x.editRev]), [['Sport', true, 1, 1], ['Créé hors ligne avant la sauvegarde', false, 1, 1], ['Deux', false, 1, 1], ['Trois', false, 1, 1]]);
    assert.deepEqual([read.rev, read.legends.length, Object.values(read.cells as Record<string, Json[]>).flat().length], [1, 4, 5]);
    const origins = await sql`select title, origin_id from pages where user_id = ${p.id} order by position`;
    assert.deepEqual(origins.map((o) => o.origin_id), [sport, body.pages[1].origin, null, null], 'every origin sent is kept, known of the original or not');
    assert.equal((await sql`select copy_of from users where id = ${p.id}`)[0].copy_of, a.id);
    assert.equal(await count('account.created.copy'), createdBefore + 1);
    // Four trackers on a free account: none refused, one locked (case 19).
    const writes = await pCall('POST', '/api/sync/mutations', { mutations: read.pages.map((x: Json) => ({ id: randomUUID(), kind: 'cell.set', waited: false, base: null, data: { pageId: x.id, year: 2026, month: 4, day: 1, color: '#8CE99A' } })) });
    assert.deepEqual(writes.json.results.map((r: Json) => r.reason ?? r.status).sort(), ['applied', 'applied', 'applied', 'locked']);
    // The answer was lost: the same copy again is the same account, not a second one, and nothing twice.
    const replayed = await send(body);
    assert.deepEqual([replayed.status, replayed.json.userId, (await titles(replayed.json.accessToken)).length], [200, p.id, 4]);
    assert.equal(await count('account.created.copy'), createdBefore + 1, 'counted once');
    assert.equal((await send({ ...body, key: randomBytes(32).toString('base64url') })).json.code, 'taken', 'another key: this id is taken');
    // A second phone holds the same copy and no key: its own account, its own ids.
    assert.equal((await send({ ...body, ...account() })).json.code, 'ids_taken', 'the ids of trackers that exist are never taken again');
    const s2 = account();
    const second = await send(copyOf(s2, a.id, [{ origin: sport, title: 'Sport', days: [1, 2, 8] }]));
    assert.deepEqual([second.status, second.json.userId], [201, s2.id], 'two phones without the key: two accounts');

    // A day that does not exist does not make the copy unreadable.
    const broken = account();
    const day30 = copyOf(broken, a.id, [{ title: 'Faux', days: [1] }]);
    day30.pages[0].cells = [[2026, 2, 30, '#8CE99A', null]];
    day30.pages[0].cells.push([2026, 2, 28, '#8CE99A', null]);
    // A « 30 February » the sync let in is left out; the copy is taken all the same (review of lot 5, I7).
    assert.equal((await send(day30)).status, 201);
    assert.deepEqual((await sql`select c.month, c.day from cells c join pages g on g.id = c.page_id where g.user_id = ${broken.id}`).map((r) => [r.month, r.day]), [[2, 28]]);
    await sql`delete from users where id = ${broken.id}`;
    // A whole copy is larger than the server's usual megabyte.
    const large = account();
    const many = (year: number) => Array.from({ length: 336 }, (_, i) => [year, 1 + Math.floor(i / 28), 1 + (i % 28), '#8CE99A', 'un commentaire assez long pour peser dans le corps']);
    const big = copyOf(large, purged.id, Array.from({ length: 12 }, (_, i) => ({ title: `Gros ${i}`, days: [] })));
    for (const page of big.pages) page.cells = Array.from({ length: 30 }, (_, y) => many(2000 + y)).flat();
    assert.ok(JSON.stringify(big).length > 3_000_000);
    const bigMade = await send(big);
    assert.equal(bigMade.status, 201, JSON.stringify(bigMade.json).slice(0, 200));
    assert.deepEqual([bigMade.json.copyOf, bigMade.json.provisional, (await sql`select count(*)::int as n from cells c join pages g on g.id = c.page_id where g.user_id = ${large.id}`)[0].n], [null, false, 12 * 30 * 336]);
    assert.deepEqual((await sql`select distinct origin_id from pages where user_id = ${large.id}`).map((r) => r.origin_id), [null], 'a copy of an account that is gone has no original');
    // The budget of a network is spent BEFORE a body is read (review of lot 5, I1): over it, even a
    // body that is not JSON is answered 429 — nobody makes the server read megabytes without a limit.
    {
      const net = someNet();
      const raw = (body: string) => fetch(`${BASE}/api/auth/copy`, { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': net }, body });
      for (let i = 0; i < Number(process.env.COPIES_PER_HOUR ?? 10); i++) assert.equal((await raw('{}')).status, 400, 'a copy the server cannot read');
      const over = await raw('{not json');
      assert.deepEqual([over.status, ((await over.json().catch(() => null)) as Json | null)?.code], [429, 'too_many'], 'over the budget, the body is not read');
    }

    // The same copy twice at once (a retry that crosses its first try): one makes the account, the
    // other finds it made and opens it — never « taken » for its own account (review of lot 5, M14).
    for (let round = 0; round < 3; round++) {
      const twin = account();
      const body = copyOf(twin, randomUUID(), [{ title: 'Jumeau', days: [1] }]);
      const both = await Promise.all([send(body), send(body), send(body)]);
      assert.deepEqual(both.map((r) => r.status).sort(), [200, 200, 201], `round ${round}: ${JSON.stringify(both.map((r) => r.json.code))}`);
      assert.deepEqual([...new Set(both.map((r) => r.json.userId))], [twin.id]);
      assert.equal((await sql`select count(*)::int as n from pages where user_id = ${twin.id}`)[0].n, 1, 'made once');
      await sql`delete from users where id = ${twin.id}`;
    }

    // Case 61: an account the server erased comes back under its id and its key, its trackers under theirs.
    const returnedBefore = await count('account.copy.returned');
    const mine = randomUUID();
    const back = await send(copyOf(purged, purged.id, [{ id: mine, origin: randomUUID(), title: 'Revenu', days: [7] }]));
    assert.deepEqual([back.status, back.json.userId, back.json.copyOf, back.json.provisional], [201, purged.id, null, false]);
    assert.deepEqual((await sql`select id, origin_id from pages where user_id = ${purged.id}`).map((r) => [r.id, r.origin_id]), [[mine, null]]);
    assert.equal((await sql`select count(*)::int as n from deleted_accounts where user_id = ${purged.id}`)[0].n, 0, 'it is not remembered as erased any more');
    assert.equal((await postJson('/api/auth/key', purged)).status, 200, 'another phone that has its key opens it again');
    assert.equal(await count('account.copy.returned'), returnedBefore + 1);
    // …and so does one the server never knew (a database restored to before it).
    const never = account();
    const born = await send(copyOf(never, never.id, [{ title: 'Jamais vu', days: [1] }]));
    assert.deepEqual([born.status, born.json.userId, born.json.copyOf], [201, never.id, null]);

    // The return to the original (cases 82 and 85): the provisional account changed its copy of Sport and made
    // a tracker of its own. Joined with `copy`, the copies are left to the phone's replay: no double.
    await tracker(pCall, 'Nouveau sur la copie', [9]);
    const A = { id: a.id, key: a.key };
    const preview = await pCall('POST', '/api/auth/keys/preview', { ...A, copy: true });
    assert.deepEqual([preview.status, preview.json.replayed, preview.json.added, preview.json.identical], [200, 2, 3, 0], JSON.stringify(preview.json));
    assert.equal((await pCall('POST', '/api/auth/keys/preview', A)).json.replayed, 0, 'without `copy`, nothing is left to a replay');
    const replayedBefore = await count('account.copy.replayed');
    const folded = await postJson('/api/auth/keys/join', { from: p, into: A, requestId: randomUUID(), copy: true });
    assert.deepEqual([folded.status, folded.json.userId, folded.json.added], [200, a.id, 3], JSON.stringify(folded.json));
    assert.deepEqual(await titles(folded.json.accessToken), ['Sport', 'Deux', 'Trois', 'Nouveau sur la copie']);
    assert.equal((await sql`select count(*)::int as n from pages where user_id = ${a.id} and origin_id is not null`)[0].n, 0, 'a tracker added to another account has no original any more');
    assert.equal(await count('account.copy.replayed'), replayedBefore + 1);

    // Without `copy` (a phone that no longer has the original's copy): the rule of doubles alone.
    const plain = await postJson('/api/auth/keys/join', { from: s2, into: A, requestId: randomUUID() });
    assert.deepEqual([plain.status, plain.json.added], [200, 1], JSON.stringify(plain.json));
    assert.deepEqual(await titles(plain.json.accessToken), ['Sport', 'Deux', 'Trois', 'Nouveau sur la copie', 'Sport'], 'its changed copy of Sport is a second Sport');

    // `copy` asked by an account that is no copy of the one that stays: ignored.
    const stranger = await newInvisible();
    const liar = account();
    assert.equal((await send(copyOf(liar, a.id, [{ origin: sport, title: 'Sport', days: [1, 2, 6] }]))).status, 201);
    const lied = await postJson('/api/auth/keys/join', { from: liar, into: { id: stranger.id, key: stranger.key }, requestId: randomUUID(), copy: true });
    assert.deepEqual([lied.status, lied.json.added, await titles(lied.json.accessToken)], [200, 1, ['Sport']]);

    // The original gets an identity; its copy joins it by « J'ai déjà un compte », with `copy`: nothing doubled.
    const o = await newInvisible();
    const oCall = as(o.json.accessToken);
    const lecture = await tracker(oCall, 'Lecture', [1]);
    const c = account();
    const cMade = await send(copyOf(c, o.id, [{ origin: lecture, title: 'Lecture', days: [1, 2] }]));
    assert.equal(cMade.status, 201);
    const mail = `smoke-c2-${Date.now()}@example.com`;
    await knownCode(mail, '123456');
    const proofO = (await oCall('POST', '/api/auth/identity/prove', { email: mail, code: '123456', requestId: randomUUID() })).json;
    assert.equal((await oCall('POST', '/api/auth/attach', { token: proofO.token })).status, 200);
    assert.deepEqual(await fate(o.id), { state: 'attached' });
    const cCall = as(cMade.json.accessToken);
    await knownCode(mail, '123456');
    const proofC = (await cCall('POST', '/api/auth/identity/prove', { email: mail, code: '123456', requestId: randomUUID() })).json;
    assert.equal(proofC.exists, true, JSON.stringify(proofC));
    const joinPreview = await cCall('POST', '/api/auth/join/preview', { token: proofC.token, copy: true });
    assert.deepEqual([joinPreview.status, joinPreview.json.replayed, joinPreview.json.added], [200, 1, 0], JSON.stringify(joinPreview.json));
    const joined = await cCall('POST', '/api/auth/join', { token: proofC.token, requestId: randomUUID(), key: c.key, copy: true });
    assert.deepEqual([joined.status, joined.json.added, await titles(joined.json.accessToken)], [200, 0, ['Lecture']], JSON.stringify(joined.json));
    // An attached account is no copy of anything any more.
    const att = account();
    const attMade = await send(copyOf(att, a.id, [{ origin: sport, title: 'Sport', days: [1] }]));
    const mail2 = `smoke-c3-${Date.now()}@example.com`;
    await knownCode(mail2, '123456');
    const attCall = as(attMade.json.accessToken);
    const proofAtt = (await attCall('POST', '/api/auth/identity/prove', { email: mail2, code: '123456', requestId: randomUUID() })).json;
    assert.equal((await attCall('POST', '/api/auth/attach', { token: proofAtt.token })).status, 200);
    assert.deepEqual([(await sql`select copy_of from users where id = ${att.id}`)[0].copy_of, (await sql`select count(*)::int as n from pages where user_id = ${att.id} and origin_id is not null`)[0].n], [null, 0]);

    await sql`delete from users where id in ${sql([a.id, idle.id, attached.userId, ofAttached.id, large.id, purged.id, never.id, stranger.id, o.id, att.id])}`;
    await sql`delete from deleted_accounts where user_id in ${sql([deleted.id, p.id, s2.id, liar.id, c.id])}`;
  }

  // --- lot 6: the Android restore key (case 89) --------------------------------
  // Google Play services make a key on the phone and carry it to the next
  // Android; the server keeps its public half for the session that made it.
  if (sql) {
    const stamp = Date.now();
    const android = { 'X-Device': 'android' };
    const as = (token: string, method: string, path: string, body?: unknown, headers: Record<string, string> = android) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}`, 'X-Forwarded-For': someNet(), ...headers },
      body: body === undefined ? undefined : JSON.stringify(body),
    }).then(async (res) => ({ status: res.status, json: await res.json().catch(() => null) as Json }));
    const signIn = async (mail: string, headers: Record<string, string> = android): Promise<Json> => {
      await knownCode(mail, '123456');
      const r = await postJson('/api/auth/email/verify', { email: mail, code: '123456', requestId: randomUUID() }, headers);
      assert.ok(r.status === 200 || r.status === 201, `verify: ${JSON.stringify(r.json)}`);
      return r.json;
    };
    const invisible = async (): Promise<{ id: string; key: string; json: Json }> => {
      const account = { id: randomUUID(), key: randomBytes(32).toString('base64url') };
      const r = await postJson('/api/auth/invisible', account, android);
      assert.equal(r.status, 201, JSON.stringify(r.json));
      return { ...account, json: r.json };
    };
    const count = async (kind: string) => Number((await sql`select coalesce(sum(count), 0)::int as n from sync_stats where kind = ${kind}`)[0].n);
    const sessionsOf = async (userId: string) => Number((await sql`select count(*)::int as n from sessions where user_id = ${userId}`)[0].n);
    const copyOf = (phone: SoftwareRestoreKey) => softwareRestoreKey({ state: phone.state() }); // the key, carried to another phone
    const refusal = async (phone: SoftwareRestoreKey, extra: Record<string, unknown> = {}) => {
      const r = await restoreBy(phone, extra);
      return [r.status, r.json?.code];
    };
    const made = await count('account.restore_key.made');
    const restored = await count('account.restored.attached');

    // An Android is told whether its session has a key — by every answer that opens a session — and
    // nobody else is told anything.
    const mail = `smoke-restore-${stamp}@example.com`;
    const first = await signIn(mail);
    assert.equal(first.restoreKey, false, '/email/verify');
    const iphone = await signIn(mail, { 'X-Device': 'iphone' });
    assert.equal('restoreKey' in iphone, false, 'an iPhone is told nothing');
    assert.equal('restoreKey' in (await signIn(mail, {})), false, 'nor an app that names no device (1.4.0)');
    const told = await invisible();
    assert.equal(told.json.restoreKey, false, '/invisible');
    assert.equal((await postJson('/api/auth/key', { id: told.id, key: told.key }, android)).json.restoreKey, false, '/key');
    await givePassword(mail, 'Tigre-du-Bengale-7');
    assert.equal((await postJson('/api/auth/login', { email: mail, password: 'Tigre-du-Bengale-7' }, android)).json.restoreKey, false, '/login');
    const copied = await postJson('/api/auth/copy', {
      id: randomUUID(), key: randomBytes(32).toString('base64url'), origin: randomUUID(),
      pages: [{ id: randomUUID(), title: 'Sport', legends: [{ id: randomUUID(), color: '#8CE99A', label: 'Yes' }], cells: [[2026, 1, 1, '#8CE99A', null]] }],
    }, android);
    assert.deepEqual([copied.status, copied.json.restoreKey], [201, false], '/copy');
    let byGoogle: Json = null;
    if (envFlag(process.env.OAUTH_TEST_TOKENS, false)) {
      byGoogle = (await postJson('/api/auth/oauth', { provider: 'google', identityToken: `test:google:restore-${stamp}:smoke-restore-g-${stamp}@example.com:true` }, android)).json;
      assert.equal(byGoogle.restoreKey, false, '/oauth');
    }

    // The phone makes its key; the next renewal says the session has one.
    const phone = await restoreKeyOf(first);
    const renewed = await postJson('/api/auth/refresh', { refreshToken: first.refreshToken }, android);
    assert.deepEqual([renewed.status, renewed.json.restoreKey], [200, true], 'the session has its key');
    assert.equal('restoreKey' in (await postJson('/api/auth/refresh', { refreshToken: iphone.refreshToken }, { 'X-Device': 'iphone' })).json, false);
    assert.equal(await count('account.restore_key.made'), made + 1);
    const [kept] = await sql`select cred_id, public_key from restore_keys where user_id = ${first.userId}`;
    assert.ok(kept.cred_id.length >= 40 && kept.public_key.length >= 80, 'an id and a public key, nothing else');

    // On the next phone the key opens a NEW session of the same account; the old phone stays in.
    const next = copyOf(phone);
    let sessions = await sessionsOf(first.userId);
    const opened = await restoreBy(next, { key: randomBytes(32).toString('base64url') });
    assert.equal(opened.status, 200, JSON.stringify(opened.json));
    assert.deepEqual([opened.json.userId, opened.json.kind, opened.json.email, opened.json.restoreKey], [first.userId, 'attached', mail, false]);
    assert.equal((await as(opened.json.accessToken, 'GET', '/api/auth/me')).status, 200, 'the new phone is in');
    assert.equal((await as(renewed.json.accessToken, 'GET', '/api/auth/me')).status, 200, 'the old one stays in');
    assert.equal(await sessionsOf(first.userId), sessions + 1, 'one session more');
    assert.equal((await sql`select device from sessions where user_id = ${first.userId} order by created_at desc limit 1`)[0].device, 'android');
    assert.equal((await sql`select count(*)::int as n from account_keys where user_id = ${first.userId}`)[0].n, 0, 'an account that has an identity gets no key, whatever the phone sent');
    assert.equal(await count('account.restored.attached'), restored + 1);
    assert.equal((await restoreBy(next)).status, 200, 'reading does not use the key up: it opens again');

    // A request asked again (its answer was lost, the app was killed) replaces the session it had
    // opened: never a phantom device left for 18 months in « Mes appareils ».
    const requestId = randomUUID();
    sessions = await sessionsOf(first.userId);
    const lost = await restoreBy(next, { requestId });
    const again = await restoreBy(next, { requestId });
    assert.deepEqual([lost.status, again.status], [200, 200]);
    assert.equal(await sessionsOf(first.userId), sessions + 1, 'one session, not two');
    assert.equal((await postJson('/api/auth/refresh', { refreshToken: lost.json.refreshToken })).status, 401, 'the lost one is gone');
    assert.equal((await as(again.json.accessToken, 'GET', '/api/auth/me')).status, 200);
    assert.equal(await count('account.restored.attached'), restored + 3, 'counted once for the request asked twice');

    // A challenge serves once, for five minutes, and only for what it was given for.
    const toMakeLater = () => ({ challenge: randomBytes(32).toString('base64url'), rp: { id: 'diandian.overridedev.com' }, user: { id: randomBytes(16).toString('base64url') } });
    const asked = await postJson('/api/auth/restore/options', {}, android);
    const options = asked.json.options;
    assert.deepEqual([options.rpId, options.allowCredentials, options.userVerification, typeof options.challenge], ['diandian.overridedev.com', [], 'discouraged', 'string']);
    const answer = JSON.parse(next.get(JSON.stringify(options))!);
    assert.equal((await postJson('/api/auth/restore', { response: answer, requestId: randomUUID() }, android)).status, 200);
    const twice = await postJson('/api/auth/restore', { response: answer, requestId: randomUUID() }, android);
    assert.deepEqual([twice.status, twice.json.code], [401, 'invalid'], 'the same answer again');
    const late = (await postJson('/api/auth/restore/options', {}, android)).json.options;
    await sql`update restore_challenges set expires_at = now() - interval '1 second' where challenge = ${late.challenge}`;
    assert.equal((await postJson('/api/auth/restore', { response: JSON.parse(next.get(JSON.stringify(late))!), requestId: randomUUID() }, android)).json.code, 'invalid', 'a challenge that ran out');
    const never = { challenge: randomBytes(32).toString('base64url'), rpId: options.rpId };
    assert.equal((await postJson('/api/auth/restore', { response: JSON.parse(next.get(JSON.stringify(never))!), requestId: randomUUID() }, android)).json.code, 'invalid', 'a challenge the server never gave');
    // Nothing is said of a key, nor counted, to whoever does not present a challenge of the server's
    // (final review, M9): a key nobody ever made, without one, is « invalid » like the rest.
    const unknownBefore = await count('account.restore.refused.forgotten');
    const stray = softwareRestoreKey();
    stray.create(JSON.stringify(toMakeLater()));
    const junk = await postJson('/api/auth/restore', { response: JSON.parse(stray.get(JSON.stringify(never))!), requestId: randomUUID() }, android);
    assert.deepEqual([junk.status, junk.json.code, await count('account.restore.refused.forgotten')], [401, 'invalid', unknownBefore]);
    assert.deepEqual(await refusal(stray), [401, 'forgotten'], 'with a challenge of the server\'s: no session has this key');
    assert.equal(await count('account.restore.refused.forgotten'), unknownBefore + 1);
    const bearer = (token: string) => ({ Authorization: `Bearer ${token}`, ...android });
    const toMake = (await postJson('/api/auth/restore-key/options', {}, bearer(opened.json.accessToken))).json.options;
    assert.deepEqual([toMake.rp.id, toMake.attestation, Buffer.from(toMake.user.id, 'base64url').length], [options.rpId, 'none', 16]);
    assert.ok(!JSON.stringify(toMake).includes(first.userId) && !JSON.stringify(toMake).includes(mail), 'the key carries nothing of the person');
    const crossed = await postJson('/api/auth/restore', { response: JSON.parse(next.get(JSON.stringify({ challenge: toMake.challenge, rpId: options.rpId }))!), requestId: randomUUID() }, android);
    assert.deepEqual([crossed.status, crossed.json.code], [401, 'invalid'], 'a challenge given to make a key opens nothing');
    const toOpen = (await postJson('/api/auth/restore/options', {}, android)).json.options;
    const back = await postJson('/api/auth/restore-key', { response: JSON.parse(softwareRestoreKey().create(JSON.stringify({ ...toMake, challenge: toOpen.challenge }))), refreshToken: opened.json.refreshToken }, bearer(opened.json.accessToken));
    assert.deepEqual([back.status, back.json.code], [400, 'invalid'], 'a challenge given to open makes no key');
    const taken = await postJson('/api/auth/restore-key', { response: JSON.parse(softwareRestoreKey().create(JSON.stringify(toMake))), refreshToken: renewed.json.refreshToken }, bearer(renewed.json.accessToken));
    assert.deepEqual([taken.status, taken.json.code], [400, 'invalid'], 'a challenge given to one session makes no key for another');
    // A session makes a key only with its refresh token in hand: an access token alone — fifteen
    // minutes of someone else's session — never becomes a key, and so a lasting way in.
    const bare = await postJson('/api/auth/restore-key', { response: JSON.parse(softwareRestoreKey().create(JSON.stringify(toMake))) }, bearer(opened.json.accessToken));
    assert.deepEqual([bare.status, bare.json.code], [400, 'invalid'], 'no refresh token');
    const borrowed = await postJson('/api/auth/restore-key', { response: JSON.parse(softwareRestoreKey().create(JSON.stringify(toMake))), refreshToken: renewed.json.refreshToken }, bearer(opened.json.accessToken));
    assert.deepEqual([borrowed.status, borrowed.json.code], [400, 'invalid'], 'the refresh token of another session');
    assert.equal((await postJson('/api/auth/restore-key', { response: JSON.parse(softwareRestoreKey().create(JSON.stringify(toMake))), refreshToken: opened.json.refreshToken }, bearer(opened.json.accessToken))).status, 200, '…and the challenge is still good for its own session');
    assert.equal((await postJson('/api/auth/restore-key/options', {}, android)).status, 401, 'no session, no key made');

    // The account a key opens is the one the server kept it for — never one the answer names.
    const victim = await signIn(`smoke-restore-victim-${stamp}@example.com`);
    const forged = JSON.parse(next.get(JSON.stringify((await postJson('/api/auth/restore/options', {}, android)).json.options))!);
    forged.response.userHandle = Buffer.from(victim.userId).toString('base64url');
    const named = await postJson('/api/auth/restore', { response: forged, requestId: randomUUID() }, android);
    assert.deepEqual([named.status, named.json.userId], [200, first.userId]);

    // The new phone makes its own key; the old phone's still opens, its session lives.
    const own = await restoreKeyOf(again.json, next);
    assert.equal((await restoreBy(copyOf(phone))).status, 200, 'the old phone\'s key');
    assert.equal((await restoreBy(copyOf(own))).status, 200, 'the new phone\'s key');
    // A session that makes a key again (one made without the backup, made again a week later) keeps
    // the ones before: Google may already have carried one to the next phone by a direct transfer,
    // and it must not die because the old phone was opened once more (final review, I1). The three
    // newest live as long as their session; a fourth pushes the oldest out; all go with the session.
    const states = [own.state()];
    const keys = await count('account.restore_key.made');
    for (let i = 0; i < 3; i++) {
      await restoreKeyOf(again.json, own);
      states.push(own.state());
    }
    assert.deepEqual(await refusal(softwareRestoreKey({ state: states[0] })), [401, 'forgotten'], 'the oldest of four');
    for (const state of states.slice(1)) assert.equal((await restoreBy(softwareRestoreKey({ state }))).status, 200, 'the three newest all open');
    assert.equal(await count('account.restore_key.made'), keys, 'a key made again is not one more session with a key');
    const tokenHash = (token: string) => createHash('sha256').update(token).digest('hex');
    const [{ id: againSession }] = await sql`select session_id as id from refresh_tokens where token_hash = ${tokenHash(again.json.refreshToken)}`;
    assert.equal((await sql`select count(*)::int as n from restore_keys where session_id = ${againSession}`)[0].n, 3);
    assert.equal((await as(again.json.accessToken, 'POST', '/api/auth/logout', { refreshToken: again.json.refreshToken })).status, 200);
    for (const state of states.slice(1)) assert.deepEqual(await refusal(softwareRestoreKey({ state })), [401, 'forgotten'], 'the session closed: every key it made');

    // Should Android hand a restored phone the key it already holds: two sessions of the account
    // share it, and it opens while one of them lives. Never another account, never another key under its id.
    const sharedMail = `smoke-restore-shared-${stamp}@example.com`;
    const s1 = await signIn(sharedMail);
    const s2 = await signIn(sharedMail);
    const keeper = softwareRestoreKey({ keeps: true });
    await restoreKeyOf(s1, keeper);
    await restoreKeyOf(s2, keeper);
    assert.deepEqual((await sql`select count(*)::int as n, count(distinct cred_id)::int as ids from restore_keys where user_id = ${s1.userId}`)[0], { n: 2, ids: 1 });
    const stranger = (await postJson('/api/auth/restore-key/options', {}, bearer(victim.accessToken))).json.options;
    const foreign = await postJson('/api/auth/restore-key', { response: JSON.parse(keeper.create(JSON.stringify(stranger))), refreshToken: victim.refreshToken }, bearer(victim.accessToken));
    assert.deepEqual([foreign.status, foreign.json.code], [400, 'invalid'], 'a key of one account is never registered by another');
    const impostor = softwareRestoreKey();
    impostor.create(JSON.stringify(stranger));
    const swapped = softwareRestoreKey({ keeps: true, state: JSON.stringify({ ...JSON.parse(keeper.state()), privateKey: JSON.parse(impostor.state()).privateKey }) });
    const s3 = await signIn(sharedMail);
    const other = (await postJson('/api/auth/restore-key/options', {}, bearer(s3.accessToken))).json.options;
    const replaced = await postJson('/api/auth/restore-key', { response: JSON.parse(swapped.create(JSON.stringify(other))), refreshToken: s3.refreshToken }, bearer(s3.accessToken));
    assert.deepEqual([replaced.status, replaced.json.code], [400, 'invalid'], 'nor is another public key registered under its id');
    assert.equal((await as(s1.accessToken, 'POST', '/api/auth/logout', { refreshToken: s1.refreshToken })).status, 200);
    assert.equal((await restoreBy(keeper)).status, 200, 'one of its two sessions lives');
    // A key that would be kept under two accounts (two registrations at the same instant: nothing
    // forbids it in the table) opens neither.
    const [{ id: victimSession }] = await sql`select id from sessions where user_id = ${victim.userId} limit 1`;
    await sql`insert into restore_keys (session_id, user_id, cred_id, public_key) select ${victimSession}, ${victim.userId}, cred_id, public_key from restore_keys where user_id = ${s1.userId} limit 1`;
    assert.deepEqual(await refusal(keeper), [401, 'invalid'], 'a key kept under two accounts');
    await sql`delete from restore_keys where session_id = ${victimSession}`;
    assert.equal((await restoreBy(keeper)).status, 200);

    // --- Whatever closes a session takes its key (case 89), even already carried to another phone.
    const forgotten = await count('account.restore.refused.forgotten');
    const outMail = `smoke-restore-out-${stamp}@example.com`;
    const out = await signIn(outMail);
    const outPhone = copyOf(await restoreKeyOf(out));
    assert.equal((await as(out.accessToken, 'POST', '/api/auth/logout', { refreshToken: out.refreshToken })).status, 200);
    assert.deepEqual(await refusal(outPhone), [401, 'forgotten'], 'signing out');
    assert.equal(await count('account.restore.refused.forgotten'), forgotten + 1);

    // A sign-out made offline is told later, by the session's own token alone.
    const off = await signIn(outMail);
    const offPhone = await restoreKeyOf(off);
    const toldLater = await postJson('/api/auth/logout', { refreshToken: off.refreshToken });
    assert.deepEqual([toldLater.status, toldLater.json], [200, { ok: true }]);
    assert.equal((await as(off.accessToken, 'GET', '/api/auth/me')).status, 401, 'the session is closed');
    assert.deepEqual(await refusal(offPhone), [401, 'forgotten'], 'a sign-out the server learns late');
    assert.deepEqual((await postJson('/api/auth/logout', { refreshToken: 'not-a-token' })).json, { ok: true }, 'an unknown token says nothing');
    assert.equal((await postJson('/api/auth/logout', {})).status, 401, 'no token at all');

    const here = await signIn(outMail);
    const there = await signIn(outMail);
    const therePhone = await restoreKeyOf(there);
    const herePhone = await restoreKeyOf(here);
    assert.equal((await as(here.accessToken, 'POST', '/api/auth/sessions/close-others')).status, 200);
    assert.deepEqual(await refusal(therePhone), [401, 'forgotten'], '« Déconnecter mes autres appareils »');
    // …and the key of the phone that asked: a copy of it carried to another phone (one lent, one
    // stolen) opens nothing after « everyone else out ». The phone that asked stays in, and is told
    // to make a new key (final review, M17).
    assert.deepEqual(await refusal(copyOf(herePhone)), [401, 'forgotten'], 'the asker\'s own key');
    const hereNext = await postJson('/api/auth/refresh', { refreshToken: here.refreshToken }, android);
    assert.deepEqual([hereNext.status, hereNext.json.restoreKey], [200, false], 'the phone that asked stays in, and makes a new key');
    // With no other session to close, the same: the copy of its key may be on a phone not opened yet.
    const alone = await signIn(`smoke-restore-alone-${stamp}@example.com`);
    const alonePhone = await restoreKeyOf(alone);
    const none = await as(alone.accessToken, 'POST', '/api/auth/sessions/close-others');
    assert.deepEqual([none.status, none.json.closed], [200, 0]);
    assert.deepEqual(await refusal(copyOf(alonePhone)), [401, 'forgotten'], 'no other session, the key forgotten all the same');

    await givePassword(outMail, 'Tigre-du-Bengale-7');
    const changed = await signIn(outMail);
    const changedPhone = await restoreKeyOf(changed);
    const changer = await signIn(outMail);
    const changerPhone = await restoreKeyOf(changer);
    assert.equal((await as(changer.accessToken, 'POST', '/api/auth/password', { password: 'Lion-des-Neiges-8' })).status, 200);
    assert.deepEqual(await refusal(changedPhone), [401, 'forgotten'], 'a password changed');
    assert.deepEqual(await refusal(copyOf(changerPhone)), [401, 'forgotten'], '…and the key of the phone that changed it');

    // A closing that waits behind an opening by the key closes the session that opening made (final
    // review, I2): the opening holds its key's session while it makes the new one; the closing waited
    // for that session, and must not go by the list it read before waiting.
    {
      const { db } = await import('../src/db/index.js');
      const { closeSessions } = await import('../src/lib/closeSessions.js');
      const asker = await signIn(outMail);
      const keyed = await signIn(outMail);
      const [{ id: askerSession }] = await sql`select session_id as id from refresh_tokens where token_hash = ${tokenHash(asker.refreshToken)}`;
      const [{ id: keyedSession }] = await sql`select session_id as id from refresh_tokens where token_hash = ${tokenHash(keyed.refreshToken)}`;
      let release = () => {};
      const held = new Promise<void>((resolve) => { release = resolve; });
      let opened = '';
      let locked = () => {};
      const isLocked = new Promise<void>((resolve) => { locked = resolve; });
      // The opening, as `/restore` does it: its key's session shared, a new session made, then committed.
      const opening = sql.begin(async (held) => {
        const tx = held as unknown as postgres.Sql; // postgres.js types a transaction without its call signature
        await tx`select id from sessions where id = ${keyedSession} for share`;
        [{ id: opened }] = await tx`insert into sessions (user_id, device) values (${asker.userId}, 'android') returning id`;
        locked();
        await held;
      });
      await isLocked;
      const closing = db.transaction((tx) => closeSessions(tx, asker.userId, { except: askerSession, reason: 'session_revoked' }));
      await new Promise((resolve) => setTimeout(resolve, 300)); // the closing is waiting for the shared session
      release();
      await opening;
      const done = await closing;
      done.afterCommit();
      assert.ok(done.closed.includes(opened), 'the session opened meanwhile is closed with the others');
      assert.deepEqual((await sql`select id from sessions where user_id = ${asker.userId}`).map((r) => r.id), [askerSession], 'only the phone that asked stays');
    }

    // …and the other way round: an opening that waits behind « everyone else out » does not open by
    // the asker's key, which that closing forgot while it kept the asker's session.
    {
      const asker = await signIn(`smoke-restore-race-${stamp}@example.com`);
      const askerPhone = await restoreKeyOf(asker);
      const [{ id: askerSession }] = await sql`select session_id as id from refresh_tokens where token_hash = ${tokenHash(asker.refreshToken)}`;
      let release = () => {};
      const held = new Promise<void>((resolve) => { release = resolve; });
      let locked = () => {};
      const isLocked = new Promise<void>((resolve) => { locked = resolve; });
      // The closing, as `closeSessions` does it for the session that stays: held, its keys forgotten.
      const closing = sql.begin(async (held) => {
        const tx = held as unknown as postgres.Sql; // postgres.js types a transaction without its call signature
        await tx`select id from sessions where user_id = ${asker.userId} for update`;
        await tx`delete from restore_keys where session_id = ${askerSession}`;
        locked();
        await held;
      });
      await isLocked;
      const opening = restoreBy(copyOf(askerPhone));
      await new Promise((resolve) => setTimeout(resolve, 400)); // the opening is waiting for the asker's session
      release();
      await closing;
      const late = await opening;
      assert.deepEqual([late.status, late.json.code], [401, 'forgotten'], 'the key the closing forgot opens nothing, though its session stays');
      assert.equal((await sql`select count(*)::int as n from sessions where user_id = ${asker.userId}`)[0].n, 1);
    }

    // A session whose tokens ran out opens nothing, without waiting for the hourly purge.
    const stale = await signIn(outMail);
    const stalePhone = await restoreKeyOf(stale);
    const [{ session_id: staleSession }] = await sql`select session_id from restore_keys where user_id = ${stale.userId} order by created_at desc limit 1`;
    await sql`update refresh_tokens set expires_at = now() - interval '1 minute' where session_id = ${staleSession}`;
    assert.deepEqual(await refusal(stalePhone), [401, 'forgotten'], 'a session that ran out');

    const gone = await signIn(`smoke-restore-gone-${stamp}@example.com`);
    const gonePhone = await restoreKeyOf(gone);
    assert.equal((await as(gone.accessToken, 'DELETE', '/api/auth/account')).status, 200);
    assert.deepEqual(await refusal(gonePhone), [401, 'forgotten'], 'an account deleted');

    // --- An account without an identity: opened only on a phone that has its copy or its mark
    // (principle 7), and it then gets a key of its own (principle 4).
    const notHere = await count('account.restore.refused.not_here');
    const quiet = await invisible();
    const quietPhone = await restoreKeyOf(quiet.json);
    assert.deepEqual(await refusal(copyOf(quietPhone)), [409, 'not_here'], 'a phone that names no account it holds');
    assert.deepEqual(await refusal(copyOf(quietPhone), { holds: [randomUUID()] }), [409, 'not_here'], 'or names another');
    assert.equal(await count('account.restore.refused.not_here'), notHere + 2);
    const mine = randomBytes(32).toString('base64url');
    const quietRequest = randomUUID();
    await sql`update users set last_seen_at = now() - interval '40 days' where id = ${quiet.id}`;
    const invisibles = await count('account.restored.invisible');
    const entered = await restoreBy(copyOf(quietPhone), { holds: [randomUUID(), quiet.id], key: mine, requestId: quietRequest });
    assert.deepEqual([entered.status, entered.json.userId, entered.json.kind, entered.json.restoreKey], [200, quiet.id, 'invisible', false], JSON.stringify(entered.json));
    assert.ok((await sql`select last_seen_at > now() - interval '1 minute' as recent from users where id = ${quiet.id}`)[0].recent, 'opening by the restore key is a contact: the erasure clocks start again');
    assert.equal((await restoreBy(copyOf(quietPhone), { holds: [quiet.id], key: mine, requestId: quietRequest })).status, 200, 'the same request again');
    assert.equal((await sql`select count(*)::int as n from account_keys where user_id = ${quiet.id}`)[0].n, 2, 'its first key, and the one this phone drew — once');
    assert.equal(await count('account.restored.invisible'), invisibles + 1);
    assert.equal((await postJson('/api/auth/key', { id: quiet.id, key: mine })).status, 200, 'the key the phone drew reopens the account');
    const keyless = await postJson('/api/auth/restore', { response: JSON.parse(copyOf(quietPhone).get(JSON.stringify((await postJson('/api/auth/restore/options', {}, android)).json.options))!), requestId: randomUUID(), holds: [quiet.id] }, android);
    assert.deepEqual([keyless.status, keyless.json.code], [409, 'key_needed'], 'never an account without an identity opened on a phone that would hold no key for it');

    // An identity given from another device closes this phone's session, and its key with it.
    const fromElsewhere = await postJson('/api/auth/key', { id: quiet.id, key: quiet.key }, android);
    const quietMail = `smoke-restore-quiet-${stamp}@example.com`;
    await knownCode(quietMail, '123456');
    const proof = await as(fromElsewhere.json.accessToken, 'POST', '/api/auth/identity/prove', { email: quietMail, code: '123456', requestId: randomUUID() });
    assert.equal(proof.status, 200, JSON.stringify(proof.json));
    assert.equal((await as(fromElsewhere.json.accessToken, 'POST', '/api/auth/attach', { token: proof.json.token })).status, 200);
    assert.deepEqual(await refusal(quietPhone, { holds: [quiet.id] }), [401, 'forgotten'], 'an identity given from another device');

    // A phone that reopens its account by the key and names the session it held: replaced, key and all.
    const reopened = await invisible();
    const reopenedPhone = await restoreKeyOf(reopened.json);
    assert.equal((await postJson('/api/auth/key', { id: reopened.id, key: reopened.key, previous: reopened.json.refreshToken }, android)).status, 200);
    assert.deepEqual(await refusal(reopenedPhone, { holds: [reopened.id], key: mine }), [401, 'forgotten'], 'a session replaced by the account key');

    // Two accounts without an identity joined by the key: the one that goes takes its sessions.
    const from = await invisible();
    const into = await invisible();
    const fromPhone = await restoreKeyOf(from.json);
    const joinedByKey = await postJson('/api/auth/keys/join', { from: { id: from.id, key: from.key }, into: { id: into.id, key: into.key }, requestId: randomUUID() }, android);
    assert.deepEqual([joinedByKey.status, joinedByKey.json.restoreKey], [200, false], `/keys/join: ${JSON.stringify(joinedByKey.json)}`);
    assert.deepEqual(await refusal(fromPhone, { holds: [from.id, into.id], key: mine }), [401, 'forgotten'], 'two accounts joined by the key');

    // An account joined into one that has an identity.
    const joinMail = `smoke-restore-join-${stamp}@example.com`;
    await signIn(joinMail);
    const joiner = await invisible();
    const joinerPhone = await restoreKeyOf(joiner.json);
    await knownCode(joinMail, '123456');
    const exists = await as(joiner.json.accessToken, 'POST', '/api/auth/identity/prove', { email: joinMail, code: '123456', requestId: randomUUID() });
    assert.equal(exists.json.exists, true, JSON.stringify(exists.json));
    const joined = await as(joiner.json.accessToken, 'POST', '/api/auth/join', { token: exists.json.token, requestId: randomUUID(), key: joiner.key });
    assert.deepEqual([joined.status, joined.json.restoreKey], [200, false], `/join: ${JSON.stringify(joined.json)}`);
    assert.deepEqual(await refusal(joinerPhone, { holds: [joiner.id], key: mine }), [401, 'forgotten'], 'an account joined into another');

    // Opening by a key has the budget of the account keys (per network), not the one of making a key.
    const net = someNet();
    let limited = 0;
    for (let i = 0; i < 125 && limited === 0; i++) {
      if ((await postJson('/api/auth/restore/options', {}, android, net)).status === 429) limited = i;
    }
    assert.ok(limited >= 100 && limited <= 120, `limited after ${limited} questions`);
    assert.equal((await postJson('/api/auth/restore', { response: {}, requestId: randomUUID() }, android, net)).status, 429, 'the opening shares it');
    assert.equal((await postJson('/api/auth/restore-key/options', {}, android, net)).status, 401, 'making a key does not');
    // A sign-out told by a refresh token alone has a budget of its own (30 a quarter of an hour, per
    // network): it never spends the one of the account keys, and a sign-out with its access token —
    // the only one apps before this lot make — is not counted at all.
    const outNet = someNet();
    let outLimited = 0;
    for (let i = 0; i < 40 && outLimited === 0; i++) {
      if ((await postJson('/api/auth/logout', { refreshToken: 'not-a-token' }, {}, outNet)).status === 429) outLimited = i;
    }
    assert.ok(outLimited >= 25 && outLimited <= 30, `sign-outs limited after ${outLimited}`);
    assert.notEqual((await postJson('/api/auth/key', { id: randomUUID(), key: randomBytes(32).toString('base64url') }, {}, outNet)).status, 429, 'the account keys\' budget is untouched');
    const stillOut = await signIn(outMail);
    const signed = await fetch(`${BASE}/api/auth/logout`, { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${stillOut.accessToken}`, 'X-Forwarded-For': outNet }, body: JSON.stringify({ refreshToken: stillOut.refreshToken }) });
    assert.equal(signed.status, 200, 'a sign-out with its access token is never limited');

    await sql`delete from users where email in ${sql([mail, sharedMail, outMail, joinMail, quietMail, `smoke-restore-victim-${stamp}@example.com`, `smoke-restore-g-${stamp}@example.com`, `smoke-restore-alone-${stamp}@example.com`, `smoke-restore-race-${stamp}@example.com`])}`;
    await sql`delete from users where id in ${sql([told.id, copied.json.userId, reopened.id, into.id, quiet.id])}`;
    await sql`delete from deleted_accounts where user_id in ${sql([gone.userId, from.id, joiner.id])}`;
    await sql`delete from restore_challenges`;
  }

  // --- a sign-in that crosses a closing ------------------------------------------
  // What ends the sessions of an account because its way in changed — a
  // password changed, an identity given (its keys go), an identity taken
  // back, an address changed — must not leave behind a session opened at
  // the same instant by the way in of before. The sign-in checked its proof
  // against the account as it was; it now waits for the account's row, and
  // reads its proof again once it holds it (review of lot 6: « a sign-in
  // racing a closing », older than the lot). Each case holds the closing's
  // transaction open while the sign-in arrives: no luck involved.
  if (sql && envFlag(process.env.OAUTH_TEST_TOKENS, false)) {
    const stamp = Date.now();
    const held = holdOpen;
    const sessionsOf = async (userId: string) => Number((await sql`select count(*)::int as n from sessions where user_id = ${userId}`)[0].n);

    // A password changed: a sign-in with the password of before, already checked, opens nothing.
    const argon2 = (await import('argon2')).default;
    const pwMail = `smoke-race-pw-${stamp}@example.com`;
    const owner = await codeSignIn(pwMail);
    await givePassword(pwMail, 'Tigre-du-Bengale-7');
    const newHash = await argon2.hash('Lion-des-Neiges-8', { type: argon2.argon2id });
    let commit = await held(async (tx) => {
      await tx`update users set password_hash = ${newHash}, password_changed_at = now() where id = ${owner.userId}`;
      await tx`delete from sessions where user_id = ${owner.userId}`;
    });
    let racing = postJson('/api/auth/login', { email: pwMail, password: 'Tigre-du-Bengale-7' });
    await untilALockWaits();
    await commit();
    let late = await racing;
    assert.deepEqual([late.status, late.json.code], [401, 'wrong_password'], `a sign-in with the password of before: ${JSON.stringify(late.json).slice(0, 120)}`);
    assert.equal(await sessionsOf(owner.userId), 0, 'no session left behind the closing');
    assert.equal((await postJson('/api/auth/login', { email: pwMail, password: 'Lion-des-Neiges-8' })).status, 200, 'the new password signs in');

    // An identity given to an account without one (its keys go): a key already checked opens nothing.
    const keyed = await newInvisible();
    commit = await held(async (tx) => {
      await tx`update users set email = ${`smoke-race-key-${stamp}@example.com`}, email_verified = true where id = ${keyed.id}`;
      await tx`delete from account_keys where user_id = ${keyed.id}`;
      await tx`delete from sessions where user_id = ${keyed.id}`;
    });
    racing = postJson('/api/auth/key', { id: keyed.id, key: keyed.key });
    await untilALockWaits();
    await commit();
    late = await racing;
    assert.deepEqual([late.status, late.json.code], [401, 'identity_added'], `a key of before: ${JSON.stringify(late.json).slice(0, 120)}`);
    assert.equal(await sessionsOf(keyed.id), 0);

    // An identity taken back from an account (an address change undone removes what was linked since).
    const token = `test:google:race-${stamp}:smoke-race-g-${stamp}@example.com:true`;
    const linked = await postJson('/api/auth/oauth', { provider: 'google', identityToken: token });
    assert.equal(linked.status, 201, JSON.stringify(linked.json));
    commit = await held(async (tx) => {
      await tx`select id from users where id = ${linked.json.userId} for update`;
      await tx`delete from oauth_accounts where user_id = ${linked.json.userId}`;
      await tx`delete from sessions where user_id = ${linked.json.userId}`;
    });
    racing = postJson('/api/auth/oauth', { provider: 'google', identityToken: token });
    await untilALockWaits();
    await commit();
    late = await racing;
    assert.deepEqual([late.status, late.json.code], [503, 'try_again'], `an identity of before: ${JSON.stringify(late.json).slice(0, 120)}`);
    assert.equal(await sessionsOf(linked.json.userId), 0);

    // An address changed: a code for the address of before, already checked, opens nothing — and is not spent.
    const codeMail = `smoke-race-code-${stamp}@example.com`;
    const mover = await codeSignIn(codeMail);
    await knownCode(codeMail, '123456');
    commit = await held(async (tx) => {
      await tx`update users set email = ${`smoke-race-moved-${stamp}@example.com`} where id = ${mover.userId}`;
      await tx`delete from sessions where user_id = ${mover.userId}`;
    });
    racing = postJson('/api/auth/email/verify', { email: codeMail, code: '123456', requestId: randomUUID() });
    await untilALockWaits();
    await commit();
    late = await racing;
    assert.deepEqual([late.status, late.json.code], [503, 'try_again'], `a code for the address of before: ${JSON.stringify(late.json).slice(0, 120)}`);
    assert.equal(await sessionsOf(mover.userId), 0);
    const [code] = await sql`select used_at from email_codes where address = ${codeMail}`;
    assert.equal(code.used_at, null, 'the code was not spent by the sign-in that opened nothing');

    // The other way round: a sign-in that came first — it holds the account's row and has made its
    // session, not committed yet — is waited for by « Déconnecter mes autres appareils », which then
    // closes that session with the others.
    const asker = await codeSignIn(`smoke-race-first-${stamp}@example.com`);
    let made = '';
    commit = await held(async (tx) => {
      await tx`select id from users where id = ${asker.userId} for update`;
      [{ id: made }] = await tx`insert into sessions (user_id) values (${asker.userId}) returning id`;
    });
    const closing = fetch(`${BASE}/api/auth/sessions/close-others`, { method: 'POST', headers: { Authorization: `Bearer ${asker.accessToken}` } });
    await untilALockWaits();
    await commit();
    assert.equal((await closing).status, 200);
    assert.equal((await sql`select count(*)::int as n from sessions where id = ${made}`)[0].n, 0, 'the session a sign-in was making is closed with the others');
    assert.equal(await sessionsOf(asker.userId), 1, 'only the phone that asked stays');

    // A lost answer asked again while the account's sessions close (review of the out-of-lot batch, I1):
    // the session of that answer went with the others, so the replay is over — it opens nothing.
    const bearer = (token: string, path: string, body: Json) => fetch(`${BASE}${path}`, {
      method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` }, body: JSON.stringify(body),
    }).then(async (r) => ({ status: r.status, json: await r.json() as Json }));
    /**
     * A closing in two steps, as the real one goes: the account's row, then — once the replay waits —
     * the sessions. A replay that took its session's row before the account's would deadlock with it
     * (I1); one that holds the account first waits, then finds its session gone. Resolves to how the
     * closing ended.
     */
    const closeAll = async (userId: string, replay: () => Promise<{ status: number; json: Json }>) => {
      let step = () => {};
      const stepGate = new Promise<void>((resolve) => { step = resolve; });
      let holding = () => {};
      const isHolding = new Promise<void>((resolve) => { holding = resolve; });
      const closing = sql.begin(async (h) => {
        const tx = h as unknown as postgres.Sql;
        await tx`select id from users where id = ${userId} for update`;
        holding();
        await stepGate;
        await tx`delete from sessions where user_id = ${userId}`;
      }).then(() => 'committed', (err) => String(err?.message ?? err));
      await isHolding;
      const answer = replay();
      await untilALockWaits();
      step();
      return { closed: await closing, answer: await answer };
    };
    // … by an e-mail code;
    const replayMail = `smoke-race-replay-${stamp}@example.com`;
    await knownCode(replayMail, '123456');
    const replayId = randomUUID();
    const firstAnswer = await postJson('/api/auth/email/verify', { email: replayMail, code: '123456', requestId: replayId });
    assert.equal(firstAnswer.status, 201, JSON.stringify(firstAnswer.json));
    let crossed = await closeAll(firstAnswer.json.userId, () => postJson('/api/auth/email/verify', { email: replayMail, code: '123456', requestId: replayId }));
    assert.equal(crossed.closed, 'committed', 'the closing is not a deadlock\'s victim');
    assert.deepEqual([crossed.answer.status, crossed.answer.json.code], [400, 'expired'], `a code asked again across a closing: ${JSON.stringify(crossed.answer.json).slice(0, 120)}`);
    assert.equal(await sessionsOf(firstAnswer.json.userId), 0);
    // … by a join into an account by its identity (« Continuer »);
    const joinMail = `smoke-race-join-${stamp}@example.com`;
    const joinOwner = await codeSignIn(joinMail);
    const joiner = await newInvisible();
    await knownCode(joinMail, '123456');
    const joinProof = (await bearer(joiner.json.accessToken, '/api/auth/identity/prove', { email: joinMail, code: '123456', requestId: randomUUID() })).json;
    const joinId = randomUUID();
    const joinedOnce = await bearer(joiner.json.accessToken, '/api/auth/join', { token: joinProof.token, requestId: joinId, key: joiner.key });
    assert.equal(joinedOnce.status, 200, JSON.stringify(joinedOnce.json));
    crossed = await closeAll(joinOwner.userId, () => postJson('/api/auth/join', { requestId: joinId, id: joiner.id, key: joiner.key }));
    assert.equal(crossed.closed, 'committed', 'the closing is not a deadlock\'s victim');
    assert.deepEqual([crossed.answer.status, crossed.answer.json.code], [400, 'expired'], `a join asked again across a closing: ${JSON.stringify(crossed.answer.json).slice(0, 120)}`);
    assert.equal(await sessionsOf(joinOwner.userId), 0);
    // … by a join of two keys, while the account receives an identity (its keys go).
    const keysFrom = await newInvisible();
    const keysInto = await newInvisible();
    const keysId = randomUUID();
    const keysBody = { from: { id: keysFrom.id, key: keysFrom.key }, into: { id: keysInto.id, key: keysInto.key }, requestId: keysId };
    const keysOnce = await postJson('/api/auth/keys/join', keysBody);
    assert.equal(keysOnce.status, 200, JSON.stringify(keysOnce.json));
    commit = await held(async (tx) => {
      await tx`update users set email = ${`smoke-race-keys-${stamp}@example.com`}, email_verified = true where id = ${keysInto.id}`;
      await tx`delete from account_keys where user_id = ${keysInto.id}`;
      await tx`delete from sessions where user_id = ${keysInto.id}`;
    });
    racing = postJson('/api/auth/keys/join', keysBody);
    await untilALockWaits();
    await commit();
    late = await racing;
    assert.deepEqual([late.status, late.json.code], [400, 'invalid_key'], `a keys join asked again across an identity given: ${JSON.stringify(late.json).slice(0, 120)}`);
    assert.equal(await sessionsOf(keysInto.id), 0);

    // An identity linked by a code while the account's address changes: the link, the code and the
    // session are one transaction — refused together, nothing is spent (review, M10).
    const linkMail = `smoke-race-link-${stamp}@example.com`;
    const linkOwner = await codeSignIn(linkMail);
    await knownCode(linkMail, '123456');
    const linkSubject = `race-link-${stamp}`;
    commit = await held(async (tx) => {
      await tx`update users set email = ${`smoke-race-link-moved-${stamp}@example.com`} where id = ${linkOwner.userId}`;
      await tx`delete from sessions where user_id = ${linkOwner.userId}`;
    });
    racing = postJson('/api/auth/oauth/link', { provider: 'google', identityToken: `test:google:${linkSubject}:${linkMail}:true`, code: '123456' });
    await untilALockWaits();
    await commit();
    late = await racing;
    assert.deepEqual([late.status, late.json.code], [503, 'try_again'], `a link by the address of before: ${JSON.stringify(late.json).slice(0, 120)}`);
    assert.equal((await sql`select count(*)::int as n from oauth_accounts where subject = ${linkSubject}`)[0].n, 0, 'no link left');
    assert.equal((await sql`select used_at from email_codes where address = ${linkMail}`)[0]?.used_at ?? null, null, 'the code not spent');
    assert.equal(await sessionsOf(linkOwner.userId), 0);

    // A password sign-in by an address the account loses meanwhile (an address change undone): the
    // password still matches, but not the address it was typed with (review, M9).
    const undoMail = `smoke-race-undo-${stamp}@example.com`;
    const undoOwner = await codeSignIn(undoMail);
    await givePassword(undoMail, 'Tigre-du-Bengale-7');
    commit = await held(async (tx) => {
      await tx`update users set email = ${`smoke-race-undo-back-${stamp}@example.com`} where id = ${undoOwner.userId}`;
      await tx`delete from sessions where user_id = ${undoOwner.userId}`;
    });
    racing = postJson('/api/auth/login', { email: undoMail, password: 'Tigre-du-Bengale-7' });
    await untilALockWaits();
    await commit();
    late = await racing;
    assert.deepEqual([late.status, late.json.code], [401, 'wrong_password'], `a password typed with the address of before: ${JSON.stringify(late.json).slice(0, 120)}`);
    assert.equal(await sessionsOf(undoOwner.userId), 0);

    // A closing holds the account against openings and joins only: a row that merely names the
    // account — a renewal's token, a session another phone opens — never waits for it, so it can
    // never deadlock with it (review, M7).
    {
      const { db: serverDb } = await import('../src/db/index.js');
      const { closeSessions } = await import('../src/lib/closeSessions.js');
      let release = () => {};
      const gate = new Promise<void>((resolve) => { release = resolve; });
      let ready = () => {};
      const isReady = new Promise<void>((resolve) => { ready = resolve; });
      const closing = serverDb.transaction(async (tx) => {
        await closeSessions(tx, undoOwner.userId, { reason: 'session_revoked' });
        ready();
        await gate;
      });
      await isReady;
      const naming = await lockProbe!.begin(async (tx) => {
        const probe = tx as unknown as postgres.Sql;
        await probe`set local lock_timeout = '3s'`;
        return probe`insert into sessions (user_id) values (${undoOwner.userId}) returning id`;
      }).then(() => 'did not wait', (err) => String(err?.message ?? err));
      release();
      await closing;
      assert.equal(naming, 'did not wait', 'a row naming the account is not held up by a closing');
    }

    // Older lock cycles, found by the same review: each request takes its rows in the order of the
    // transaction it can cross — played here by hand, in two steps around the request — so that
    // neither ends as a deadlock's victim.
    /** [first], then — once the request waits on a lock — [second], in one transaction. */
    const crossing = async (first: (tx: postgres.Sql) => Promise<unknown>, second: (tx: postgres.Sql) => Promise<unknown>, request: () => Promise<{ status: number; json: Json }>) => {
      let step = () => {};
      const stepGate = new Promise<void>((resolve) => { step = resolve; });
      let holding = () => {};
      const isHolding = new Promise<void>((resolve) => { holding = resolve; });
      const other = sql.begin(async (h) => {
        const tx = h as unknown as postgres.Sql;
        await first(tx);
        holding();
        await stepGate;
        await second(tx);
      }).then(() => 'committed', (err) => String(err?.message ?? err));
      await isHolding;
      const answer = request();
      await untilALockWaits();
      step();
      return { other: await other, answer: await answer };
    };
    const failedLogin = (address: string) => sql`insert into login_failures (address, failures) values (${address}, 1) on conflict (address) do update set failures = 1`;
    // A code proving the address (`/proof`, `/email/verify`) against a password change: the account first,
    // the count of failed passwords last — never the other way round.
    const cycleMail = `smoke-cycle-pw-${stamp}@example.com`;
    const cycler = await codeSignIn(cycleMail);
    const passwordChange = {
      first: (tx: postgres.Sql) => tx`update users set password_changed_at = now() where id = ${cycler.userId}`,
      second: (tx: postgres.Sql) => tx`delete from login_failures where address = ${cycleMail}`,
    };
    await failedLogin(cycleMail);
    await knownCode(cycleMail, '123456');
    let crossed2 = await crossing(passwordChange.first, passwordChange.second, () => bearer(cycler.accessToken, '/api/auth/proof', { code: '123456' }));
    assert.deepEqual([crossed2.other, crossed2.answer.status], ['committed', 200], `a proof by code across a password change: ${JSON.stringify(crossed2.answer.json).slice(0, 120)}`);
    await failedLogin(cycleMail);
    await knownCode(cycleMail, '123456');
    crossed2 = await crossing(passwordChange.first, passwordChange.second, () => postJson('/api/auth/email/verify', { email: cycleMail, code: '123456', requestId: randomUUID() }));
    assert.deepEqual([crossed2.other, crossed2.answer.status], ['committed', 200], `a sign-in by code across a password change: ${JSON.stringify(crossed2.answer.json).slice(0, 120)}`);
    // A new proof of an identity against the join of the one before (« Continuer »): the phone's proofs
    // first, then the account — as the join takes them.
    const proofMail = `smoke-cycle-proof-${stamp}@example.com`;
    const proofOwner = await codeSignIn(proofMail);
    await sql`update users set email_verified = false where id = ${proofOwner.userId}`; // a proof verifies it: it writes to the account
    const prover = await newInvisible();
    await knownCode(proofMail, '123456');
    const firstProof = await bearer(prover.json.accessToken, '/api/auth/identity/prove', { email: proofMail, code: '123456', requestId: randomUUID() });
    assert.equal(firstProof.status, 200, JSON.stringify(firstProof.json));
    await sql`update users set email_verified = false where id = ${proofOwner.userId}`;
    await knownCode(proofMail, '654321');
    crossed2 = await crossing(
      (tx) => tx`select id from identity_proofs where from_user_id = ${prover.id} and used_at is null for update`,
      (tx) => tx`select id from users where id in ${sql([prover.id, proofOwner.userId])} order by id for update`,
      () => bearer(prover.json.accessToken, '/api/auth/identity/prove', { email: proofMail, code: '654321', requestId: randomUUID() }),
    );
    assert.deepEqual([crossed2.other, crossed2.answer.status], ['committed', 200], `a proof across the join of the one before: ${JSON.stringify(crossed2.answer.json).slice(0, 120)}`);
    // An address change asked again while the account merge it offered runs: the account's proofs first,
    // then the accounts — as the merge takes them.
    const mergeMail = `smoke-cycle-merge-${stamp}@example.com`;
    const mergeHolder = await codeSignIn(mergeMail);
    const [fullPage] = await sql`insert into pages (user_id, title) values (${mergeHolder.userId}, 'Plein') returning id`;
    await sql`insert into cells (page_id, year, month, day, color) values (${fullPage.id}, 2026, 1, 1, '#AAAAAA')`; // a point: offered, not absorbed
    const mergeAsker = await codeSignIn(`smoke-cycle-asker-${stamp}@example.com`);
    await knownCode(mergeMail, '123456');
    const offered = await bearer(mergeAsker.accessToken, '/api/auth/email/change', { newEmail: mergeMail, newCode: '123456' });
    assert.deepEqual([offered.status, offered.json.code], [409, 'account_exists'], JSON.stringify(offered.json));
    await knownCode(mergeMail, '654321');
    crossed2 = await crossing(
      (tx) => tx`select id from identity_proofs where from_user_id = ${mergeAsker.userId} and used_at is null for update`,
      (tx) => tx`select id from users where id in ${sql([mergeAsker.userId, mergeHolder.userId])} order by id for update`,
      () => bearer(mergeAsker.accessToken, '/api/auth/email/change', { newEmail: mergeMail, newCode: '654321' }),
    );
    assert.deepEqual([crossed2.other, crossed2.answer.status], ['committed', 409], `an address change across the merge it offered: ${JSON.stringify(crossed2.answer.json).slice(0, 120)}`);
    // An account deleted while a code of its address is being checked again: the codes of the account
    // first, then the account — as the code's check takes them.
    const goneMail = `smoke-cycle-gone-${stamp}@example.com`;
    const goner = await codeSignIn(goneMail); // its code row now names the account
    crossed2 = await crossing(
      (tx) => tx`select address from email_codes where address = ${goneMail} for update`,
      (tx) => tx`select id from users where id = ${goner.userId} for no key update`,
      () => fetch(`${BASE}/api/auth/account`, { method: 'DELETE', headers: { Authorization: `Bearer ${goner.accessToken}` } })
        .then(async (r) => ({ status: r.status, json: await r.json().catch(() => null) as Json })),
    );
    assert.deepEqual([crossed2.other, crossed2.answer.status], ['committed', 200], `an account deleted across a code's check: ${JSON.stringify(crossed2.answer.json).slice(0, 120)}`);

    // And nothing changes for a sign-in that crosses nothing: each of the four ways in still opens.
    assert.equal((await postJson('/api/auth/login', { email: pwMail, password: 'Lion-des-Neiges-8' })).status, 200);
    const plain = await newInvisible();
    assert.equal((await postJson('/api/auth/key', { id: plain.id, key: plain.key })).status, 200);

    await sql`delete from users where id in ${sql([owner.userId, keyed.id, linked.json.userId, mover.userId, plain.id, asker.userId, firstAnswer.json.userId, joinOwner.userId, keysInto.id, keysFrom.id, joiner.id, linkOwner.userId, undoOwner.userId, cycler.userId, proofOwner.userId, prover.id, mergeHolder.userId, mergeAsker.userId])}`;
    await sql`delete from login_failures where address = ${cycleMail}`;
    await sql`delete from email_codes where address = ${linkMail}`;
    await sql`delete from email_codes where address in ${sql([pwMail, codeMail])}`;
  }

  // --- chantier 5, lot 2: the rhythm's subject ---------------------------------
  {
    const owner = await newInvisible();
    const ownerCall = (method: string, path: string, body?: Json) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${owner.json.accessToken}` }, body: body === undefined ? undefined : JSON.stringify(body),
    }).then(async (r) => ({ status: r.status, json: await r.json().catch(() => null) as Json }));
    const send = async (kind: string, data: Json) => {
      const r = await ownerCall('POST', '/api/sync/mutations', { mutations: [{ id: randomUUID(), kind, waited: false, base: null, data }] });
      assert.equal(r.status, 200, JSON.stringify(r.json));
      return r.json.results[0];
    };
    const subjectOf = async (id: string) => (await ownerCall('GET', '/api/sync?since=0')).json.pages.find((p: Json) => p.id === id).rhythmLegendId;
    const pageId = randomUUID();
    const strong = randomUUID();
    const light = randomUUID();
    assert.equal((await send('page.create', {
      id: pageId, title: 'Migraine', cadence: 'occasional', scale: true, rhythmLegendId: light,
      legends: [{ id: strong, color: '#AA0000', label: 'Forte' }, { id: light, color: '#FFAAAA', label: 'Légère' }],
    })).status, 'applied');
    assert.equal(await subjectOf(pageId), light, 'made with its subject');
    assert.equal((await send('page.settings', { id: pageId, rhythmLegendId: strong })).status, 'applied');
    assert.equal(await subjectOf(pageId), strong, 'changed');
    assert.equal((await send('page.settings', { id: pageId, rhythmLegendId: randomUUID() })).status, 'applied');
    assert.equal(await subjectOf(pageId), null, 'a legend not its own: the default subject');
    await send('page.settings', { id: pageId, rhythmLegendId: light });
    assert.equal((await send('legend.delete', { id: light })).status, 'applied');
    assert.equal(await subjectOf(pageId), null, 'its legend deleted: emptied');
    assert.equal((await send('page.update', { id: pageId, title: 'Migraines' })).status, 'applied');
    await send('page.settings', { id: pageId, rhythmLegendId: strong });
    assert.equal((await send('page.update', { id: pageId, title: 'Migraine' })).status, 'applied');
    assert.equal(await subjectOf(pageId), strong, 'a 1.4.0-shaped update keeps it');
    // A 1.4.0 app deletes its legends by REST: the subject goes too (review of the plan).
    assert.equal((await ownerCall('DELETE', `/api/legends/${strong}`)).status, 200);
    assert.equal(await subjectOf(pageId), null, 'deleted by REST: emptied');
    console.log('smoke: chantier 5 lot 2, the rhythm\'s subject: OK');
  }

  // --- chantier 5, lot 1: every tracker and legend carries its settings ------
  {
    const owner = await newInvisible();
    const ownerCall = (method: string, path: string, body?: Json) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${owner.json.accessToken}` }, body: body === undefined ? undefined : JSON.stringify(body),
    }).then(async (r) => ({ status: r.status, json: await r.json().catch(() => null) as Json }));
    const pageId = randomUUID();
    const legendId = randomUUID();
    const sent = await ownerCall('POST', '/api/sync/mutations', { mutations: [
      { id: randomUUID(), kind: 'page.create', waited: false, base: null, data: { id: pageId, title: 'Pilule', legends: [{ id: legendId, color: '#AAAAAA', label: 'Prise' }] } },
    ] });
    assert.equal(sent.status, 200, JSON.stringify(sent.json));
    const read = (await ownerCall('GET', '/api/sync?since=0')).json;
    const page = read.pages.find((p: Json) => p.id === pageId);
    assert.deepEqual(
      [page.cadence, page.scale, page.reminder, page.template, page.templateForm, page.estimate, page.fillConfirmedAt],
      [null, null, 'evening', null, null, false, null],
      'a tracker never asked: no cadence, no order, the evening reminder',
    );
    const legend = read.legends.find((l: Json) => l.id === legendId);
    assert.deepEqual([legend.inScale, legend.nothing, legend.templateSlot], [true, false, null]);
    const boot = (await ownerCall('GET', '/api/bootstrap')).json;
    const bootLegend = Object.values(boot.legends as Record<string, Json[]>).flat().find((l: Json) => l.id === legendId)
      ?? (boot.legends as Json[]).find?.((l: Json) => l.id === legendId);
    assert.deepEqual([bootLegend?.inScale, bootLegend?.nothing, bootLegend?.templateSlot], [true, false, null], `the bootstrap too: ${JSON.stringify(bootLegend)}`);
    // The new app creates a tracker from a template with its settings, then changes them (chantier 5).
    const send = async (kind: string, data: Json) => {
      const r = await ownerCall('POST', '/api/sync/mutations', { mutations: [{ id: randomUUID(), kind, waited: false, base: null, data }] });
      assert.equal(r.status, 200, JSON.stringify(r.json));
      return r.json.results[0];
    };
    const countOf = async (kind: string) => sql ? Number((await sql`select coalesce(sum(count), 0)::int as n from sync_stats where kind = ${kind}`)[0].n) : 0;
    const cyclesBefore = await countOf('tracker.created.template.cycle');
    const withoutConsentBefore = await countOf('tracker.cycle_without_consent');
    const cycleId = randomUUID();
    const heavy = randomUUID();
    const light = randomUUID();
    assert.equal((await send('page.create', {
      id: cycleId, title: 'Cycle', cadence: 'occasional', scale: true, reminder: 'none', template: 'cycle', templateForm: 'new', estimate: true,
      legends: [
        { id: heavy, color: '#A61E4D', label: 'Abondantes', inScale: true, nothing: false, templateSlot: 0 },
        { id: light, color: '#FAA2C1', label: 'Légères', templateSlot: 2 },
      ],
    })).status, 'applied');
    let back = (await ownerCall('GET', '/api/sync?since=0')).json;
    const cycle = back.pages.find((p: Json) => p.id === cycleId);
    assert.deepEqual([cycle.cadence, cycle.scale, cycle.reminder, cycle.template, cycle.templateForm, cycle.estimate], ['occasional', true, 'none', 'cycle', 'new', true]);
    assert.deepEqual(back.legends.filter((l: Json) => l.pageId === cycleId).map((l: Json) => [l.label, l.inScale, l.nothing, l.templateSlot]),
      [['Abondantes', true, false, 0], ['Légères', true, false, 2]]);
    // Never counted by template: a Cycle's health data serve the person alone (open points, 2026-12-08);
    // one without its consent is counted, so that a path that forgot it shows.
    if (sql) assert.equal(await countOf('tracker.created.template.cycle'), cyclesBefore, 'a Cycle is never counted by template');
    if (sql) assert.equal(await countOf('tracker.cycle_without_consent'), withoutConsentBefore + 1, 'one sent without its consent is');
    assert.equal(cycle.healthConsentAt, null, 'and it has no consent date');
    // With its consent: the server's clock for a fresh one, the phone's date for one it already holds.
    {
      const fresh = randomUUID();
      const sentAgain = randomUUID();
      const t0 = Date.now();
      assert.equal((await send('page.create', { id: fresh, title: 'Cycle', template: 'cycle', templateForm: 'new', healthConsent: true })).status, 'applied');
      assert.equal((await send('page.create', { id: sentAgain, title: 'Cycle', template: 'cycle', templateForm: 'new', healthConsent: true, healthConsentAt: '2026-12-02T08:15:00.000Z' })).status, 'rejected', 'a free account full');
      const pulled = (await ownerCall('GET', '/api/sync?since=0')).json.pages.find((p: Json) => p.id === fresh);
      const at = Date.parse(pulled.healthConsentAt);
      assert.ok(at >= t0 - 5_000 && at <= Date.now() + 5_000, `the server's clock: ${pulled.healthConsentAt}`);
      if (sql) {
        await sql`delete from pages where id = ${fresh}`;
        assert.equal((await send('page.create', { id: sentAgain, title: 'Cycle', template: 'cycle', templateForm: 'new', healthConsent: true, healthConsentAt: '2026-12-02T08:15:00.000Z' })).status, 'applied');
        assert.equal(new Date((await sql`select health_consent_at from pages where id = ${sentAgain}`)[0].health_consent_at).toISOString(), '2026-12-02T08:15:00.000Z', 'the date it already held');
        await sql`delete from pages where id = ${sentAgain}`;
        assert.equal(await countOf('tracker.cycle_without_consent'), withoutConsentBefore + 1, 'neither counted as without consent');
      }
    }
    if (sql) assert.equal((await sql`select count(*)::int as n from events where user_id = ${owner.id} and name like '%cycle%'`)[0].n, 0, 'never an event of the account naming it');

    const before = sql ? (await sql`select edit_rev, content_rev from pages where id = ${cycleId}`)[0] : null;
    assert.equal((await send('page.settings', { id: cycleId, reminder: 'evening', fillConfirmed: true })).status, 'applied');
    if (sql) {
      const [after] = await sql`select reminder, edit_rev, content_rev, fill_confirmed_at from pages where id = ${cycleId}`;
      assert.equal(after.reminder, 'evening');
      assert.ok(Number(after.edit_rev) > Number(before!.edit_rev), 'its editRev moved');
      assert.equal(Number(after.content_rev), Number(before!.content_rev), 'not its content');
      assert.ok(after.fill_confirmed_at !== null, 'its cadence confirmed');
    }
    assert.equal((await send('legend.settings', { id: light, inScale: false })).status, 'applied');
    back = (await ownerCall('GET', '/api/sync?since=0')).json;
    assert.equal(back.legends.find((l: Json) => l.id === light).inScale, false, 'a colour put apart');

    // Two identical colours (made before the editor forbade them): recolouring one leaves the days alone.
    if (sql) {
      const twinsPage = randomUUID();
      const first = randomUUID();
      const second = randomUUID();
      await send('page.create', { id: twinsPage, title: 'Sport', legends: [{ id: first, color: '#AAAAAA', label: 'Course' }, { id: second, color: '#AAAAAA', label: 'Muscu' }] });
      await send('cell.set', { pageId: twinsPage, year: 2026, month: 3, day: 1, color: '#AAAAAA', comment: null });
      // The days count as the first legend's: recolouring it carries them (final review, M4)…
      await send('legend.update', { id: first, color: '#CCCCCC' });
      assert.equal((await sql`select color from cells where page_id = ${twinsPage}`)[0].color, '#CCCCCC', 'the first legend takes its days along');
      // …recolouring a later one that shares the first's colour leaves them.
      const third = randomUUID();
      await send('legend.create', { id: third, pageId: twinsPage, color: '#CCCCCC', label: 'Yoga' });
      await send('legend.update', { id: third, color: '#DDDDDD' });
      assert.equal((await sql`select color from cells where page_id = ${twinsPage}`)[0].color, '#CCCCCC', 'the day stays the first legend\'s');
      await send('legend.update', { id: second, color: '#BBBBBB' });
      assert.equal((await sql`select color from cells where page_id = ${twinsPage}`)[0].color, '#CCCCCC', 'nothing of the second\'s');
      await sql`delete from pages where id in (${twinsPage}, ${cycleId})`; // a free account: room for the next trackers
    }

    // A copy of the phone's trackers (no account on this phone, or a join) keeps their settings.
    {
      const copyPage = randomUUID();
      const copied = await postJson('/api/auth/copy', {
        id: randomUUID(), key: randomBytes(32).toString('base64url'), origin: randomUUID(),
        pages: [{
          id: copyPage, title: 'Cycle', cadence: 'occasional', scale: true, reminder: 'none', template: 'cycle', templateForm: 'new', estimate: true, fillConfirmed: true,
          healthConsent: true, healthConsentAt: '2026-12-02T08:15:00.000Z',
          legends: [{ id: randomUUID(), color: '#A61E4D', label: 'Abondantes', inScale: true, nothing: false, templateSlot: 0 },
            { id: randomUUID(), color: '#AAAAAA', label: 'Spotting', inScale: false }],
          cells: [],
        }],
      });
      assert.equal(copied.status, 201, JSON.stringify(copied.json));
      const got = await fetch(`${BASE}/api/sync?since=0`, { headers: { Authorization: `Bearer ${copied.json.accessToken}` } }).then((r) => r.json()) as Json;
      const cp = got.pages.find((p: Json) => p.id === copyPage);
      assert.deepEqual([cp.cadence, cp.scale, cp.reminder, cp.template, cp.templateForm, cp.estimate, cp.fillConfirmedAt !== null], ['occasional', true, 'none', 'cycle', 'new', true, true]);
      assert.equal(new Date(cp.healthConsentAt).toISOString(), '2026-12-02T08:15:00.000Z', 'its consent, at the date the phone held');
      assert.deepEqual(got.legends.map((l: Json) => [l.label, l.inScale, l.nothing, l.templateSlot]), [['Abondantes', true, false, 0], ['Spotting', false, false, null]]);
      if (sql) await sql`delete from users where id = ${copied.json.userId}`;
    }

    // An app 1.4.0's first tracker, from its Sport template (old labels, in French): recognised at creation.
    const made = await ownerCall('POST', '/api/pages', {
      title: 'Mon sport', clientId: randomUUID(),
      legends: ['Fait', 'Presque', 'Un peu', 'Repos', 'Malade'].map((label, i) => ({ color: ['#51CF66', '#8CE99A', '#FFD8A8', '#74C0FC', '#FFA8A8'][i], label })),
    });
    assert.equal(made.status, 201, JSON.stringify(made.json));
    assert.deepEqual([made.json.cadence, made.json.scale, made.json.reminder, made.json.template, made.json.templateForm], ['daily', true, 'evening', 'exercise', 'old']);
    assert.deepEqual(made.json.legends.map((l: Json) => [l.label, l.inScale, l.nothing, l.templateSlot]), [
      ['Fait', true, false, 0], ['Presque', true, false, 1], ['Un peu', true, false, 2], ['Repos', false, true, 3], ['Malade', false, false, 4],
    ]);
    // Its « + »: a title only, legends later — never asked (CONFIRMATION 19).
    const plus = await ownerCall('POST', '/api/pages', { title: 'Lecture' });
    assert.deepEqual([plus.status, plus.json.cadence, plus.json.template], [201, null, null]);

    if (sql) {
      // The trackers made before: recognised once, by a job that a restart resumes and a second run leaves alone.
      const { recognizeExisting } = await import('../src/lib/recognize.js');
      const job = `recognize_smoke_${Date.now()}`;
      const [old] = await sql`insert into pages (user_id, title) values (${owner.id}, 'Sleep') returning id`;
      for (const [i, label] of ['8 h+', '7–8 h', '6–7 h', '5–6 h', '< 5 h'].entries()) {
        await sql`insert into legends (page_id, color, label, position) values (${old.id}, '#1864AB', ${label}, ${i})`;
      }
      const [stranger] = await sql`insert into pages (user_id, title) values (${owner.id}, 'Pilule') returning id`;
      await sql`insert into legends (page_id, color, label, position) values (${stranger.id}, '#AAAAAA', 'Prise', 0), (${stranger.id}, '#BBBBBB', 'Oubliée', 1)`;
      await sql`insert into server_jobs (name, started_at) values (${job}, now() + interval '1 second')`; // a job begun, not finished
      const revBefore = Number((await sql`select rev from users where id = ${owner.id}`)[0].rev);
      const first = await recognizeExisting(job);
      assert.ok(first && first.recognized >= 1, JSON.stringify(first));
      const [sleep] = await sql`select cadence, scale, reminder, template, template_form, rev, edit_rev from pages where id = ${old.id}`;
      assert.deepEqual([sleep.cadence, sleep.scale, sleep.reminder, sleep.template, sleep.template_form], ['daily', true, 'morning', 'sleep', 'old'], 'a Sleep reminds in the morning');
      assert.ok(Number(sleep.rev) > revBefore, 'its rev moved: every phone reads it');
      assert.equal((await sql`select cadence from pages where id = ${stranger.id}`)[0].cadence, null, 'not a template: never asked');
      await sql`update pages set cadence = null, template = null where id = ${old.id}`;
      assert.equal(await recognizeExisting(job), null, 'done: nothing again');
      assert.equal((await sql`select cadence from pages where id = ${old.id}`)[0].cadence, null);
      await sql`delete from server_jobs where name = ${job}`;
      // A tracker the person already answered keeps their answer, even with a template's labels.
      const { applyRecognition } = await import('../src/lib/recognize.js');
      const { db: serverDb } = await import('../src/db/index.js');
      const [asked] = await sql`insert into pages (user_id, title, cadence) values (${owner.id}, 'Humeur', 'occasional') returning id`;
      for (const [i, label] of ['Génial', 'Super', 'Bien', 'Bof', 'Mou'].entries()) {
        await sql`insert into legends (page_id, color, label, position) values (${asked.id}, '#FFEC99', ${label}, ${i})`;
      }
      assert.equal(await serverDb.transaction((tx) => applyRecognition(tx, owner.id, asked.id)), false);
      assert.deepEqual({ ...(await sql`select cadence, template from pages where id = ${asked.id}`)[0] }, { cadence: 'occasional', template: null });
      // …so does one whose order, reminder or cadence's confirmation was set, its cadence still never asked (final review, M5).
      for (const [column, value] of [['scale', false], ['reminder', 'morning'], ['fill_confirmed_at', new Date()]] as const) {
        await sql`update pages set cadence = null, scale = null, reminder = 'evening', fill_confirmed_at = null where id = ${asked.id}`;
        await sql`update pages set ${sql(column)} = ${value} where id = ${asked.id}`;
        assert.equal(await serverDb.transaction((tx) => applyRecognition(tx, owner.id, asked.id)), false, column);
        assert.equal((await sql`select template from pages where id = ${asked.id}`)[0].template, null, column);
      }
      await sql`delete from pages where id = ${asked.id}`;
    }
    if (sql) await sql`delete from users where id = ${owner.id}`;
  }

  // --- chantier 4: the account's creation date, for the reminders ----------
  // (never a reminder on the day the account was made, spec « Le rappel », 4).
  {
    const before = Date.now();
    const owner = await newInvisible();
    const created = Date.parse(owner.json.createdAt);
    assert.ok(Number.isFinite(created) && Math.abs(created - before) < 60_000, `the session answer: ${owner.json.createdAt}`);
    const me = await fetch(`${BASE}/api/auth/me`, { headers: { Authorization: `Bearer ${owner.json.accessToken}` } }).then((r) => r.json()) as Json;
    assert.equal(me.createdAt, owner.json.createdAt, '/me says the same day');
    if (sql) await sql`delete from users where id = ${owner.id}`;
  }

  // --- validation, as it was before zod 4 (2026-12-07) -------------------------
  // The dependency was raised for a security advisory; what the routes accept
  // must not move with it. A refusal still lists what is wrong; an id is any
  // 8-4-4-4-12 hexadecimal, as it always was (zod 4's own `uuid` also checks
  // the variant bits: `guid` is the check of before); an address is trimmed
  // then checked; a text's length counts UTF-16 units, not code points
  // (`text()`); and an integer no number column could hold is now a 400
  // instead of a 500.
  {
    const refused = await postJson('/api/auth/copy/status', { id: 'not-an-id' });
    assert.equal(refused.status, 400);
    assert.equal(refused.json.error, 'Invalid data');
    assert.ok(Array.isArray(refused.json.details) && refused.json.details.length === 1, JSON.stringify(refused.json));
    assert.deepEqual([refused.json.details[0].path, typeof refused.json.details[0].message], [['id'], 'string']);
    for (const id of ['00000000-0000-0000-0000-000000000000', '11111111-1111-1111-1111-111111111111', '3F2504E0-4F89-41D3-7A0C-0305E82C3301']) {
      const known = await postJson('/api/auth/copy/status', { id });
      assert.deepEqual([known.status, known.json.state], [200, 'unknown'], `an id of any version or variant: ${id}`);
    }
    for (const id of ['3f2504e04f8941d39a0c0305e82c3301', '{3f2504e0-4f89-41d3-9a0c-0305e82c3301}', ' 3f2504e0-4f89-41d3-9a0c-0305e82c3301']) {
      assert.equal((await postJson('/api/auth/copy/status', { id })).status, 400, `not an id: ${id}`);
    }
    assert.equal((await postJson('/api/auth/email/code', { email: '  Padded@Example.com  ' })).status, 200, 'an address is trimmed before it is checked');
    for (const email of ['a@b', 'a b@example.com', 'a..b@example.com', 'é@example.com', '']) {
      assert.equal((await postJson('/api/auth/email/code', { email })).status, 400, `not an address: ${email}`);
    }
    // A length counts UTF-16 units, as the app counts it: 18 emoji are 36, past a title's 35.
    const emoji = '\u{1F600}';
    const writer = await newInvisible();
    const titled = async (title: string) => {
      const r = await fetch(`${BASE}/api/pages`, {
        method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${writer.json.accessToken}` }, body: JSON.stringify({ title }),
      });
      return { status: r.status, json: await r.json() as Json };
    };
    assert.equal((await titled(emoji.repeat(18))).status, 400, 'a title of 36 UTF-16 units is refused');
    const fits = await titled(emoji.repeat(17) + 'a');
    assert.equal(fits.status, 201, `a title of 35 units is kept: ${JSON.stringify(fits.json)}`);
    assert.equal(fits.json.title, emoji.repeat(17) + 'a');
    if (sql) await sql`delete from users where id = ${writer.id}`;
    const huge = await call('POST', '/api/pages', { title: 'Trop', position: 2 ** 53 });
    assert.equal(huge.status, 400, `an integer past the safe range is refused, not passed to the database: ${JSON.stringify(huge.json)}`);
    if (sql) await sql`delete from email_codes where address = 'padded@example.com'`;
  }

  // --- lot 6, switched off: a server started with RESTORE_KEYS=off ------------
  // (not the server under test: give its address in SMOKE_RESTORE_OFF_BASE.)
  // The four routes are not there, and an Android is no longer told anything.
  if (process.env.SMOKE_RESTORE_OFF_BASE) {
    const off = process.env.SMOKE_RESTORE_OFF_BASE;
    const post = async (path: string, body: unknown, headers: Record<string, string> = {}) => {
      const res = await fetch(`${off}${path}`, { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': someNet(), 'X-Device': 'android', ...headers }, body: JSON.stringify(body) });
      return { status: res.status, json: await res.json().catch(() => null) as Json };
    };
    const account = { id: randomUUID(), key: randomBytes(32).toString('base64url') };
    const born = await post('/api/auth/invisible', account);
    assert.equal(born.status, 201, JSON.stringify(born.json));
    assert.equal('restoreKey' in born.json, false, 'switched off: an Android is told nothing, and makes no key');
    assert.equal('restoreKey' in (await post('/api/auth/refresh', { refreshToken: born.json.refreshToken })).json, false);
    const bearer = { Authorization: `Bearer ${born.json.accessToken}` };
    assert.deepEqual([
      (await post('/api/auth/restore-key/options', {}, bearer)).status,
      (await post('/api/auth/restore-key', { response: {} }, bearer)).status,
      (await post('/api/auth/restore/options', {})).status,
      (await post('/api/auth/restore', { response: {}, requestId: randomUUID() })).status,
    ], [404, 404, 404, 404], 'the four routes answer as if they were not there');
    await fetch(`${off}/api/auth/account`, { method: 'DELETE', headers: bearer });
    console.log('smoke: the restore key switched off — OK');
  }

  // --- open points, 2026-12-08: a server started with RESTORE_KEYS_INVISIBLE=off ---
  // (not the server under test: give its address in SMOKE_RESTORE_INVISIBLE_OFF_BASE;
  // the same database.) An account without an identity is told nothing, makes no new
  // key, and one it made before opens nothing — answered « not here », counted apart;
  // an attached account goes on as before.
  if (process.env.SMOKE_RESTORE_INVISIBLE_OFF_BASE && sql) {
    const off = process.env.SMOKE_RESTORE_INVISIBLE_OFF_BASE;
    const post = async (path: string, body: unknown, headers: Record<string, string> = {}) => {
      const res = await fetch(`${off}${path}`, { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': someNet(), 'X-Device': 'android', ...headers }, body: JSON.stringify(body) });
      return { status: res.status, json: await res.json().catch(() => null) as Json };
    };
    const drop = (base: string, accessToken: string) => fetch(`${base}/api/auth/account`, { method: 'DELETE', headers: { Authorization: `Bearer ${accessToken}` } });
    const count = async (kind: string) => Number((await sql`select coalesce(sum(count), 0)::int as n from sync_stats where kind = ${kind}`)[0].n);

    const born = await post('/api/auth/invisible', { id: randomUUID(), key: randomBytes(32).toString('base64url') });
    assert.equal(born.status, 201, JSON.stringify(born.json));
    assert.equal('restoreKey' in born.json, false, 'an account without an identity is told nothing, and makes no key');
    const renewed = await post('/api/auth/refresh', { refreshToken: born.json.refreshToken });
    assert.equal('restoreKey' in renewed.json, false, 'nor at a renewal');
    const bearer = { Authorization: `Bearer ${renewed.json.accessToken}` };
    assert.deepEqual([
      (await post('/api/auth/restore-key/options', {}, bearer)).status,
      (await post('/api/auth/restore-key', { response: {}, refreshToken: renewed.json.refreshToken }, bearer)).status,
    ], [404, 404], 'and keeps none, whatever its phone sends');

    const address = `invisible-off-${randomUUID().slice(0, 8)}@example.com`;
    await knownCode(address, '123456');
    const attached = await post('/api/auth/email/verify', { email: address, code: '123456', requestId: randomUUID() });
    assert.equal(attached.json.restoreKey, false, `an attached account is still told: ${JSON.stringify(attached.json)}`);
    assert.equal((await post('/api/auth/restore-key/options', {}, { Authorization: `Bearer ${attached.json.accessToken}` })).status, 200, '…and still makes its key');

    // A key an account without an identity made while it was on opens nothing now…
    const earlier = await newInvisible();
    const phone = await restoreKeyOf(earlier.json);
    const asked = await post('/api/auth/restore/options', {});
    const before = [await count('account.restore.refused.invisible_off'), await count('account.restore.refused.not_here')];
    const refused = await post('/api/auth/restore', { response: JSON.parse(phone.get(JSON.stringify(asked.json.options))!), requestId: randomUUID(), holds: [earlier.id], key: randomBytes(32).toString('base64url') });
    assert.deepEqual([refused.status, refused.json.code], [409, 'not_here'], 'the copy\'s path, as on a phone that does not hold it');
    assert.deepEqual([await count('account.restore.refused.invisible_off'), await count('account.restore.refused.not_here')], [before[0] + 1, before[1]], 'counted apart');
    // …and opens it again once the switch is back on (the server under test).
    const opened = await restoreBy(phone, { holds: [earlier.id], key: randomBytes(32).toString('base64url') });
    assert.equal(opened.status, 200, JSON.stringify(opened.json));

    await Promise.all([drop(off, renewed.json.accessToken), drop(off, attached.json.accessToken), drop(BASE, opened.json.accessToken)]);
    console.log('smoke: the restore key switched off for accounts without an identity — OK');
  }

  // --- the Premium pop-up (chantier 6) ----------------------------------------
  // The memory on the account: each pop-up claimed once whatever the device,
  // one every 14 days, nothing in the first 3 days, nothing after two
  // refusals in a row, nothing for Premium; a join keeps both memories.
  if (sql) {
    const stamp = Date.now();
    const as = (token: string | null, method: string, path: string, body?: unknown) => fetch(`${BASE}${path}`, {
      method, headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}), 'X-Forwarded-For': someNet() },
      body: body === undefined ? undefined : JSON.stringify(body),
    }).then(async (res) => ({ status: res.status, json: await res.json().catch(() => null) as Json }));
    const claim = (token: string, trigger: string) => as(token, 'POST', '/api/auth/upsell', { trigger });
    const answer = (token: string, trigger: string, tapped: unknown) => as(token, 'POST', '/api/auth/upsell/answer', { trigger, tapped });
    const ready = (id: string) => sql`update users set created_at = now() - interval '4 days' where id = ${id}`;
    const later = (id: string) => sql`update users set upsell_last_at = upsell_last_at - interval '15 days' where id = ${id}`;
    const memory = async (id: string) => (await sql`select upsell_shown, upsell_last_at, upsell_refusals, upsell_refused_at from users where id = ${id}`)[0];
    const day = 24 * 60 * 60 * 1000;

    // The block, at every answer that carries the profile: the creation, /me, the renewal.
    const fresh = await newInvisible();
    assert.equal(fresh.json.upsell?.on, true, 'the creation carries the block');
    const me = (await as(fresh.json.accessToken, 'GET', '/api/auth/me')).json;
    assert.deepEqual(Object.keys(me.upsell).sort(), ['from', 'on', 'shown', 'trackers', 'triggers', 'yearEnd']);
    assert.equal(me.upsell.from, new Date(new Date(me.createdAt).getTime() + 3 * day).toISOString(), 'from: the creation plus 3 days');
    assert.deepEqual([me.upsell.trackers, me.upsell.yearEnd], [{ days: 5, window: 14 }, { days: 30, from: 2027 }]);
    const renewed = await as(null, 'POST', '/api/auth/refresh', { refreshToken: fresh.json.refreshToken });
    assert.equal(renewed.json.upsell?.on, true, 'the renewal carries it');

    // Nothing in the first 3 days; then once per trigger, one every 14 days.
    const token = renewed.json.accessToken as string;
    assert.equal((await claim(token, 'trackers')).json.claimed, false, 'an account made today');
    await ready(fresh.id);
    const first = await claim(token, 'trackers');
    assert.equal(first.json.claimed, true);
    assert.deepEqual(first.json.upsell.shown, ['trackers']);
    const { upsell_last_at: lastAt } = await memory(fresh.id);
    assert.equal(first.json.upsell.from, new Date(lastAt.getTime() + 14 * day).toISOString(), 'the next one 14 days after');
    assert.equal((await claim(token, 'trackers')).json.claimed, false, 'never twice');
    assert.equal((await claim(token, 'link_found')).json.claimed, false, 'not within 14 days');
    await later(fresh.id);
    assert.equal((await claim(token, 'trackers')).json.claimed, false, 'still never twice');
    assert.equal((await claim(token, 'link_found')).json.claimed, true, 'another reason, 14 days later');

    // Two phones of one account at the same moment: one pop-up.
    const twin = await newInvisible();
    await ready(twin.id);
    const together = await Promise.all([claim(twin.json.accessToken, 'stats_ready'), claim(twin.json.accessToken, 'stats_ready'),
      claim(twin.json.accessToken, 'link_found'), claim(twin.json.accessToken, 'trackers')]);
    assert.equal(together.filter((r) => r.json.claimed).length, 1, 'exactly one claim wins');

    // Two refusals in a row stop them, even for an account that objected to the events; a doubled answer counts once.
    const shy = await newInvisible();
    await sql`update users set events_opt_out = true where id = ${shy.id}`;
    await ready(shy.id);
    assert.equal((await claim(shy.json.accessToken, 'trackers')).json.claimed, true);
    const once = await answer(shy.json.accessToken, 'trackers', false);
    assert.deepEqual([once.status, once.json.upsell.on], [200, true], 'one refusal: still on');
    assert.equal((await answer(shy.json.accessToken, 'trackers', false)).status, 200);
    assert.equal((await memory(shy.id)).upsell_refusals, 1, 'the same answer again counts once');
    await later(shy.id);
    assert.equal((await claim(shy.json.accessToken, 'stats_ready')).json.claimed, true);
    assert.equal((await answer(shy.json.accessToken, 'stats_ready', false)).json.upsell.on, false, 'two refusals: off');
    await later(shy.id);
    assert.equal((await claim(shy.json.accessToken, 'link_found')).json.claimed, false, 'nothing more');
    assert.equal((await answer(shy.json.accessToken, 'trackers', true)).status, 200, 'an answer to a pop-up that is not the last');
    assert.equal((await memory(shy.id)).upsell_refusals, 2, 'changes nothing');
    assert.equal((await answer(shy.json.accessToken, 'link_found', false)).status, 200, 'nor to one never shown');
    assert.equal((await memory(shy.id)).upsell_refusals, 2);

    // The button tapped starts the count again.
    const keen = await newInvisible();
    await ready(keen.id);
    await claim(keen.json.accessToken, 'trackers');
    await answer(keen.json.accessToken, 'trackers', false);
    await later(keen.id);
    await claim(keen.json.accessToken, 'stats_ready');
    assert.equal((await answer(keen.json.accessToken, 'stats_ready', true)).json.upsell.on, true);
    assert.equal((await memory(keen.id)).upsell_refusals, 0, 'tapped: no refusal in a row');

    // Premium, or an objection: never.
    const payer = await newInvisible();
    await ready(payer.id);
    await sql`insert into subscriptions (user_id, store, product_id, original_transaction_id, active) values (${payer.id}, 'apple', 'premium_yearly', ${`smoke-upsell-${stamp}`}, true)`;
    const paid = await claim(payer.json.accessToken, 'trackers');
    assert.deepEqual([paid.json.claimed, paid.json.upsell.on], [false, false], 'an active purchase: never');
    const objected = await newInvisible();
    await ready(objected.id);
    await sql`update users set upsell_off = true where id = ${objected.id}`;
    assert.deepEqual([(await claim(objected.json.accessToken, 'trackers')).json.claimed, (await as(objected.json.accessToken, 'GET', '/api/auth/me')).json.upsell.on], [false, false]);

    // Names: the four reasons only; a year's end from 2027, in its season.
    for (const bad of ['other', 'year_end', 'year_end_2026', `year_end_${new Date().getUTCFullYear() + 1}`, 'year_end_2027']) {
      if (bad === 'year_end_2027' && new Date() >= new Date('2027-12-25T00:00:00Z')) continue;
      assert.equal((await claim(token, bad)).status, 400, bad);
    }
    assert.equal((await answer(token, 'other', false)).status, 400);
    assert.equal((await answer(token, 'trackers', 'no')).status, 400, 'tapped is a yes or a no');

    // A join keeps both memories: the union of what was shown, the latest pop-up, the longest run of refusals.
    const mail = `smoke-upsell-join-${stamp}@example.com`;
    const home = await codeSignIn(mail);
    assert.equal(home.upsell?.on, true, 'the sign-in carries the block');
    await sql`update users set upsell_shown = '{link_found}', upsell_last_at = now() - interval '20 days' where id = ${home.userId}`;
    const phone = await newInvisible();
    await sql`update users set upsell_shown = '{trackers}', upsell_last_at = now() - interval '30 days',
      upsell_refusals = 1, upsell_refused_at = now() - interval '29 days' where id = ${phone.id}`;
    const [{ rev }] = await sql`update users set rev = rev + 1 where id = ${phone.id} returning rev`;
    const [page] = await sql`insert into pages (user_id, title, rev, edit_rev, content_rev) values (${phone.id}, 'Noté', ${rev}, ${rev}, ${rev}) returning id`;
    await sql`insert into legends (page_id, color, label, position, rev, edit_rev) values (${page.id}, '#AAAAAA', 'Oui', 0, ${rev}, ${rev})`;
    await sql`insert into cells (page_id, year, month, day, color, rev, edit_rev) values (${page.id}, 2026, 1, 1, '#AAAAAA', ${rev}, ${rev})`;
    await knownCode(mail, '123456');
    const proof = (await as(phone.json.accessToken, 'POST', '/api/auth/identity/prove', { email: mail, code: '123456', requestId: randomUUID() })).json;
    const joined = await as(phone.json.accessToken, 'POST', '/api/auth/join', { token: proof.token, requestId: randomUUID(), key: phone.key });
    assert.equal(joined.status, 200, JSON.stringify(joined.json));
    const kept = await memory(home.userId);
    assert.deepEqual([...kept.upsell_shown].sort(), ['link_found', 'trackers']);
    assert.ok(Date.now() - kept.upsell_last_at.getTime() < 21 * day && Date.now() - kept.upsell_last_at.getTime() > 19 * day, 'the latest pop-up');
    assert.equal(kept.upsell_refusals, 1, 'the refusals of the phone follow');
    assert.ok(kept.upsell_refused_at !== null);
    assert.deepEqual([...joined.json.upsell.shown].sort(), ['link_found', 'trackers'], 'the answer carries it');
    console.log('smoke: the Premium pop-up — OK');
  }

  // --- cleanup --------------------------------------------------------------
  // --- after a database restore, every phone takes the full copy ----------
  // (ops/scripts/restore.sh runs this very statement; review, minor 9)
  if (sql) {
    const seen = (await call('GET', '/api/sync?since=0')).json.rev as number;
    await sql`update users set rev = rev + 1000000, sync_floor_rev = rev + 1000000 where id = ${userId}`;
    const after = await call('GET', `/api/sync?since=${seen}`);
    assert.equal(after.json.full, true, 'a phone that knew the old numbers gets the full copy');
    assert.equal((await call('GET', `/api/sync?since=${after.json.rev}`)).json.full, false, 'then deltas again');
  }

  r = await call('DELETE', '/api/auth/account');
  assert.equal(r.status, 200);
  // The access token still has minutes to run: the session check says why it is refused.
  r = await call('GET', '/api/sync?since=0');
  assert.equal(r.status, 401, 'a deleted account reads nothing, not an empty list');
  assert.equal(r.json.code, 'account_deleted');
  r = await call('POST', '/api/auth/refresh', { refreshToken: refresh }, false);
  assert.equal(r.status, 401);
  assert.equal(r.json.code, 'account_deleted', 'a session of a deleted account says so (H24)');
  if (sql) {
    const [{ n }] = await sql`select count(*)::int as n from subscription_events where user_id = ${userId}`;
    assert.equal(n, 0, 'deleting the account deletes its purchase events');
    await (await import('../src/db/index.js')).db.$client.end();
    await sql.end();
    await lockProbe?.end();
  }
  console.log('smoke: OK');
}

main().catch((err) => {
  console.error('smoke: FAILED');
  console.error(err);
  process.exit(1);
});
