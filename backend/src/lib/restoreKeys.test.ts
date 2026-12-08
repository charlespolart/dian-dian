import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import { readdirSync, readFileSync } from 'node:fs';
import { test } from 'node:test';
import { certFingerprints } from './certFingerprints.js';
import { acceptedOrigins, challengeOf, checkAssertion, checkRegistration, creationOptions, invisibleRefusal, loggableOrigin, originOf, requestOptions, tellsRestoreKey } from './restoreKeys.js';
import { softwareRestoreKey, TEST_ORIGIN } from './softwareRestoreKey.js';

const RP = 'diandian.overridedev.com';
const challenge = () => crypto.randomBytes(32).toString('base64url');
const b64u = (text: string) => Buffer.from(text).toString('base64url');

/** A phone's key registered: what the server keeps of it, and the phone. */
async function registered(phone = softwareRestoreKey()) {
  const c = challenge();
  const response = JSON.parse(phone.create(JSON.stringify(creationOptions(c, RP))));
  const checked = await checkRegistration(response, { challenge: c, origins: 'any', rpId: RP });
  assert.equal(checked.ok, true, JSON.stringify(checked));
  if (!checked.ok) throw new Error('unreachable');
  return { phone, response, credId: checked.credId, publicKey: checked.publicKey };
}

/** What a phone answers to a reading, and the challenge it signed. */
function asserted(phone: ReturnType<typeof softwareRestoreKey>, c = challenge()) {
  return { c, response: JSON.parse(phone.get(JSON.stringify(requestOptions(c, RP)))!) };
}

/** [response] with its client data rewritten by [change]. */
function withClientData(response: any, change: (data: Record<string, unknown>) => void) {
  const data = JSON.parse(Buffer.from(response.response.clientDataJSON, 'base64url').toString());
  change(data);
  return { ...response, response: { ...response.response, clientDataJSON: b64u(JSON.stringify(data)) } };
}

test('a certificate fingerprint, as the Play Console shows it, gives the origin Android signs with', () => {
  const bytes = crypto.createHash('sha256').update('a certificate').digest();
  const origin = `android:apk-key-hash:${bytes.toString('base64url')}`;
  const hex = bytes.toString('hex').toUpperCase();
  assert.equal(originOf(hex.match(/../g)!.join(':')), origin);
  assert.equal(originOf(hex), origin);
  assert.equal(originOf(` ${hex.toLowerCase()} `), origin);
  assert.ok(!origin.includes('='));
});

test('anything that is not 32 bytes of hexadecimal is no fingerprint', () => {
  const hex = crypto.randomBytes(32).toString('hex');
  for (const wrong of ['', 'AA:BB', hex.slice(2), `${hex}00`, hex.replace(/.$/, 'g'), 'android:apk-key-hash:abc']) {
    assert.throws(() => originOf(wrong), /fingerprint/, wrong);
  }
});

test('without a list every Android origin is accepted; with one, only its own', () => {
  assert.equal(acceptedOrigins([]), 'any');
  const hex = crypto.randomBytes(32).toString('hex');
  assert.deepEqual(acceptedOrigins([hex]), [originOf(hex)]);
});

test('the creation options are those of the guide, and carry nothing of the person', () => {
  const c = challenge();
  const options = creationOptions(c, RP) as any;
  assert.equal(options.challenge, c);
  assert.deepEqual(options.rp, { id: RP, name: 'Dian Dian' });
  assert.equal(Buffer.from(options.user.id, 'base64url').length, 16);
  assert.ok(!/[+/=]/.test(options.user.id));
  assert.notEqual((creationOptions(c, RP) as any).user.id, options.user.id, 'drawn at random, each time');
  assert.deepEqual([options.user.name, options.user.displayName], ['Dian Dian', 'Dian Dian']);
  assert.deepEqual(options.pubKeyCredParams, [{ type: 'public-key', alg: -7 }]);
  assert.equal(options.attestation, 'none');
  assert.deepEqual(options.excludeCredentials, []);
  assert.deepEqual(options.authenticatorSelection, { requireResidentKey: true, residentKey: 'required', userVerification: 'required' });
});

