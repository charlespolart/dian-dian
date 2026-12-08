/**
 * The Android restore key (chantier 9, lot 6, case 89): what the server
 * asks of a phone, and what it checks of the answer. Google Play services
 * make a key pair bound to the app (its package name and the SHA-256 of
 * its signing certificate) and carry it to the person's next Android; the
 * answers are WebAuthn's — a creation (the public key, attestation `none`)
 * and a reading (a signature over a challenge of ours).
 *
 * The only module that knows the verification library.
 *
 * What is NOT trusted, and why:
 * - `userHandle` is not signed: it is never read. The account a key opens
 *   is the one of the row the server kept for it (routes/auth.ts).
 * - the origin is no security boundary here: at a creation the client
 *   writes it itself, and at a reading only Google Play services sign, and
 *   only for the app that made the key. It is checked all the same (an
 *   Android app, ours when it names itself, and one of the certificates
 *   listed when there is a list).
 * - the counter: restoring copies the same key, so two phones restored
 *   from one backup say the same one. None is kept, none is compared.
 */
import crypto from 'crypto';
import { and, eq, gt, isNull, lt } from 'drizzle-orm';
import { verifyAuthenticationResponse, verifyRegistrationResponse } from '@simplewebauthn/server';
import { db } from '../db/index.js';
import { restoreChallenges } from '../db/schema.js';
import type { Device } from './device.js';
import type { Tx } from './revs.js';

type Executor = Tx | typeof db;

const ANDROID_ORIGIN = 'android:apk-key-hash:';

/**
 * The origin Android signs with for an app whose signing certificate has
 * this SHA-256 [fingerprint], written as the Play Console shows it
 * (`AB:CD:…`; colons, case and spaces around are indifferent).
 */
export function originOf(fingerprint: string): string {
  const hex = fingerprint.trim().replace(/:/g, '');
  if (!/^[0-9a-fA-F]{64}$/.test(hex)) throw new Error('Not a SHA-256 fingerprint (32 bytes of hexadecimal)');
  return `${ANDROID_ORIGIN}${Buffer.from(hex, 'hex').toString('base64url')}`;
}

/**
 * Whether an answer that opens or renews a session says if that session has
 * a restore key: only to an Android (the app then makes one), and to nobody
 * once the lot is switched off.
 */
export function tellsRestoreKey(device: Device | null, enabled: boolean, kind?: 'invisible' | 'attached', invisible = true): boolean {
  return enabled && device === 'android' && (kind !== 'invisible' || invisible);
}

/**
 * What still keeps a restore key out of an account without an identity
 * (case 89; open points, 2026-12-08): the switch `RESTORE_KEYS_INVISIBLE`
 * off; a phone that holds neither its copy nor its mark (principle 7:
 * `not_here`); no account key drawn by the phone (principle 4). Null: it
 * opens. An attached account: none of this.
 */
export function invisibleRefusal(kind: 'invisible' | 'attached', userId: string, holds: string[], key: string | undefined, invisible: boolean):
    'invisible_off' | 'not_here' | 'key_needed' | null {
  if (kind !== 'invisible') return null;
  if (!invisible) return 'invisible_off';
  if (!holds.includes(userId)) return 'not_here';
  if (!key) return 'key_needed';
  return null;
}

/**
 * What the log may say of an origin: the hash of a certificate, when it is
 * one. An origin is whatever a client wrote in its answer — never written
 * as sent (final review, I3).
 */
export function loggableOrigin(origin: string | null): string {
  if (origin === null) return 'none';
  return /^android:apk-key-hash:[A-Za-z0-9_-]{43}$/.test(origin) ? origin : 'malformed';
}

/** The origins accepted: those of [fingerprints], or any Android app's when there is none. */
export function acceptedOrigins(fingerprints: string[]): string[] | 'any' {
  return fingerprints.length === 0 ? 'any' : fingerprints.map(originOf);
}

/**
 * What a phone is asked to make its key with (`CreateRestoreCredentialRequest`).
 * The key carries nothing of the person: its user id is random, its names
 * are the app's.
 */
export function creationOptions(challenge: string, rpId: string): object {
  return {
    challenge,
    rp: { id: rpId, name: 'Dian Dian' },
    user: { id: crypto.randomBytes(16).toString('base64url'), name: 'Dian Dian', displayName: 'Dian Dian' },
    pubKeyCredParams: [{ type: 'public-key', alg: -7 }],
    attestation: 'none',
    excludeCredentials: [],
    authenticatorSelection: { requireResidentKey: true, residentKey: 'required', userVerification: 'required' },
  };
}

/** What a phone is asked to sign with the key it holds (`GetRestoreCredentialOption`). */
export function requestOptions(challenge: string, rpId: string): object {
  return { challenge, rpId, allowCredentials: [], userVerification: 'discouraged' };
}

type ClientData = { type?: unknown; challenge?: unknown; origin?: unknown; androidPackageName?: unknown };

function clientDataOf(response: unknown): ClientData | null {
  try {
    const encoded = (response as { response?: { clientDataJSON?: unknown } } | null)?.response?.clientDataJSON;
    if (typeof encoded !== 'string') return null;
    const data: unknown = JSON.parse(Buffer.from(encoded, 'base64url').toString('utf8'));
    return data !== null && typeof data === 'object' && !Array.isArray(data) ? (data as ClientData) : null;
  } catch {
    return null;
  }
}