test('the reading options: a challenge, the relying party, no credential named', () => {
  const c = challenge();
  assert.deepEqual(requestOptions(c, RP), { challenge: c, rpId: RP, allowCredentials: [], userVerification: 'discouraged' });
});

test('a key made by a phone is kept by its id and its public key, and then opens by its signature', async () => {
  const { phone, response, credId, publicKey } = await registered();
  assert.equal(credId, response.id);
  assert.equal((await checkRegistration(JSON.parse(softwareRestoreKey().create(JSON.stringify(creationOptions('c', RP)))), { challenge: 'c', origins: 'any', rpId: RP }) as { origin?: string }).origin, TEST_ORIGIN, 'an accepted answer says where it came from');
  const { c, response: answer } = asserted(phone);
  assert.deepEqual(await checkAssertion(answer, { challenge: c, origins: 'any', rpId: RP, publicKey }), { ok: true, origin: TEST_ORIGIN });
});

test('the key that followed to another phone signs as the first did', async () => {
  const { phone, publicKey } = await registered();
  const next = softwareRestoreKey({ state: phone.state() });
  const { c, response } = asserted(next);
  assert.equal((await checkAssertion(response, { challenge: c, origins: 'any', rpId: RP, publicKey })).ok, true);
});

test('an assertion arrives with the user not verified (Android forces it): accepted', async () => {
  const { phone, publicKey } = await registered();
  const { c, response } = asserted(phone);
  const flags = Buffer.from(response.response.authenticatorData, 'base64url')[32];
  assert.equal(flags & 0x04, 0, 'the software key says uv = false, as Android does');
  assert.equal((await checkAssertion(response, { challenge: c, origins: 'any', rpId: RP, publicKey })).ok, true);
});

test('the user handle is never read: one replaced by another changes nothing', async () => {
  const { phone, publicKey } = await registered();
  const { c, response } = asserted(phone);
  const forged = { ...response, response: { ...response.response, userHandle: b64u('another account') } };
  assert.equal((await checkAssertion(forged, { challenge: c, origins: 'any', rpId: RP, publicKey })).ok, true);
});

test('a counter that does not rise is no refusal: two phones restored from one backup say the same', async () => {
  const first = await registered(softwareRestoreKey({ counter: 5 }));
  for (const phone of [first.phone, softwareRestoreKey({ state: first.phone.state(), counter: 5 })]) {
    const { c, response } = asserted(phone);
    assert.equal((await checkAssertion(response, { challenge: c, origins: 'any', rpId: RP, publicKey: first.publicKey })).ok, true);
  }
});

test('a response without a package name passes; with another app\'s, it does not', async () => {
  const bare = await registered(softwareRestoreKey({ packageName: null }));
  const { c, response } = asserted(bare.phone);
  assert.equal((await checkAssertion(response, { challenge: c, origins: 'any', rpId: RP, publicKey: bare.publicKey })).ok, true);

  const other = softwareRestoreKey({ packageName: 'com.example.other' });
  const made = challenge();
  const creation = await checkRegistration(JSON.parse(other.create(JSON.stringify(creationOptions(made, RP)))), { challenge: made, origins: 'any', rpId: RP });
  assert.deepEqual([creation.ok, creation.ok ? null : creation.why], [false, 'package']);
  const { phone, publicKey } = await registered();
  const read = asserted(softwareRestoreKey({ state: phone.state(), packageName: 'com.example.other' }));
  const reading = await checkAssertion(read.response, { challenge: read.c, origins: 'any', rpId: RP, publicKey });
  assert.deepEqual([reading.ok, reading.ok ? null : reading.why], [false, 'package']);
});

test('a creation is refused for another challenge, origin, relying party or kind of response', async () => {
  const phone = softwareRestoreKey();
  const c = challenge();
  const response = JSON.parse(phone.create(JSON.stringify(creationOptions(c, RP))));
  const ok = { challenge: c, origins: 'any' as const, rpId: RP };
  assert.equal((await checkRegistration(response, ok)).ok, true);

  assert.equal((await checkRegistration(response, { ...ok, challenge: challenge() })).ok, false, 'another challenge');
  assert.equal((await checkRegistration(response, { ...ok, rpId: 'elsewhere.example' })).ok, false, 'another relying party');
  const listed = await checkRegistration(response, { ...ok, origins: [originOf(crypto.randomBytes(32).toString('hex'))] });
  assert.deepEqual([listed.ok, listed.ok ? null : [listed.why, listed.origin]], [false, ['origin', TEST_ORIGIN]], 'an origin that is not in the list — and the refusal names it');
  assert.equal((await checkRegistration(response, { ...ok, origins: [TEST_ORIGIN] })).ok, true, 'the origin of the list');
  const web = await checkRegistration(withClientData(response, (d) => { d.origin = 'https://diandian.overridedev.com'; }), ok);
  assert.deepEqual([web.ok, web.ok ? null : web.why], [false, 'origin'], 'not an Android app, list or not');
  assert.equal((await checkRegistration(withClientData(response, (d) => { d.type = 'webauthn.get'; }), ok)).ok, false, 'a reading presented as a creation');
});

test('a reading is refused for another challenge, origin, relying party, key or kind of response', async () => {
  const { phone, publicKey } = await registered();
  const { c, response } = asserted(phone);
  const ok = { challenge: c, origins: 'any' as const, rpId: RP, publicKey };
  assert.equal((await checkAssertion(response, ok)).ok, true);

  assert.equal((await checkAssertion(response, { ...ok, challenge: challenge() })).ok, false, 'another challenge');
  assert.equal((await checkAssertion(response, { ...ok, rpId: 'elsewhere.example' })).ok, false, 'another relying party');
  assert.equal((await checkAssertion(response, { ...ok, origins: [originOf(crypto.randomBytes(32).toString('hex'))] })).ok, false, 'an origin that is not in the list');
  assert.equal((await checkAssertion(response, { ...ok, publicKey: (await registered()).publicKey })).ok, false, 'signed by another key');
  assert.equal((await checkAssertion(withClientData(response, (d) => { d.type = 'webauthn.create'; }), ok)).ok, false, 'a creation presented as a reading');
  // The client data is signed: changing what it says breaks the signature.
  assert.equal((await checkAssertion(withClientData(response, (d) => { d.origin = `${TEST_ORIGIN}x`; }), ok)).ok, false, 'client data changed after the signature');
});

test('the challenge a response answers is read from its client data', async () => {
  const { phone } = await registered();
  const { c, response } = asserted(phone);
  assert.equal(challengeOf(response), c);
  for (const junk of [null, undefined, 'text', 42, {}, { response: {} }, { response: { clientDataJSON: 'not json' } }, { response: { clientDataJSON: b64u('{"challenge":7}') } }]) {
    assert.equal(challengeOf(junk), null, JSON.stringify(junk));
  }
});

test('whatever is sent in place of a response is refused, never thrown', async () => {
  const { publicKey } = await registered();
  for (const junk of [null, undefined, 'text', 42, [], {}, { id: 'x' }, { id: 'x', response: {} }, { id: 'x', type: 'public-key', response: { clientDataJSON: 'e30', attestationObject: 'AA', authenticatorData: 'AA', signature: 'AA' } }]) {
    const creation = await checkRegistration(junk, { challenge: challenge(), origins: 'any', rpId: RP });
    const reading = await checkAssertion(junk, { challenge: challenge(), origins: 'any', rpId: RP, publicKey });
    assert.deepEqual([creation.ok, reading.ok], [false, false], JSON.stringify(junk));
  }
});

test('only an Android is told whether its session has a key, and nobody once the lot is switched off', () => {
  assert.deepEqual((['android', 'iphone', 'ipad', 'web', 'other', null] as const).map((device) => tellsRestoreKey(device, true)), [true, false, false, false, false, false]);
  assert.equal(tellsRestoreKey('android', false), false);
});

// Open points, 2026-12-08: an account without an identity gets a key too (RestoreKey.forInvisible on);
// RESTORE_KEYS_INVISIBLE=off takes it back without a new version of the app.
test('an account without an identity is told too, unless its switch is off', () => {
  assert.deepEqual([
    tellsRestoreKey('android', true, 'invisible', true), tellsRestoreKey('android', true, 'invisible', false),
    tellsRestoreKey('android', true, 'attached', false), tellsRestoreKey('iphone', true, 'invisible', true), tellsRestoreKey('android', false, 'invisible', true),
  ], [true, false, true, false, false]);
});