/** The challenge [response] answers, as its client data says it; null for anything else. */
export function challengeOf(response: unknown): string | null {
  const challenge = clientDataOf(response)?.challenge;
  return typeof challenge === 'string' && challenge !== '' ? challenge : null;
}

export type Refused = { ok: false; why: string; origin: string | null };
type Expected = { challenge: string; origins: string[] | 'any'; rpId: string; packageName?: string };

/** The origin of [response] when it is one to accept, or the refusal. */
function originChecked(response: unknown, { origins, packageName = 'app.mydiandian' }: Expected): { origin: string } | Refused {
  const data = clientDataOf(response);
  if (!data) return { ok: false, why: 'malformed', origin: null };
  const origin = typeof data.origin === 'string' ? data.origin : null;
  if (!origin || !origin.startsWith(ANDROID_ORIGIN) || (origins !== 'any' && !origins.includes(origin))) return { ok: false, why: 'origin', origin };
  if (data.androidPackageName !== undefined && data.androidPackageName !== packageName) return { ok: false, why: 'package', origin };
  return { origin };
}

/** The library's own word on a refusal, short: never a value of the response. */
function reason(err: unknown): string {
  const code = (err as { code?: unknown } | null)?.code;
  if (typeof code === 'string') return code.toLowerCase();
  const message = err instanceof Error ? err.message : '';
  return /challenge/i.test(message) ? 'challenge' : /RP ID/i.test(message) ? 'rp' : /type/i.test(message) ? 'type' : 'malformed';
}

/**
 * A creation's answer (`CreateRestoreCredentialResponse.responseJson`):
 * the credential's id and its public key (COSE, base64url) when it answers
 * [expected], or why not.
 */
export async function checkRegistration(response: unknown, expected: Expected): Promise<{ ok: true; credId: string; publicKey: string; origin: string } | Refused> {
  const checked = originChecked(response, expected);
  if ('ok' in checked) return checked;
  try {
    const verified = await verifyRegistrationResponse({
      response: response as Parameters<typeof verifyRegistrationResponse>[0]['response'],
      expectedChallenge: expected.challenge,
      expectedOrigin: checked.origin,
      expectedRPID: expected.rpId,
      requireUserVerification: false,
      supportedAlgorithmIDs: [-7],
    });
    const credential = verified.registrationInfo?.credential;
    if (!verified.verified || !credential || credential.id !== (response as { id?: unknown }).id) return { ok: false, why: 'unverified', origin: checked.origin };
    return { ok: true, credId: credential.id, publicKey: Buffer.from(credential.publicKey).toString('base64url'), origin: checked.origin };
  } catch (err) {
    return { ok: false, why: reason(err), origin: checked.origin };
  }
}

/**
 * A reading's answer (`RestoreCredential.authenticationResponseJson`):
 * whether it is [expected]'s challenge signed by the key whose public half
 * is [publicKey]. The user is not verified (Android forces it); the user
 * handle is not read; the counter is not compared.
 */
export async function checkAssertion(response: unknown, expected: Expected & { publicKey: string }): Promise<{ ok: true; origin: string } | Refused> {
  const checked = originChecked(response, expected);
  if ('ok' in checked) return checked;
  try {
    const id = (response as { id?: unknown }).id;
    if (typeof id !== 'string') return { ok: false, why: 'malformed', origin: checked.origin };
    const verified = await verifyAuthenticationResponse({
      response: response as Parameters<typeof verifyAuthenticationResponse>[0]['response'],
      expectedChallenge: expected.challenge,
      expectedOrigin: checked.origin,
      expectedRPID: expected.rpId,
      requireUserVerification: false,
      credential: { id, publicKey: new Uint8Array(Buffer.from(expected.publicKey, 'base64url')), counter: 0 },
    });
    return verified.verified ? { ok: true, origin: checked.origin } : { ok: false, why: 'signature', origin: checked.origin };
  } catch (err) {
    return { ok: false, why: reason(err), origin: checked.origin };
  }
}

/** How long a challenge can be answered. */
export const RESTORE_CHALLENGE_MS = 5 * 60 * 1000;

/**
 * A new challenge, kept until it is answered or runs out: for the session
 * [sessionId] to make its key, or (null) for a phone without a session to
 * open by the key it holds.
 */
export async function newChallenge(ex: Executor, sessionId: string | null, now = new Date()): Promise<string> {
  const challenge = crypto.randomBytes(32).toString('base64url');
  await ex.insert(restoreChallenges).values({ challenge, sessionId, expiresAt: new Date(now.getTime() + RESTORE_CHALLENGE_MS) });
  return challenge;
}

/**
 * Takes [challenge]: true when it was given to [sessionId] (null: to no
 * session) and has not run out. It serves once — taken before the answer
 * is verified, so an answer that fails uses it up too.
 */
export async function takeChallenge(ex: Executor, challenge: string, sessionId: string | null, now = new Date()): Promise<boolean> {
  const taken = await ex.delete(restoreChallenges).where(and(
    eq(restoreChallenges.challenge, challenge),
    sessionId === null ? isNull(restoreChallenges.sessionId) : eq(restoreChallenges.sessionId, sessionId),
    gt(restoreChallenges.expiresAt, now),
  )).returning({ challenge: restoreChallenges.challenge });
  return taken.length > 0;
}

/** The challenges nobody answered in time. */
export async function purgeRestoreChallenges(now = new Date()): Promise<void> {
  await db.delete(restoreChallenges).where(lt(restoreChallenges.expiresAt, now));
}