test('a restore into an account without an identity: refused while its switch is off, then only on the phone that holds its copy, with a key of its own', () => {
  assert.equal(invisibleRefusal('attached', 'u1', [], undefined, false), null, 'an attached account: none of this');
  assert.equal(invisibleRefusal('invisible', 'u1', ['u1'], 'k', false), 'invisible_off');
  assert.equal(invisibleRefusal('invisible', 'u1', [], 'k', true), 'not_here');
  assert.equal(invisibleRefusal('invisible', 'u1', ['u2'], 'k', true), 'not_here');
  assert.equal(invisibleRefusal('invisible', 'u1', ['u1'], undefined, true), 'key_needed');
  assert.equal(invisibleRefusal('invisible', 'u1', ['u1'], 'k', true), null);
});

// Final review, I3: an « origin » is whatever a client writes in its answer. What reaches the log
// is the hash of a certificate, or the word that it is not one — never the text as sent.
test('the log is given the hash of a certificate, or told it is not one', () => {
  assert.equal(loggableOrigin(TEST_ORIGIN), TEST_ORIGIN);
  assert.equal(loggableOrigin(null), 'none');
  for (const sent of ['', 'https://example.com', 'android:apk-key-hash:short', `${TEST_ORIGIN}\nRestore key: a forged line`, `${TEST_ORIGIN}=`, `android:apk-key-hash:${'A'.repeat(700_000)}`]) {
    assert.equal(loggableOrigin(sent), 'malformed', sent.slice(0, 60));
  }
});

// Final review, M11: a fingerprint badly written is refused when the settings are read, by a
// message that names the setting — not by a crash somewhere in the routes.
test('the list of signing certificates: read as written, refused by name when one is not a fingerprint', () => {
  const hex = crypto.randomBytes(32).toString('hex');
  const colons = hex.toUpperCase().match(/../g)!.join(':');
  assert.deepEqual(certFingerprints(undefined), []);
  assert.deepEqual(certFingerprints(' '), []);
  assert.deepEqual(certFingerprints(` ${colons} , ${hex} `), [colons, hex]);
  assert.deepEqual(acceptedOrigins(certFingerprints(colons)), [originOf(hex)]);
  for (const wrong of ['AB:CD', `${hex},nope`, hex.slice(2)]) {
    assert.throws(() => certFingerprints(wrong), /ANDROID_CERT_SHA256/, wrong);
  }
});

// Case 89: whatever closes the session of a phone makes the server forget its key. Every closing
// deletes the session's row; the key goes with it by this constraint, and by no code of its own.
test('the migration ties a restore key to its session and to its account: gone with either', () => {
  const dir = new URL('../../drizzle/', import.meta.url);
  const sql = readdirSync(dir).filter((name) => name.endsWith('.sql')).map((name) => readFileSync(new URL(name, dir), 'utf8')).join('\n');
  assert.match(sql, /CREATE TABLE "restore_keys"/);
  assert.match(sql, /ALTER TABLE "restore_keys" ADD CONSTRAINT "[^"]+" FOREIGN KEY \("session_id"\) REFERENCES "public"\."sessions"\("id"\) ON DELETE cascade/);
  assert.match(sql, /ALTER TABLE "restore_keys" ADD CONSTRAINT "[^"]+" FOREIGN KEY \("user_id"\) REFERENCES "public"\."users"\("id"\) ON DELETE cascade/);
  assert.match(sql, /CREATE TABLE "restore_challenges"/);
  assert.match(sql, /ALTER TABLE "sessions" ADD COLUMN "restore_request" uuid/);
  // Final review, I1 and M10: a session keeps the keys it made before; the cascade from an account is indexed.
  assert.match(sql, /ALTER TABLE "restore_keys" DROP CONSTRAINT "restore_keys_pkey"/);
  assert.match(sql, /ALTER TABLE "restore_keys" ADD CONSTRAINT "[^"]+" PRIMARY KEY\("session_id","cred_id"\)/);
  assert.match(sql, /CREATE INDEX "restore_keys_user_id_idx" ON "restore_keys"/);
});
