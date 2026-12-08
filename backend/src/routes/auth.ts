import { Router, Response } from 'express';
import { z } from 'zod';
import { text } from '../lib/textLength.js';
import * as argon2 from 'argon2';
import { db } from '../db/index.js';
import { users, refreshTokens, subscriptions, oauthAccounts, endedSessions, sessions, accountKeys, deletedAccounts, emailChanges, identityProofs, accountNotices, cells, pages, syncMutations, restoreKeys } from '../db/schema.js';
import { keysFollow, opensWith, peekState, resolveKey, sameKey } from '../lib/accountKeys.js';
import { acceptedOrigins, challengeOf, checkAssertion, checkRegistration, creationOptions, invisibleRefusal, loggableOrigin, newChallenge, requestOptions, takeChallenge, tellsRestoreKey } from '../lib/restoreKeys.js';
import { copyFate, parseCopy, receiveCopy, type CopyFate } from '../lib/copies.js';
import type { OAuthClaims } from '../lib/oauth.js';
import { isNull } from 'drizzle-orm';
import { isHeldAddress, isRelayAddress, proofsFor, type ProofKind } from '../lib/addressChange.js';
import { siteOrigin } from '../lib/siteOrigin.js';
import { accountKind } from '../lib/accountKind.js';
import { loggableError, sqlState } from '../lib/pgError.js';
import { goneReason, newSession, touchLastSeen, type EndReason } from '../lib/sessions.js';
import { deviceOf, type Device } from '../lib/device.js';
import { absorbedInto, holdCodesOf, joinAccounts, lockAccounts, replaceable, summarize } from '../lib/joinAccounts.js';
import { countAccount, laterKind } from '../lib/accountCounts.js';
import { closeSessions } from '../lib/closeSessions.js';
import type { Tx } from '../lib/revs.js';
import { and, asc, gt, inArray, lt } from 'drizzle-orm';
import { signAccessToken, generateRefreshToken, hashToken } from '../lib/jwt.js';
import { validate } from '../middleware/validate.js';
import { optionalAuth, requireAuth } from '../middleware/auth.js';
import { sendCodeEmail, sendAccountDeletedEmail, sendEmailChangedEmail, sendEmailMergedEmail } from '../lib/email.js';
import { normalizeEmail, findUserByEmail } from '../lib/emailAddress.js';
import { issueEmailCode, verifyEmailCode, recordCodeUse, type CodeRefusal } from '../lib/emailCodes.js';
import { providerTakenText, registerClosedText, resolveLang } from '../lib/emailTexts.js';
import { passwordProblems, passwordRuleSentence } from '../lib/passwordRules.js';
import { clearLoginFailures, passwordMatches, reserveLoginTry, tooManyTriesText } from '../lib/loginLimit.js';
import { askedLang } from './legal.js';
import { verifyIdentity, ProviderTokenExpired, type Provider } from '../lib/identity.js';
import { maskEmail } from '../lib/maskEmail.js';
import { env } from '../lib/env.js';
import { hasActiveSubscription } from '../lib/premium.js';
import { isTrigger, isTriggerName, triggerOn, upsellBlock, type UpsellUser } from '../lib/upsell.js';
import { followPurchases, forgetBuyer, onIdentity, reconcile, type Double } from '../lib/purchases.js';
import { rc } from '../lib/revenuecat.js';
import { dropOffersOf } from '../lib/offers.js';
import { nextRev } from '../lib/revs.js';
import { count, desc, eq, sql } from 'drizzle-orm';
import crypto from 'crypto';
import { broadcast, notifySync } from '../lib/ws.js';

const router = Router();

type ProfileUser = {
  id: string; email: string | null; passwordHash: string | null; emailVerified: boolean; vip: boolean; theme: string;
  language: string | null; cursorId: string; cursorEnabled: boolean; invitationsShown?: number; copyOf?: string | null;
  createdAt: Date;
} & UpsellUser;

/**
 * The user fields the app needs at startup (settings, vip, premium), and
 * what the account is: invisible or attached, and by which methods
 * (chantier 9, principle 5 — the app never guesses it).
 */
async function profileOf(user: ProfileUser) {
  const providers = (await db.select({ provider: oauthAccounts.provider }).from(oauthAccounts)
    .where(eq(oauthAccounts.userId, user.id))).map((row) => row.provider);
  const premium = await hasActiveSubscription(user.id);
  return {
    userId: user.id,
    email: user.email,
    ...accountKind(user, providers),
    // Which proof changing the address asks first (case 77): the app shows
    // that step; null for an invisible account (it attaches first, lot 3).
    addressProof: proofsFor(user, providers)[0] ?? null,
    vip: user.vip,
    premium,
    theme: user.theme,
    language: user.language,
    cursorId: user.cursorId,
    cursorEnabled: user.cursorEnabled,
    // The invitation's thresholds already shown (case 11): 0, 3 or 7.
    invitationsShown: user.invitationsShown ?? 0,
    // An account made from a copy: the account that copy came from (lot 5).
    copyOf: user.copyOf ?? null,
    // When the account was made: the reminders never come that day
    // (chantier 4, CONFIRMATION 14).
    createdAt: user.createdAt.toISOString(),
    // The occasional Premium pop-up (chantier 6): whether one may still
    // come, from when, what was shown, and the settings the phone needs.
    upsell: upsellBlock(user, env.UPSELL, premium),
  };
}

/**
 * How long a session lasts without being used: 18 months, longer than the 12
 * months after which the account document erases an untouched account, so
 * that a phone left offline for weeks is never logged out (offline sync,
 * chantier 10). Each renewal starts the period again.
 */
export const SESSION_DAYS = 548;
const sessionMs = SESSION_DAYS * 24 * 60 * 60 * 1000;

function setRefreshCookie(res: Response, refreshToken: string) {
  res.cookie('refreshToken', refreshToken, {
    httpOnly: true,
    secure: process.env.NODE_ENV === 'production',
    sameSite: 'strict',
    maxAge: sessionMs,
    path: '/api/auth',
  });
}

/** A new refresh token of [sessionId], stored by its hash; returns it and its row id. */
async function newRefreshToken(userId: string, sessionId: string, tx: Tx | typeof db = db): Promise<{ token: string; id: string }> {
  const token = generateRefreshToken();
  const [row] = await tx.insert(refreshTokens)
    .values({ userId, sessionId, tokenHash: hashToken(token), expiresAt: new Date(Date.now() + sessionMs) })
    .returning({ id: refreshTokens.id });
  return { token, id: row.id };
}

/**
 * A new session of [userId] and its first token, inside [tx]: the hourly
 * purge of sessions without a token never sees one between the two (lot 1
 * review, minor 11), and a session opened by a code commits with the code.
 */
async function openSession(tx: Tx, userId: string, provedBy?: ProofKind, device: Device | null = null, stillOpens?: StillOpens): Promise<{ sessionId: string; accessToken: string; refreshToken: string }> {
  // The account's row first — as a closing takes it (lib/closeSessions.ts) —
  // then what proved this sign-in, read again: it was checked against the
  // account as it was, and the account may have changed meanwhile.
  const account = await holdAccount(tx, userId);
  if (!account || (stillOpens && !(await stillOpens(tx, account)))) throw new SessionNotOpened();
  const sessionId = await newSession(userId, tx, device);
  if (provedBy) await tx.update(sessions).set({ provedAt: new Date(), provedBy }).where(eq(sessions.id, sessionId));
  const { token } = await newRefreshToken(userId, sessionId, tx);
  return { sessionId, accessToken: await signAccessToken(userId, sessionId), refreshToken: token };
}

const PROOF_MS = 10 * 60 * 1000;

/**
 * A sign-in that crosses a closing. What closes the sessions of an account
 * because its way in changed — a password changed, an identity given (its
 * keys go), an identity taken back, an address changed — must not leave
 * behind a session opened at the same instant by the way in of before. So
 * a session is opened holding the account's row, which every closing holds
 * too: the sign-in either comes first, and its session is closed with the
 * others, or waits, and then reads its proof again ([StillOpens]) on the
 * account as it is now. When the proof no longer holds — or the account is
 * gone — no session is opened ([SessionNotOpened]) and the route answers
 * as it would have, had the sign-in come a moment later.
 */
type StillOpens = (tx: Tx, account: typeof users.$inferSelect) => boolean | Promise<boolean>;
class SessionNotOpened extends Error {}

/** The live (unused) identity proofs [fromUserId] made, held: before any account (lock order). */
async function holdLiveProofs(tx: Tx, fromUserId: string): Promise<void> {
  await tx.select({ id: identityProofs.id }).from(identityProofs)
    .where(and(eq(identityProofs.fromUserId, fromUserId), isNull(identityProofs.usedAt))).orderBy(asc(identityProofs.id)).for('update');
}

/**
 * The account's row, held as a closing holds it (lib/closeSessions.ts):
 * `FOR NO KEY UPDATE` excludes a closing and a join (`lockAccounts`), not
 * the rows that merely name the account. Undefined once the account is gone.
 */
async function holdAccount(tx: Tx, userId: string): Promise<typeof users.$inferSelect | undefined> {
  const [account] = await tx.select().from(users).where(eq(users.id, userId)).for('no key update');
  return account;
}

/** The answer to a sign-in whose proof moved under it and has no better word: ask again. */
const tryAgain = (res: Response) => { res.status(503).json({ error: 'The account changed meanwhile: try again', code: 'try_again' }); };

/**
 * Whether the session has a restore key (chantier 9, lot 6, case 89), said
 * to an Android in every answer that opens or renews a session: the app
 * makes one when it has none. Nothing is said to anyone else, nor when the
 * lot is switched off. [sessionId] null: a session just opened has none.
 */
async function restoreKeyField(req: { headers: Record<string, unknown> }, sessionId: string | null, kind: 'invisible' | 'attached'): Promise<{ restoreKey?: boolean }> {
  if (!tellsRestoreKey(deviceOf(req), env.RESTORE_KEYS, kind, env.RESTORE_KEYS_INVISIBLE)) return {};
  if (sessionId === null) return { restoreKey: false };
  const [held] = await db.select({ sessionId: restoreKeys.sessionId }).from(restoreKeys).where(eq(restoreKeys.sessionId, sessionId)).limit(1);
  return { restoreKey: held !== undefined };
}

/** The profile of [user], and whether its session has a restore key — said only where one is kept (its kind). */
async function withRestoreKey(req: { headers: Record<string, unknown> }, sessionId: string | null, user: ProfileUser) {
  const profile = await profileOf(user);
  return { ...profile, ...(await restoreKeyField(req, sessionId, profile.kind)) };
}

/** Opens a session: access + refresh tokens, the cookie, and the response body. */
async function issueSession(res: Response, user: ProfileUser, provedBy?: ProofKind, stillOpens?: StillOpens) {
  return sessionAnswer(res, user, await db.transaction((tx) => openSession(tx, user.id, provedBy, deviceOf(res.req), stillOpens)));
}

/** The answer that gives a phone the session [opened]: its tokens (and the cookie), the profile. */
async function sessionAnswer(res: Response, user: ProfileUser, { accessToken, refreshToken }: { accessToken: string; refreshToken: string }) {
  setRefreshCookie(res, refreshToken);
  const profile = await profileOf(user);
  return { accessToken, refreshToken, ...profile, ...(await restoreKeyField(res.req, null, profile.kind)) };
}

/**
 * A refused renewal, with why: the app only erases its copy for
 * `account_deleted`. An expired or spent token is `invalid`;
 * `session_revoked` means only "signed out from another device" (chantier 9).
 */
type EndCode = EndReason;
const refuse = (res: Response, code: EndCode) => res.status(401).json({ error: 'Invalid or expired refresh token', code });

// --- The invisible account (chantier 9) --------------------------------------
// The phone chooses its id (UUID v4) and its key (32 random bytes,
// base64url): offline at first launch it already writes under the account's
// final id, and the account is born at the first network (case 5).
const keySchema = z.object({
  id: z.guid(),
  key: z.string().regex(/^[A-Za-z0-9_-]{43}$/, 'A key is 32 bytes in base64url'),
});


/**
 * The refusal of a key that opened its account a moment ago and no longer
 * does (its account received an identity, or went, while the session was
 * being opened): what the key is worth now.
 */
async function refuseKeyNow(res: Response, id: string, key: string): Promise<void> {
  const now = await resolveKey(db, id, key);
  if (now.ok) { tryAgain(res); return; }
  if (now.code === 'unknown') { res.status(401).json({ error: 'Unknown account', code: 'unknown' }); return; }
  refuse(res, now.code);
}

// Create an invisible account, or answer again a creation whose answer was
// lost (same id, same key: a session, no second account).
router.post('/invisible', validate(keySchema), async (req, res) => {
  try {
    const { id, key } = req.body as z.infer<typeof keySchema>;
    const gone = await goneReason(id);
    if (gone) { refuse(res, gone); return; }
    const [existing] = await db.select().from(users).where(eq(users.id, id)).limit(1);
    if (existing) {
      if (await opensWith(db, id, key)) {
        await touchLastSeen(id);
        try {
          res.json(await issueSession(res, existing, undefined, (tx) => opensWith(tx, id, key)));
        } catch (err) {
          if (!(err instanceof SessionNotOpened)) throw err;
          await refuseKeyNow(res, id, key);
        }
        return;
      }
      const [held] = await db.select({ userId: accountKeys.userId }).from(accountKeys).where(eq(accountKeys.userId, id)).limit(1);
      if (!held) {
        // An identity was attached since (lot 3): its key no longer opens it.
        const providers = (await db.select({ provider: oauthAccounts.provider }).from(oauthAccounts).where(eq(oauthAccounts.userId, id))).map((r) => r.provider);
        if (accountKind(existing, providers).kind === 'attached') { refuse(res, 'identity_added'); return; }
      }
      res.status(409).json({ error: 'This id is taken', code: 'taken' });
      return;
    }
    let created;
    try {
      created = await db.transaction(async (tx) => {
        const [user] = await tx.insert(users).values({ id, email: null }).returning();
        await tx.insert(accountKeys).values({ userId: id, keyHash: hashToken(key) });
        await countAccount(tx, 'account.created.invisible');
        return user;
      });
    } catch (err) {
      if (sqlState(err) === '23505') { res.status(409).json({ error: 'This id is taken', code: 'taken' }); return; } // a twin request won the race
      throw err;
    }
    res.status(201).json(await issueSession(res, created));
  } catch (err) {
    console.error('Invisible account error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Reopen an invisible account's session with its key: the phone's way back
// when its refresh token is refused, lost, or absent (principle 4). The key
// of an account joined by the key into another opens the one that stays
// (lot 5): the answer names it (`userId`) and says `moved`, and the phone
// files its key under that account. `found`: « Les retrouver ici » (case
// 80), counted by where the key was.
// `previous`: the refresh token this phone still holds for the account (an
// app reinstalled on an iPhone finds it in the keychain): the session it
// belongs to is replaced by the new one, instead of staying open as
// « another device » until its tokens expire (review of lot 5, I5).
router.post('/key', validate(keySchema.extend({ found: z.enum(['device', 'synced']).optional(), previous: z.string().min(1).max(512).optional() })), async (req, res) => {
  try {
    const { id, key, found, previous } = req.body as z.infer<typeof keySchema> & { found?: 'device' | 'synced'; previous?: string };
    const verdict = await resolveKey(db, id, key);
    if (!verdict.ok) {
      // Never known here (a database restored to before it): the phone keeps
      // its copy, which goes back to the server (lot 5).
      if (verdict.code === 'unknown') { res.status(401).json({ error: 'Unknown account', code: 'unknown' }); return; }
      // Its key went when it received an identity (lot 3), or the account is
      // gone: the phone learns why and keeps its copy unless it was deleted.
      refuse(res, verdict.code);
      return;
    }
    const [user] = await db.select().from(users).where(eq(users.id, verdict.userId)).limit(1);
    if (!user) { refuse(res, (await goneReason(verdict.userId)) ?? 'invalid'); return; } // it went between the two reads
    await touchLastSeen(user.id);
    if (found) await countAccount(db, `account.found_by_key.${found}`);
    if (previous) {
      // Only a session of this very account, named by a token the phone holds.
      const [held] = await db.select({ sessionId: refreshTokens.sessionId }).from(refreshTokens)
        .where(and(eq(refreshTokens.tokenHash, hashToken(previous)), eq(refreshTokens.userId, user.id))).limit(1);
      if (held?.sessionId) await db.delete(sessions).where(and(eq(sessions.id, held.sessionId), eq(sessions.userId, user.id)));
    }
    try {
      res.json({ ...(await issueSession(res, user, undefined, (tx) => opensWith(tx, user.id, key))), ...(verdict.moved ? { moved: true } : {}) });
    } catch (err) {
      if (!(err instanceof SessionNotOpened)) throw err;
      await refuseKeyNow(res, id, key);
    }
  } catch (err) {
    console.error('Key session error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// What the keys a phone found are worth (case 80), without opening
// anything: the account each opens, with what it holds and when it was last
// opened; or that it is attached now, deleted, erased, or unknown — a wrong
// key learns nothing of an account. Looking is not a contact: an account is
// never kept alive by a phone that only looks at it.
router.post('/keys/peek', validate(z.object({ keys: z.array(keySchema).min(1).max(10) })), async (req, res) => {
  try {
    const answers: Record<string, unknown>[] = [];
    for (const { id, key } of (req.body as { keys: z.infer<typeof keySchema>[] }).keys) {
      const verdict = await resolveKey(db, id, key);
      if (!verdict.ok) { answers.push({ state: peekState(verdict.code) }); continue; }
      const [account] = await db.select({ lastSeenAt: users.lastSeenAt }).from(users).where(eq(users.id, verdict.userId)).limit(1);
      if (!account) { answers.push({ state: 'unknown' }); continue; }
      const [{ trackers }] = await db.select({ trackers: count() }).from(pages).where(eq(pages.userId, verdict.userId));
      const [{ points }] = await db.select({ points: count() }).from(cells).innerJoin(pages, eq(pages.id, cells.pageId)).where(eq(pages.userId, verdict.userId));
      const [last] = await db.select({ device: sessions.device }).from(sessions).where(eq(sessions.userId, verdict.userId))
        .orderBy(desc(sessions.lastSeenAt)).limit(1);
      answers.push({
        state: 'invisible', id: verdict.userId, trackers: Number(trackers), points: Number(points),
        lastSeenAt: account.lastSeenAt.toISOString(), lastDevice: last?.device ?? null,
      });
    }
    res.json({ keys: answers });
  } catch (err) {
    console.error('Keys peek error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// --- A phone's copy without its key (chantier 9, lot 5, cases 85 and 86) ------

/** Whether an account made from a copy is provisional: its original is an invisible account still in use. */
const provisional = (fate: CopyFate) => fate.state === 'invisible' && !fate.idle;

// What became of the account a copy comes from: the phone never makes an
// account of a copy without this answer. Says the kind of the account, never
// what it holds; asking is not a contact. `copy`: the phone holds a copy of
// it that wants to become an account — told `deleted`, it erases that copy
// and sends nothing, so the refusal is counted here (review of lot 5, I8).
router.post('/copy/status', validate(z.object({ id: z.guid(), copy: z.boolean().optional() })), async (req, res) => {
  try {
    const fate = await copyFate(db, req.body.id);
    if (fate.state === 'deleted' && req.body.copy === true) await countAccount(db, 'account.copy.refused_deleted');
    res.json(fate.state === 'deleted' ? { state: 'deleted', at: fate.at.toISOString() } : fate);
  } catch (err) {
    console.error('Copy status error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// A copy becomes an account (lib/copies.ts): all or nothing; the same copy
// again (same id, same key — an answer lost) is the same account. Refused:
// `deleted` with its date (data deleted on request never comes back, case
// 86), `attached` (sign in, unless the person asked to go on apart, case
// 55), `taken` (this id is an account with another key), `ids_taken` (a
// tracker's id is in use: the phone gives new ones). Never refused for the
// free limit: trackers over it are locked (case 19).
router.post('/copy', async (req, res) => {
  try {
    const read = parseCopy(req.body);
    if (!read.ok) { res.status(400).json({ error: 'This copy cannot be read', code: 'invalid' }); return; }
    const copy = read.copy;
    // Its own account coming back, under its id and its key (case 61).
    const returning = copy.id === copy.origin;
    const gone = await goneReason(copy.id);
    if (gone && !(returning && gone === 'purged')) { refuse(res, gone); return; }
    // The account is there already, opened by this key: the same copy again
    // (an answer lost), or its twin that crossed it — the same account.
    const itsAccount = async (existing: typeof users.$inferSelect) => {
      await touchLastSeen(copy.id);
      const original = existing.copyOf === null ? null : await copyFate(db, existing.copyOf);
      try {
        res.json({ ...(await issueSession(res, existing, undefined, (tx) => opensWith(tx, copy.id, copy.key))), provisional: original !== null && provisional(original) });
      } catch (err) {
        if (!(err instanceof SessionNotOpened)) throw err;
        await refuseKeyNow(res, copy.id, copy.key);
      }
    };
    const [existing] = await db.select().from(users).where(eq(users.id, copy.id)).limit(1);
    if (existing) {
      if (!(await opensWith(db, copy.id, copy.key))) { res.status(409).json({ error: 'This id is taken', code: 'taken' }); return; }
      await itsAccount(existing);
      return;
    }
    let made;
    try {
      made = await db.transaction(async (tx) => {
        // What became of its original is read here, the original held: a
        // deletion on request that crosses the copy either comes first —
        // and the copy is refused — or waits for it (review of lot 5, M14).
        await lockAccounts(tx, [copy.origin]);
        const fate = await copyFate(tx, copy.origin);
        if (fate.state === 'deleted') return { refused: 'deleted' as const, at: fate.at };
        if (fate.state === 'attached' && !copy.asked) return { refused: 'attached' as const };
        // An original that still exists is remembered; one that is gone is not.
        const copyOf = fate.state === 'invisible' || fate.state === 'attached' ? copy.origin : null;
        if (returning) await tx.delete(deletedAccounts).where(eq(deletedAccounts.userId, copy.id));
        const user = await receiveCopy(tx, copy, { copyOf });
        await countAccount(tx, returning ? 'account.copy.returned' : 'account.created.copy');
        return { user, fate };
      });
    } catch (err) {
      if (sqlState(err) !== '23505') throw err;
      // A twin request won the race — the same account, if this key opens
      // it — or one of its ids is in use.
      const [twin] = await db.select().from(users).where(eq(users.id, copy.id)).limit(1);
      if (twin && await opensWith(db, copy.id, copy.key)) { await itsAccount(twin); return; }
      res.status(409).json(twin ? { error: 'This id is taken', code: 'taken' } : { error: 'An id of this copy is in use', code: 'ids_taken' });
      return;
    }
    if ('refused' in made) {
      if (made.refused === 'deleted') {
        await countAccount(db, 'account.copy.refused_deleted');
        res.status(409).json({ error: 'These trackers were deleted on request', code: 'deleted', at: made.at.toISOString() });
      } else {
        res.status(409).json({ error: 'These trackers belong to an account', code: 'attached' });
      }
      return;
    }
    res.status(201).json({ ...(await issueSession(res, made.user)), provisional: provisional(made.fate) });
  } catch (err) {
    console.error('Copy error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

const loginSchema = z.object({
  email: z.string().trim().email('Invalid email').max(255),
  // As long as anything the password rule accepts (128 characters, up to 4 bytes each).
  password: text({ min: 1, max: 512 }),
});

// Creating an account by address and password is closed, for every version
// (chantier 9, lot 2; Charles, 2026-11-26: « il ne faut jamais pouvoir créer
// un compte sans que l'adresse mail soit vérifiée »). App 1.4.0 shows the
// text as it is: before any check of the body.
router.post('/register', (req, res) => {
  res.status(403).json({ error: registerClosedText(askedLang(req) ?? 'en'), code: 'update_required' });
});

// --- The e-mail by code (chantier 9, lot 2, cases 70 to 73) -----------------
const emailSchema = z.object({ email: z.string().trim().email('Invalid email').max(255) });

// A code to an address: the same answer whether it has an account or not.
router.post('/email/code', validate(emailSchema), async (req, res) => {
  try {
    const address = normalizeEmail(req.body.email);
    const issued = await issueEmailCode(address);
    if (!issued.ok) {
      res.status(429).json({ error: 'Too many codes requested', code: 'too_many_codes', retryAfter: issued.retryAfter });
      return;
    }
    try {
      await sendCodeEmail(address, issued.code, askedLang(req) ?? 'en');
    } catch (err) {
      // A button that did nothing says so (principle 2) — the same for any address.
      console.error('Code e-mail failed:', loggableError(err));
      res.status(503).json({ error: 'The code could not be sent', code: 'send_failed' });
      return;
    }
    res.json({ ok: true });
  } catch (err) {
    console.error('E-mail code error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

const codeRefusalText: Record<CodeRefusal, string> = {
  wrong_code: 'Wrong code',
  code_spent: 'Too many attempts, request a new code',
  expired: 'This code has expired, request a new one',
};

// The code opens the address's account, or creates it (case 70). The same
// request again (same code, same number), its answer lost, gets the same
// account and the same first answer (case 22).
router.post('/email/verify', validate(emailSchema.extend({
  code: z.string().regex(/^\d{6}$/),
  requestId: z.guid(),
})), async (req, res) => {
  try {
    const address = normalizeEmail(req.body.email);
    // The address the code proves is still the account's once its row is held.
    const stillTheAddress: StillOpens = (_tx, account) => account.email !== null && normalizeEmail(account.email) === address;
    const outcome = await db.transaction(async (tx) => {
      const checked = await verifyEmailCode(tx, address, req.body.code, req.body.requestId);
      if (!checked.ok) return { refused: checked.code };
      if (checked.replay) {
        // A lost answer: its session never served and still exists, and the
        // address is still the account's. Once that session was closed (signed
        // out elsewhere, a password changed, an address change undone), the
        // replay is over: it never brings anyone back in. The account is held
        // before the lost session is looked for — as a closing holds it — so
        // a closing either came first, and took that session, or waits
        // (review of the out-of-lot batch, I1).
        const user = await holdAccount(tx, checked.userId);
        if (!user || !user.email || normalizeEmail(user.email) !== address || !checked.sessionId) return { refused: 'expired' as const };
        const lost = await tx.delete(sessions).where(eq(sessions.id, checked.sessionId)).returning({ id: sessions.id });
        if (lost.length === 0) return { refused: 'expired' as const };
        const opened = await openSession(tx, user.id, 'code', deviceOf(req), stillTheAddress);
        await recordCodeUse(tx, address, { sessionId: opened.sessionId });
        return { user, opened, created: checked.created, passwordNotice: checked.passwordNotice };
      }
      // The old address of an account that changed it: held while the change
      // can be undone, so that its owner's undo link keeps working.
      if (await isHeldAddress(tx, address)) return { held: true as const };
      let user = await findUserByEmail(tx, address);
      let created = false;
      let passwordNotice = false;
      if (!user) {
        // A twin request may have created it meanwhile: then it is that one.
        [user] = await tx.insert(users).values({ email: address, emailVerified: true }).onConflictDoNothing().returning();
        created = user !== undefined;
        user ??= await findUserByEmail(tx, address);
      } else if (!user.emailVerified) {
        // An account of today proved for the first time: if it has a
        // password, the app says so, once (case 70).
        passwordNotice = user.passwordHash !== null;
        await tx.update(users).set({ emailVerified: true }).where(eq(users.id, user.id));
      }
      const opened = await openSession(tx, user!.id, 'code', deviceOf(req), stillTheAddress);
      await recordCodeUse(tx, address, { userId: user!.id, sessionId: opened.sessionId, created, passwordNotice });
      await countAccount(tx, created ? 'account.created.code' : 'account.signin.code');
      await clearLoginFailures(tx, address); // a code proves the address: the password count starts again
      return { user: user!, opened, created, passwordNotice };
    });
    if ('refused' in outcome) {
      res.status(400).json({ error: codeRefusalText[outcome.refused as CodeRefusal], code: outcome.refused });
      return;
    }
    if ('held' in outcome) {
      res.status(409).json({ error: 'This address was just replaced on an account; the link sent to it can undo that', code: 'held_address' });
      return;
    }
    setRefreshCookie(res, outcome.opened.refreshToken);
    res.status(outcome.created ? 201 : 200).json({
      accessToken: outcome.opened.accessToken,
      refreshToken: outcome.opened.refreshToken,
      ...(await withRestoreKey(req, null, outcome.user)),
      created: outcome.created,
      passwordNotice: outcome.passwordNotice,
    });
  } catch (err) {
    // The address moved to another account, or left this one, while the code
    // was being checked: the transaction is undone — the code is not spent —
    // and the person asks again.
    if (err instanceof SessionNotOpened) { tryAgain(res); return; }
    console.error('E-mail verify error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Login by password, under the limit per address (case 76): the same
// answers, in the same time, whether the address has an account or not.
router.post('/login', validate(loginSchema), async (req, res) => {
  try {
    const address = normalizeEmail(req.body.email);
    const reserved = await reserveLoginTry(address);
    if (!reserved.ok) {
      res.status(429).json({ error: tooManyTriesText(reserved.retryAfter), code: 'too_many_attempts', retryAfter: reserved.retryAfter });
      return;
    }
    // The address as typed: an account of today keeps its capitals over a lower-case twin.
    const user = await findUserByEmail(db, req.body.email);
    // Always checked, against a hash of nothing when there is no account:
    // the answer takes the same time either way.
    const matches = await passwordMatches(user?.passwordHash, req.body.password);
    if (!user || !matches) {
      // Log IP only (no email → no PII in logs) so a brute-force is visible live.
      console.warn('auth: failed login', { ip: req.ip });
      res.status(401).json({ error: 'Invalid email or password', code: 'wrong_password' });
      return;
    }
    await clearLoginFailures(db, address);
    try {
      // The password that matched is still the account's, and so is the address
      // it was typed with (an address change undone meanwhile — review, M9).
      res.json(await issueSession(res, user, 'password', (_tx, account) =>
        account.passwordHash === user.passwordHash && account.email !== null && normalizeEmail(account.email) === address));
    } catch (err) {
      if (!(err instanceof SessionNotOpened)) throw err;
      res.status(401).json({ error: 'Invalid email or password', code: 'wrong_password' });
    }
  } catch (err) {
    console.error('Login error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// --- The password, an option (chantier 9, lot 2, cases 74 and 75) -----------
// A proof of the account's address for this session: a code sent to it, or
// the password. Setting a password asks for a recent one by code.
// A proof of the account for this session: a code sent to its address, its
// password, or a new sign-in by a linked Apple or Google (case 77).
router.post('/proof', requireAuth, validate(z.object({
  code: z.string().regex(/^\d{6}$/).optional(),
  password: text({ min: 1, max: 512 }).optional(),
  provider: z.enum(['apple', 'google']).optional(),
  identityToken: z.string().min(10).optional(),
}).refine((body) => [body.code, body.password, body.identityToken].filter((x) => x !== undefined).length === 1
  && (body.identityToken === undefined) === (body.provider === undefined), 'One proof at a time')), async (req, res) => {
  try {
    if (!req.sessionId) { res.status(401).json({ error: 'Renew the session first' }); return; }
    const [user] = await db.select().from(users).where(eq(users.id, req.userId!)).limit(1);
    if (!user) { res.status(404).json({ error: 'User not found' }); return; }
    let provedBy: ProofKind;
    if (req.body.identityToken !== undefined) {
      const claims = await claimsOf(res, req.body.provider, req.body.identityToken);
      if (!claims) return;
      const linked = await linkedUser(db, req.body.provider, claims.subject);
      if (!linked || linked.id !== user.id) { res.status(403).json({ error: 'This identity is not this account\'s', code: 'not_this_account' }); return; }
      // A sign-in of now: a token issued more than 10 minutes ago proves nothing new.
      if (!claims.issuedAt || Date.now() / 1000 - claims.issuedAt > PROOF_MS / 1000) {
        res.status(401).json({ error: 'The provider token has expired', code: 'provider_token_expired' });
        return;
      }
      await db.update(sessions).set({ provedAt: new Date(), provedBy: 'provider' }).where(eq(sessions.id, req.sessionId));
      res.json({ proved: 'provider' });
      return;
    }
    if (!user.email) { res.status(403).json({ error: 'This account has no address', code: 'no_address' }); return; }
    const address = normalizeEmail(user.email);
    if (req.body.code !== undefined) {
      const refused = await db.transaction(async (tx) => {
        const checked = await verifyEmailCode(tx, address, req.body.code);
        if (!checked.ok) return checked.code;
        // The code proves the address: an account of today's is verified now.
        await tx.update(users).set({ emailVerified: true }).where(eq(users.id, user.id));
        await clearLoginFailures(tx, address); // last, as everywhere (lock order)
        return null;
      });
      if (refused) { res.status(400).json({ error: codeRefusalText[refused], code: refused }); return; }
      provedBy = 'code';
    } else {
      const reserved = await reserveLoginTry(address);
      if (!reserved.ok) {
        res.status(429).json({ error: tooManyTriesText(reserved.retryAfter), code: 'too_many_attempts', retryAfter: reserved.retryAfter });
        return;
      }
      if (!(await passwordMatches(user.passwordHash, req.body.password))) {
        res.status(401).json({ error: 'Wrong password', code: 'wrong_password' });
        return;
      }
      await clearLoginFailures(db, address);
      provedBy = 'password';
    }
    await db.update(sessions).set({ provedAt: new Date(), provedBy }).where(eq(sessions.id, req.sessionId));
    res.json({ proved: provedBy });
  } catch (err) {
    console.error('Proof error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Add, change or remove the password (case 75), after a recent proof by
// code; « Ce n'est pas moi qui l'ai créé » (case 70) removes it. Changing or
// removing it closes the account's other sessions (case 51); adding one
// closes nothing. The state already reached answers 200 (a lost answer).
router.post('/password', requireAuth, validate(z.object({ password: text({ max: 512 }).nullable() })), async (req, res) => {
  try {
    if (!req.sessionId) { res.status(401).json({ error: 'Renew the session first' }); return; }
    const [user] = await db.select().from(users).where(eq(users.id, req.userId!)).limit(1);
    if (!user) { res.status(404).json({ error: 'User not found' }); return; }
    if (!user.email) { res.status(403).json({ error: 'This account has no address', code: 'no_address' }); return; }
    const [session] = await db.select({ provedAt: sessions.provedAt, provedBy: sessions.provedBy }).from(sessions)
      .where(eq(sessions.id, req.sessionId)).limit(1);
    if (session?.provedBy !== 'code' || !session.provedAt || Date.now() - session.provedAt.getTime() > PROOF_MS) {
      res.status(403).json({ error: 'Prove the address with a code first', code: 'proof_needed' });
      return;
    }
    const password: string | null = req.body.password;
    if (password !== null && passwordProblems(password).length > 0) {
      res.status(400).json({ error: passwordRuleSentence, code: 'weak_password', missing: passwordProblems(password) });
      return;
    }
    const already = password === null ? user.passwordHash === null : await passwordMatches(user.passwordHash, password);
    if (already) { res.json(await profileOf(user)); return; }
    const passwordHash = password === null ? null : await argon2.hash(password, { type: argon2.argon2id });
    const address = normalizeEmail(user.email);
    const { updated, closing } = await db.transaction(async (tx) => {
      const [row] = await tx.update(users).set({ passwordHash, passwordChangedAt: new Date() }).where(eq(users.id, user.id)).returning();
      const ended = user.passwordHash === null ? null : await closeSessions(tx, user.id, { except: req.sessionId, reason: 'password_changed' });
      await clearLoginFailures(tx, address); // last (lock order)
      return { updated: row, closing: ended };
    });
    closing?.afterCommit();
    res.json(await profileOf(updated));
  } catch (err) {
    console.error('Password error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// --- Apple and Google (chantier 9, lot 2, cases 2, 3, 23 and 24) ------------
const oauthSchema = z.object({
  provider: z.enum(['apple', 'google']),
  identityToken: z.string().min(10),
  // The app of lot 2 can link by code: the server then sends it (case 24).
  link: z.boolean().optional(),
});

/** An e-mail that had to leave with a change could not: the change is undone. */
class SendFailed extends Error {}

/** A twin request created the same account first. */
class LostRace extends Error {}

/** The account an identity is linked to, if any. */
async function linkedUser(executor: Tx | typeof db, provider: Provider, subject: string) {
  const [linked] = await executor.select({ userId: oauthAccounts.userId }).from(oauthAccounts)
    .where(and(eq(oauthAccounts.provider, provider), eq(oauthAccounts.subject, subject))).limit(1);
  if (!linked) return undefined;
  const [user] = await executor.select().from(users).where(eq(users.id, linked.userId)).limit(1);
  return user;
}

/** Verifies the provider's token; answers and returns null when it does not hold. */
async function claimsOf(res: Response, provider: Provider, identityToken: string) {
  try {
    return await verifyIdentity(provider, identityToken);
  } catch (err) {
    if (err instanceof ProviderTokenExpired) {
      res.status(401).json({ error: 'The provider token has expired', code: 'provider_token_expired' });
    } else {
      console.error(`${provider} token verification failed:`, loggableError(err));
      res.status(401).json({ error: 'Invalid identity token' });
    }
    return null;
  }
}

// An identity already linked opens its account. A new one creates an
// account — keeping the provider's address only when it says it verified it
// — unless the address has an account already: then it is never linked
// without the code sent to that address (case 24, rules « Identité »).
router.post('/oauth', validate(oauthSchema), async (req, res) => {
  try {
    const { provider, identityToken, link } = req.body as z.infer<typeof oauthSchema>;
    const claims = await claimsOf(res, provider, identityToken);
    if (!claims) return;

    // The identity is still this account's once its row is held.
    const stillLinked = (userId: string): StillOpens => async (tx) => (await linkedUser(tx, provider, claims.subject))?.id === userId;
    const known = await linkedUser(db, provider, claims.subject);
    if (known) {
      try {
        res.json(await issueSession(res, known, 'provider', stillLinked(known.id)));
      } catch (err) {
        if (!(err instanceof SessionNotOpened)) throw err;
        tryAgain(res);
      }
      return;
    }

    const address = claims.email ? normalizeEmail(claims.email) : null;
    const owner = address ? await findUserByEmail(db, address) : undefined;
    if (address && owner) {
      const maskedEmail = maskEmail(address);
      if (!link) {
        // App 1.4.0: it shows the text as it is, and cannot take a code.
        res.status(409).json({ error: providerTakenText(askedLang(req) ?? 'en', provider), code: 'email_taken', maskedEmail });
        return;
      }
      const issued = await issueEmailCode(address);
      if (issued.ok) {
        try {
          await sendCodeEmail(address, issued.code, askedLang(req) ?? 'en');
        } catch (err) {
          console.error('Link code e-mail failed:', loggableError(err));
          res.status(503).json({ error: 'The code could not be sent', code: 'send_failed' });
          return;
        }
        res.status(409).json({ error: 'This address already has an account', code: 'email_taken', maskedEmail, codeSent: true });
      } else {
        res.status(409).json({ error: 'This address already has an account', code: 'email_taken', maskedEmail, codeSent: false, retryAfter: issued.retryAfter });
      }
      return;
    }

    // A new account: the address only if the provider verified it.
    const keep = address !== null && claims.emailVerified === true && !(await isHeldAddress(db, address));
    // A twin request that won the race (its identity, or its address) leaves
    // nothing of this one: the transaction rolls back, and the twin's account opens.
    const created = await db.transaction(async (tx) => {
      const [user] = await tx.insert(users).values({ email: keep ? address : null, passwordHash: null, emailVerified: keep }).returning();
      const [row] = await tx.insert(oauthAccounts).values({ provider, subject: claims.subject, userId: user.id }).onConflictDoNothing().returning();
      if (!row) throw new LostRace();
      await countAccount(tx, `account.created.${provider}`);
      return user;
    }).catch((err) => {
      if (err instanceof LostRace || sqlState(err) === '23505') return null;
      throw err;
    });
    if (!created) {
      // A twin request linked it meanwhile: that account.
      const twin = await linkedUser(db, provider, claims.subject);
      if (twin) {
        try {
          res.json(await issueSession(res, twin, 'provider', stillLinked(twin.id)));
        } catch (err) {
          if (!(err instanceof SessionNotOpened)) throw err;
          tryAgain(res);
        }
        return;
      }
      res.status(500).json({ error: 'Server error' });
      return;
    }
    res.status(201).json(await issueSession(res, created, 'provider'));
  } catch (err) {
    console.error('OAuth error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Links Apple or Google to the account of its address, with the code sent
// to that address (case 24): the token is checked again, the code is the
// one of the token's address only. Already linked to this account (the same
// request again, its answer lost): a sign-in.
router.post('/oauth/link', validate(z.object({
  provider: z.enum(['apple', 'google']),
  identityToken: z.string().min(10),
  code: z.string().regex(/^\d{6}$/),
})), async (req, res) => {
  try {
    const { provider, identityToken, code } = req.body as { provider: Provider; identityToken: string; code: string };
    const claims = await claimsOf(res, provider, identityToken);
    if (!claims) return;
    if (!claims.email) { res.status(400).json({ error: 'The provider gave no address', code: 'no_address' }); return; }
    const address = normalizeEmail(claims.email);
    // The session is opened in the transaction that links: refused there, the
    // link and the code are undone with it, and asking again works (review
    // of the out-of-lot batch, M10).
    const outcome = await db.transaction(async (tx) => {
      const owner = await findUserByEmail(tx, address);
      if (!owner) return { refused: 'expired' as const };
      const known = await linkedUser(tx, provider, claims.subject);
      if (known && known.id !== owner.id) return { taken: true as const };
      // Already linked (the same request again, its answer lost): a sign-in by
      // the provider, which proves no code — as long as the link still holds
      // once the account is held.
      if (known) {
        const opened = await openSession(tx, known.id, 'provider', deviceOf(req), async (inner) => (await linkedUser(inner, provider, claims.subject))?.id === known.id);
        return { user: known, passwordNotice: false, opened };
      }
      const checked = await verifyEmailCode(tx, address, code);
      if (!checked.ok) return { refused: checked.code };
      const [row] = await tx.insert(oauthAccounts).values({ provider, subject: claims.subject, userId: owner.id }).onConflictDoNothing().returning();
      if (!row) return { taken: true as const };
      // The code proves the address: an account of today learns it has a password (case 70), once.
      const passwordNotice = !owner.emailVerified && owner.passwordHash !== null;
      const [user] = await tx.update(users).set({ emailVerified: true }).where(eq(users.id, owner.id)).returning();
      // The address still the account's once it is held (an address change crossing the link).
      const opened = await openSession(tx, user.id, 'code', deviceOf(req), (_inner, account) => account.email !== null && normalizeEmail(account.email) === address);
      await clearLoginFailures(tx, address); // last (lock order)
      return { user, passwordNotice, opened };
    });
    if ('refused' in outcome) { res.status(400).json({ error: codeRefusalText[outcome.refused as CodeRefusal], code: outcome.refused }); return; }
    if ('taken' in outcome) { res.status(409).json({ error: 'This identity belongs to another account', code: 'identity_taken' }); return; }
    res.json({ ...(await sessionAnswer(res, outcome.user, outcome.opened)), passwordNotice: outcome.passwordNotice });
  } catch (err) {
    // The link moved, or the address, while the session was being opened:
    // everything is undone — the code is not spent — and the person asks again.
    if (err instanceof SessionNotOpened) { tryAgain(res); return; }
    console.error('OAuth link error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// --- Changing the address (chantier 9, lot 2, case 77) -----------------------
const CHANGE_UNDO_MS = 7 * 24 * 60 * 60 * 1000;

// The proof of the account first (/proof: a code to its proved address, its
// password if the address was never proved, or Apple or Google), then the
// new address and its code. The old, proved address gets a link that undoes
// the change for 7 days, and is held meanwhile. A new address that belongs
// to an empty account (no point, no purchase): that account is absorbed and
// replaced (`replaced`); to an account with data: `409 account_exists` and a
// token for « Ce compte existe déjà » and « Réunir » (/merge, lot 3). The
// same request again, its 409 lost, gets it again without a new code.
router.post('/email/change', requireAuth, validate(z.object({
  newEmail: z.string().trim().email('Invalid email').max(255),
  newCode: z.string().regex(/^\d{6}$/),
  requestId: z.guid().optional(),
})), async (req, res) => {
  try {
    if (!req.sessionId) { res.status(401).json({ error: 'Renew the session first' }); return; }
    const [user] = await db.select().from(users).where(eq(users.id, req.userId!)).limit(1);
    if (!user) { res.status(404).json({ error: 'User not found' }); return; }
    const providers = (await db.select({ provider: oauthAccounts.provider }).from(oauthAccounts)
      .where(eq(oauthAccounts.userId, user.id))).map((row) => row.provider);
    const accepted = proofsFor(user, providers);
    if (accepted.length === 0) { res.status(403).json({ error: 'Attach an identity first', code: 'attach_first' }); return; }
    const newAddress = normalizeEmail(req.body.newEmail);
    if (user.email && normalizeEmail(user.email) === newAddress) { res.json(await profileOf(user)); return; }
    const [session] = await db.select({ provedAt: sessions.provedAt, provedBy: sessions.provedBy }).from(sessions)
      .where(eq(sessions.id, req.sessionId)).limit(1);
    const proved = session?.provedAt && Date.now() - session.provedAt.getTime() <= PROOF_MS && accepted.includes(session.provedBy as ProofKind);
    if (!proved) { res.status(403).json({ error: 'Prove the account first', code: 'proof_needed', accepted }); return; }
    const requestId = req.body.requestId as string | undefined;
    const accountExists = (token: string, passwordNotice: boolean) => res.status(409).json({
      error: 'This address has an account', code: 'account_exists', token, passwordNotice, maskedEmail: maskEmail(newAddress),
    });

    // The same request again, its 409 lost: a new token for the same proof (the code is spent).
    if (requestId) {
      const [prior] = await db.select().from(identityProofs).where(and(
        eq(identityProofs.fromUserId, user.id), eq(identityProofs.requestId, requestId), eq(identityProofs.kind, 'merge'), isNull(identityProofs.usedAt),
      )).limit(1);
      if (prior && prior.address === newAddress && Date.now() - prior.createdAt.getTime() < PROOF_REPLAY_MS) {
        const token = crypto.randomBytes(32).toString('base64url');
        await db.update(identityProofs).set({ tokenHash: hashToken(token) }).where(eq(identityProofs.id, prior.id));
        accountExists(token, prior.passwordNotice);
        return;
      }
    }

    const outcome = await db.transaction(async (tx) => {
      // The account's live proofs first: a merge holds its proof before the
      // accounts, and an offer made here replaces them (lock order).
      await holdLiveProofs(tx, user.id);
      const checked = await verifyEmailCode(tx, newAddress, req.body.newCode);
      if (!checked.ok) return { refused: checked.code };
      if (await isHeldAddress(tx, newAddress, user.id)) return { taken: true as const };
      let holder = await findUserByEmail(tx, newAddress);
      let replaced: Awaited<ReturnType<typeof joinAccounts>> | null = null;
      if (holder && holder.id !== user.id) {
        await lockAccounts(tx, [user.id, holder.id]);
        holder = await findUserByEmail(tx, newAddress);
      }
      if (holder && holder.id !== user.id) {
        if (!(await isEmptyAccount(tx, holder.id))) {
          // Both are mine (my session, the code): « Ce compte existe déjà ».
          // The code proves that address: case 70's notice is said now, once.
          const passwordNotice = !holder.emailVerified && holder.passwordHash !== null;
          if (!holder.emailVerified) await tx.update(users).set({ emailVerified: true }).where(eq(users.id, holder.id));
          await tx.delete(identityProofs).where(and(eq(identityProofs.fromUserId, user.id), isNull(identityProofs.usedAt)));
          const token = crypto.randomBytes(32).toString('base64url');
          await tx.insert(identityProofs).values({
            tokenHash: hashToken(token), fromUserId: user.id, sessionId: req.sessionId, requestId: requestId ?? null, kind: 'merge',
            address: newAddress, targetUserId: holder.id, passwordNotice, expiresAt: new Date(Date.now() + IDENTITY_PROOF_MS),
          });
          return { exists: { token, passwordNotice } };
        }
        // An empty account at that address (a typo's twin): absorbed, replaced.
        replaced = await joinAccounts(tx, { from: holder.id, into: user.id, reason: 'merged', originSessionId: req.sessionId });
        await countAccount(tx, 'account.replaced');
      }
      // Back to one's own old address: its undo links have nothing left to undo.
      await tx.update(emailChanges).set({ usedAt: new Date() })
        .where(and(eq(emailChanges.userId, user.id), eq(emailChanges.oldEmail, newAddress), isNull(emailChanges.usedAt)));
      const [updated] = await tx.update(users).set({ email: newAddress, emailVerified: true }).where(eq(users.id, user.id)).returning();
      // A proof was of the old address: none holds for the new one.
      await tx.update(sessions).set({ provedAt: null, provedBy: null }).where(eq(sessions.userId, user.id));
      const old = user.email && user.emailVerified && !isRelayAddress(user.email) ? normalizeEmail(user.email) : null;
      if (!old) return { updated, replaced };
      const token = crypto.randomBytes(32).toString('base64url');
      await tx.insert(emailChanges).values({
        userId: user.id, oldEmail: old, newEmail: newAddress, tokenHash: hashToken(token), expiresAt: new Date(Date.now() + CHANGE_UNDO_MS),
      });
      // The old address's way back is sent before the change holds: no change
      // without its undo link (a failed send undoes it all).
      const lang = resolveLang(askedLang(req), user.language);
      try {
        await sendEmailChangedEmail(old, maskEmail(newAddress), `${siteOrigin()}/account/email-undo?token=${token}&lang=${lang}`, lang);
      } catch (err) {
        console.error('Address change e-mail failed:', loggableError(err));
        throw new SendFailed();
      }
      return { updated, replaced };
    }).catch((err) => {
      if (err instanceof SendFailed) return { sendFailed: true as const };
      throw err;
    });
    if ('sendFailed' in outcome) { res.status(503).json({ error: 'The undo e-mail could not be sent', code: 'send_failed' }); return; }
    if ('refused' in outcome) { res.status(400).json({ error: codeRefusalText[outcome.refused as CodeRefusal], code: outcome.refused, which: 'new' }); return; }
    if ('taken' in outcome) { res.status(409).json({ error: 'This address is used by another account', code: 'email_taken' }); return; }
    if ('exists' in outcome && outcome.exists) { accountExists(outcome.exists.token, outcome.exists.passwordNotice); return; }
    const replaced = 'replaced' in outcome ? outcome.replaced : null;
    if (replaced) {
      replaced.afterCommit();
      notifySync(user.id, replaced.rev);
    }
    res.json({ ...(await profileOf(outcome.updated!)), ...(replaced ? { replaced: true } : {}) });
  } catch (err) {
    console.error('E-mail change error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// --- Proving an identity from an invisible account (chantier 9, lot 3) -------
const IDENTITY_PROOF_MS = 15 * 60 * 1000;
const PROOF_REPLAY_MS = 10 * 60 * 1000;

const proveSchema = z.object({
  email: z.string().trim().email('Invalid email').max(255).optional(),
  code: z.string().regex(/^\d{6}$/).optional(),
  provider: z.enum(['apple', 'google']).optional(),
  identityToken: z.string().min(10).optional(),
  requestId: z.guid(),
  // An account not created yet (its creation refused for the limit, case 6).
  id: z.guid().optional(),
  key: z.string().regex(/^[A-Za-z0-9_-]{43}$/).optional(),
}).refine((b) => (b.email !== undefined) !== (b.provider !== undefined), 'An address or a provider')
  .refine((b) => b.email === undefined || b.code !== undefined, 'An address comes with its code')
  .refine((b) => (b.provider === undefined) === (b.identityToken === undefined), 'A provider comes with its token');

/**
 * « Créer mon compte » / « J'ai déjà un compte » (cases 14 to 17): an
 * invisible account proves an identity — a code to an address, or Apple or
 * Google (with the code of its address when that address has an account
 * without it, case 24). The answer says whether the identity already leads
 * to an account (`exists`) and gives a token for /attach or the join; no
 * session is opened on that account, the invisible one is not touched.
 * The only write there: a code proves the address (case 70's notice, once).
 */
router.post('/identity/prove', optionalAuth, validate(proveSchema), async (req, res) => {
  try {
    const body = req.body as z.infer<typeof proveSchema>;
    let fromUserId: string;
    let pendingKey: string | null = null;
    if (req.userId) {
      if (!req.sessionId) { res.status(401).json({ error: 'Renew the session first' }); return; }
      fromUserId = req.userId;
    } else if (body.id && body.key) {
      fromUserId = body.id;
      pendingKey = body.key;
    } else {
      res.status(401).json({ error: 'Missing token' });
      return;
    }
    const sessionId = req.sessionId ?? null;

    // The same request again, its answer lost: a new token for the same proof.
    const [prior] = await db.select().from(identityProofs)
      .where(and(eq(identityProofs.fromUserId, fromUserId), eq(identityProofs.requestId, body.requestId))).limit(1);
    if (prior && !prior.usedAt && Date.now() - prior.createdAt.getTime() < PROOF_REPLAY_MS) {
      // Asked again by the account's id: its key, as the first time; by a
      // session: the one that asked (review of lot 3, M6).
      const byKey = pendingKey !== null && ((prior.keyHash !== null && sameKey(prior.keyHash, pendingKey)) || await opensWith(db, fromUserId, pendingKey));
      const bySession = req.userId !== undefined && (prior.sessionId === null || prior.sessionId === sessionId);
      if (!byKey && !bySession) { refuse(res, 'invalid'); return; }
      const token = crypto.randomBytes(32).toString('base64url');
      await db.update(identityProofs).set({ tokenHash: hashToken(token) }).where(eq(identityProofs.id, prior.id));
      res.json({ token, exists: prior.targetUserId !== null, passwordNotice: prior.passwordNotice });
      return;
    }

    // Who proves: an invisible account (an attached one cannot join another).
    const gone = await goneReason(fromUserId);
    if (gone) { refuse(res, gone); return; }
    const [me] = await db.select().from(users).where(eq(users.id, fromUserId)).limit(1);
    let keyHash: string | null = null;
    if (me) {
      const providers = (await db.select({ provider: oauthAccounts.provider }).from(oauthAccounts).where(eq(oauthAccounts.userId, me.id))).map((r) => r.provider);
      if (accountKind(me, providers).kind !== 'invisible') { res.status(403).json({ error: 'This account already has an identity', code: 'not_invisible' }); return; }
      // Any of the account's keys (it may have several, lot 5). The key the
      // join is asked with is kept by the join itself, for its replay.
      if (pendingKey !== null && !(await opensWith(db, me.id, pendingKey))) { refuse(res, 'invalid'); return; }
      keyHash = pendingKey !== null ? hashToken(pendingKey) : null;
    } else if (pendingKey === null) {
      res.status(404).json({ error: 'User not found' });
      return;
    }

    // Apple or Google: who the provider says the person is.
    let claims: OAuthClaims | null = null;
    if (body.provider && body.identityToken) {
      claims = await claimsOf(res, body.provider, body.identityToken);
      if (!claims) return;
    }

    const outcome = await db.transaction(async (tx) => {
      // The phone's live proofs first — a join or a merge holds its proof
      // before the accounts, and this one replaces them (review of the
      // out-of-lot batch: an older lock cycle).
      await holdLiveProofs(tx, fromUserId);
      /** The address a code proved: its count of failed passwords starts again, last (lock order). */
      let clears: string | null = null;
      let kind: 'email' | 'apple' | 'google';
      let address: string | null = null;
      let subject: string | null = null;
      let providerEmail: string | null = null;
      let target: string | null = null;
      let passwordNotice = false;
      /** The code proves [proved]: the address of [owner], verified from now on. */
      const proveAddress = async (proved: string, code: string, owner: { id: string; emailVerified: boolean; passwordHash: string | null } | undefined) => {
        const checked = await verifyEmailCode(tx, proved, code);
        if (!checked.ok) return checked.code;
        if (owner && owner.id !== fromUserId) {
          passwordNotice = !owner.emailVerified && owner.passwordHash !== null;
          if (!owner.emailVerified) await tx.update(users).set({ emailVerified: true }).where(eq(users.id, owner.id));
          target = owner.id;
        }
        clears = proved;
        return null;
      };
      if (body.email !== undefined) {
        kind = 'email';
        address = normalizeEmail(body.email);
        // The code first: before it, nothing is said about the address (review, M5).
        const refused = await proveAddress(address, body.code!, await findUserByEmail(tx, address));
        if (refused) return { refused };
        if (await isHeldAddress(tx, address)) return { held: true as const };
      } else {
        kind = body.provider!;
        subject = claims!.subject;
        const linked = await linkedUser(tx, body.provider!, subject);
        if (linked) {
          target = linked.id;
        } else if (claims!.email) {
          const providerAddress = normalizeEmail(claims!.email);
          const owner = await findUserByEmail(tx, providerAddress);
          if (owner && owner.id !== fromUserId) {
            // Case 24: the code of that address, before the identity leads there.
            if (!body.code) return { needCode: providerAddress };
            address = providerAddress;
            const refused = await proveAddress(providerAddress, body.code, owner);
            if (refused) return { refused };
          } else if (claims!.emailVerified && !(await isHeldAddress(tx, providerAddress))) {
            providerEmail = providerAddress;
          }
        }
      }
      // An account not created yet is born now, the proof holding (case 6).
      if (!me) {
        const [born] = await tx.insert(users).values({ id: fromUserId, email: null }).onConflictDoNothing().returning();
        if (!born) return { taken: true as const };
        keyHash = hashToken(pendingKey!);
        await tx.insert(accountKeys).values({ userId: fromUserId, keyHash });
        await countAccount(tx, 'account.created.invisible');
      }
      // One live proof per account and session: the one before goes.
      await tx.delete(identityProofs).where(and(eq(identityProofs.fromUserId, fromUserId), isNull(identityProofs.usedAt)));
      const token = crypto.randomBytes(32).toString('base64url');
      await tx.insert(identityProofs).values({
        tokenHash: hashToken(token), fromUserId, sessionId, requestId: body.requestId, kind, address, subject, providerEmail,
        targetUserId: target, passwordNotice, keyHash, expiresAt: new Date(Date.now() + IDENTITY_PROOF_MS),
      });
      if (clears) await clearLoginFailures(tx, clears);
      return { token, exists: target !== null, passwordNotice };
    });
    if ('held' in outcome) { res.status(409).json({ error: 'This address was just replaced on an account', code: 'held_address' }); return; }
    if ('taken' in outcome) { res.status(409).json({ error: 'This id is taken', code: 'taken' }); return; }
    if ('refused' in outcome) { res.status(400).json({ error: codeRefusalText[outcome.refused as CodeRefusal], code: outcome.refused }); return; }
    if ('needCode' in outcome && outcome.needCode) {
      const address: string = outcome.needCode;
      const issued = await issueEmailCode(address);
      if (!issued.ok) {
        res.status(409).json({ error: 'This address already has an account', code: 'email_taken', maskedEmail: maskEmail(address), codeSent: false, retryAfter: issued.retryAfter });
        return;
      }
      try {
        await sendCodeEmail(address, issued.code, askedLang(req) ?? 'en');
      } catch (err) {
        console.error('Identity code e-mail failed:', loggableError(err));
        res.status(503).json({ error: 'The code could not be sent', code: 'send_failed' });
        return;
      }
      res.status(409).json({ error: 'This address already has an account', code: 'email_taken', maskedEmail: maskEmail(address), codeSent: true });
      return;
    }
    res.json(outcome);
  } catch (err) {
    console.error('Identity proof error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

/** The proof a token stands for, held by [userId]'s invisible account, locked. */
async function proofOf(tx: Tx, token: string, userId: string) {
  const [proof] = await tx.select().from(identityProofs).where(eq(identityProofs.tokenHash, hashToken(token))).for('update').limit(1);
  return proof && proof.fromUserId === userId ? proof : undefined;
}

// Attaches the proved identity to the invisible account (case 14): the
// same id, its trackers where they are, its key gone, its other sessions
// told (`identity_added`). The same request again: a success (rules « Identité »).
router.post('/attach', requireAuth, validate(z.object({ token: z.string().min(20).max(100) })), async (req, res) => {
  try {
    if (!req.sessionId) { res.status(401).json({ error: 'Renew the session first' }); return; }
    const me = req.userId!;
    const outcome = await db.transaction(async (tx) => {
      const proof = await proofOf(tx, req.body.token, me);
      // A proof serves the session that made it (or, case 6, any session of
      // the account it created).
      if (!proof || proof.kind === 'merge' || (proof.sessionId !== null && proof.sessionId !== req.sessionId)) return { invalid: true as const };
      if (proof.usedAt) return (proof.result as { attached?: boolean } | null)?.attached ? { again: true as const } : { invalid: true as const };
      if (proof.expiresAt.getTime() < Date.now()) return { expired: true as const };
      if (proof.targetUserId) return { exists: { passwordNotice: proof.passwordNotice } };
      /**
       * The identity has an account now, taken since the proof: the proof
       * leads there from now on (« Ce compte existe déjà » with it, review
       * of lot 3, M2) — the code proved the address, so case 70's notice too.
       */
      const takenBy = async (owner: { id: string; emailVerified: boolean; passwordHash: string | null }, byCode: boolean) => {
        const passwordNotice = byCode && !owner.emailVerified && owner.passwordHash !== null;
        if (byCode && !owner.emailVerified) await tx.update(users).set({ emailVerified: true }).where(eq(users.id, owner.id));
        await tx.update(identityProofs).set({ targetUserId: owner.id, passwordNotice }).where(eq(identityProofs.id, proof.id));
        return { exists: { passwordNotice } };
      };
      let email: string | null = null;
      if (proof.kind === 'email') {
        const holder = await findUserByEmail(tx, proof.address!);
        if (holder && holder.id !== me) return takenBy(holder, true);
        if (await isHeldAddress(tx, proof.address!, me)) return { held: true as const };
        email = proof.address;
      } else {
        const linked = await linkedUser(tx, proof.kind as Provider, proof.subject!);
        if (linked && linked.id !== me) return takenBy(linked, false);
        const [link] = await tx.insert(oauthAccounts).values({ provider: proof.kind, subject: proof.subject!, userId: me }).onConflictDoNothing().returning();
        if (!link) {
          // Linked elsewhere at this very moment: never an account left with
          // neither key nor identity (review, M8).
          const winner = await linkedUser(tx, proof.kind as Provider, proof.subject!);
          if (winner && winner.id !== me) return takenBy(winner, false);
        }
        if (proof.providerEmail) {
          const holder = await findUserByEmail(tx, proof.providerEmail);
          if (!holder && !(await isHeldAddress(tx, proof.providerEmail))) email = proof.providerEmail;
        }
      }
      if (email) {
        const chosen = email;
        // Taken at this very moment: the savepoint keeps the transaction alive.
        const set = await tx.transaction(async (sp) => sp.update(users).set({ email: chosen, emailVerified: true }).where(eq(users.id, me)).returning())
          .catch((err) => {
            if (sqlState(err) === '23505') return [];
            throw err;
          });
        if (set.length === 0 && proof.kind === 'email') {
          const holder = await findUserByEmail(tx, chosen);
          if (holder && holder.id !== me) return takenBy(holder, true);
        }
      }
      await tx.delete(accountKeys).where(eq(accountKeys.userId, me));
      // With an identity it is no copy of anything any more (lot 5).
      await tx.update(users).set({ copyOf: null }).where(eq(users.id, me));
      await tx.update(pages).set({ originId: null }).where(and(eq(pages.userId, me), sql`${pages.originId} is not null`));
      await onIdentity(tx, me, req.sessionId!); // its carriers go; the buyer it stays only from the phone that bought (lot 4)
      await tx.update(sessions).set({ provedAt: new Date(), provedBy: proof.kind === 'email' ? 'code' : 'provider' }).where(eq(sessions.id, req.sessionId!));
      const [born] = await tx.select({ createdAt: users.createdAt }).from(users).where(eq(users.id, me)).limit(1);
      await countAccount(tx, laterKind('attached_later', born.createdAt, new Date(), await hasPurchase(tx, me)));
      const closing = await closeSessions(tx, me, { except: req.sessionId, reason: 'identity_added' });
      await tx.update(identityProofs).set({ usedAt: new Date(), result: { attached: true } }).where(eq(identityProofs.id, proof.id));
      return { closing };
    });
    if ('invalid' in outcome) { res.status(400).json({ error: 'Unknown or spent proof', code: 'invalid_proof' }); return; }
    if ('expired' in outcome) { res.status(400).json({ error: 'This proof has expired', code: 'expired' }); return; }
    if ('exists' in outcome) { res.status(409).json({ error: 'This identity has an account', code: 'account_exists', passwordNotice: outcome.exists?.passwordNotice ?? false }); return; }
    if ('held' in outcome) { res.status(409).json({ error: 'This address was just replaced on an account', code: 'held_address' }); return; }
    if ('closing' in outcome) outcome.closing?.afterCommit();
    const [user] = await db.select().from(users).where(eq(users.id, me)).limit(1);
    res.json(await profileOf(user));
  } catch (err) {
    console.error('Attach error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

/**
 * Whether the identity a proof stands for still leads to the account found
 * when it was made (`target_user_id`): its address is still that account's,
 * its Apple or Google identity still linked there — or, case 24, not linked
 * anywhere and its address that account's (`link`: the join links it).
 */
async function stillLeads(ex: Tx | typeof db, proof: typeof identityProofs.$inferSelect): Promise<'yes' | 'link' | 'moved'> {
  if (!proof.targetUserId) return 'moved';
  if (proof.kind === 'email' || proof.kind === 'merge') return (await findUserByEmail(ex, proof.address!))?.id === proof.targetUserId ? 'yes' : 'moved';
  const linked = await linkedUser(ex, proof.kind as Provider, proof.subject!);
  if (linked) return linked.id === proof.targetUserId ? 'yes' : 'moved';
  return proof.address && (await findUserByEmail(ex, proof.address))?.id === proof.targetUserId ? 'link' : 'moved';
}

/** Whether [userId] holds a purchase (a row, whatever its state): the measure says « before or after a purchase ». */
async function hasPurchase(tx: Tx, userId: string): Promise<boolean> {
  const [row] = await tx.select({ id: subscriptions.id }).from(subscriptions).where(eq(subscriptions.userId, userId)).limit(1);
  return !!row;
}

/** An account with nothing to lose (case 77, lib/joinAccounts.ts `replaceable`). */
async function isEmptyAccount(tx: Tx, userId: string): Promise<boolean> {
  const [point] = await tx.select({ one: sql`1` }).from(cells).innerJoin(pages, eq(pages.id, cells.pageId)).where(eq(pages.userId, userId)).limit(1);
  return replaceable({ hasPoint: !!point, hasPurchase: await hasPurchase(tx, userId) });
}

/** Whether [userId] is an invisible account still: no address, password nor identity. */
async function isInvisible(ex: Tx | typeof db, userId: string): Promise<boolean> {
  const [user] = await ex.select().from(users).where(eq(users.id, userId)).limit(1);
  if (!user) return false;
  const providers = (await ex.select({ provider: oauthAccounts.provider }).from(oauthAccounts).where(eq(oauthAccounts.userId, userId))).map((r) => r.provider);
  return accountKind(user, providers).kind === 'invisible';
}

/** Runs [work] again once when two transactions waited on each other (40P01, 40001). */
async function retryOnce<T>(work: () => Promise<T>): Promise<T> {
  try {
    return await work();
  } catch (err) {
    const state = sqlState(err);
    if (state !== '40P01' && state !== '40001') throw err;
    return work();
  }
}

const tokenSchema = z.object({ token: z.string().min(20).max(100) });
/** `copy`: the phone's account is a copy returning to its original, and replays its trackers itself (lot 5). */
const copyFlag = { copy: z.boolean().optional() };

// « Ce compte existe déjà » (cases 15, 16): what is on each side and what the
// join will do, once the phone's queue has gone. Changes nothing (case 21).
router.post('/join/preview', requireAuth, validate(tokenSchema.extend(copyFlag)), async (req, res) => {
  try {
    const [proof] = await db.select().from(identityProofs).where(eq(identityProofs.tokenHash, hashToken(req.body.token))).limit(1);
    if (!proof || proof.fromUserId !== req.userId || proof.usedAt) { res.status(400).json({ error: 'Unknown or spent proof', code: 'invalid_proof' }); return; }
    if (proof.expiresAt.getTime() < Date.now()) { res.status(400).json({ error: 'This proof has expired', code: 'expired' }); return; }
    if (!proof.targetUserId) { res.status(409).json({ error: 'This identity has no account', code: 'no_account' }); return; }
    if (await stillLeads(db, proof) === 'moved') { res.status(409).json({ error: 'This identity changed account', code: 'identity_moved' }); return; }
    // Case 77: the account at the new address is the one whose trackers join mine.
    const merge = proof.kind === 'merge';
    res.json({ ...(merge ? await summarize(db, proof.targetUserId, req.userId!) : await summarize(db, req.userId!, proof.targetUserId, { copy: req.body.copy === true })), merge });
  } catch (err) {
    console.error('Join preview error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

const JOIN_REPLAY_MS = 10 * 60 * 1000;
type JoinRecord = {
  joined: true; requestId: string; into: string; added: number; sessionId: string;
  /** Lot 4, written once the purchases followed: the same answer to a replay. */
  purchaseFollowed?: boolean; double?: Double | null;
};

/**
 * After a join or a merge is committed (case 25, 26): RevenueCat moves the
 * absorbed account's purchases too, then the account that stays is put in
 * step and says whether it now has a purchase too many. Kept with the
 * proof's record, so that a replay says the same.
 */
async function afterJoin(proofId: string, from: string, into: string, carried: boolean): Promise<{ purchaseFollowed: boolean; double: Double | null }> {
  const purchaseFollowed = await followPurchases(from, into, carried);
  const checked = await reconcile(into, { path: 'join' });
  const said = { purchaseFollowed, double: checked.checked ? checked.double : null };
  await db.update(identityProofs).set({ result: sql`${identityProofs.result} || ${JSON.stringify(said)}::jsonb` }).where(eq(identityProofs.id, proofId));
  return said;
}

/** Whether [userId] carries an open purchase: the app syncs its purchases after a join only if RevenueCat did not follow one. */
async function carriesPurchase(tx: Tx, userId: string): Promise<boolean> {
  const [row] = await tx.select({ id: subscriptions.id }).from(subscriptions).where(and(eq(subscriptions.userId, userId), eq(subscriptions.active, true))).limit(1);
  return !!row;
}

// « Continuer » (case 18): the phone's invisible account joins the account
// its proof leads to — one operation (lib/joinAccounts.ts) — and the phone
// gets a session there. The join ends the phone's own session (`joined`):
// the same request again, its answer lost (case 22), comes without one and
// proves itself by the account's id and key, for 10 minutes, and gets the
// same answer with a fresh session.
router.post('/join', optionalAuth, validate(z.object({
  token: z.string().min(20).max(100).optional(),
  id: z.guid().optional(),
  requestId: z.guid(),
  key: z.string().regex(/^[A-Za-z0-9_-]{43}$/),
  ...copyFlag,
}).refine((b) => (b.token === undefined) !== (b.id === undefined), 'A token, or the id of the account')), async (req, res) => {
  try {
    const body = req.body as { token?: string; id?: string; requestId: string; key: string; copy?: boolean };
    const me = body.token ? req.userId : body.id;
    if (!me || (body.token && !req.sessionId)) { res.status(401).json({ error: 'Missing token' }); return; }

    const outcome = await retryOnce(() => db.transaction(async (tx) => {
      const [proof] = body.token
        ? await tx.select().from(identityProofs).where(eq(identityProofs.tokenHash, hashToken(body.token))).for('update').limit(1)
        : await tx.select().from(identityProofs)
          .where(and(eq(identityProofs.fromUserId, me), sql`${identityProofs.result}->>'requestId' = ${body.requestId}`)).for('update').limit(1);
      if (!proof || proof.fromUserId !== me || proof.kind === 'merge') return { refused: 'invalid_proof' as const };
      // By a token: the session that proved (or any, case 6); by the id: the key, always (review, M6).
      if (body.token && proof.sessionId !== null && proof.sessionId !== req.sessionId) return { refused: 'invalid_proof' as const };
      // The key: at the join, any key of the account (it may have several,
      // lot 5); at a replay the account is gone — the key the join was asked
      // with, kept then.
      if (proof.usedAt || !body.token) {
        if (!proof.keyHash || !sameKey(proof.keyHash, body.key)) return { refused: 'invalid_proof' as const };
      } else if (!(await opensWith(tx, proof.fromUserId, body.key))) {
        return { refused: 'invalid_proof' as const };
      }

      // Already joined: the same request again gets the same answer, with a
      // session in place of the one whose answer was lost — as long as that
      // one was never closed since (then the replay is over).
      const done = proof.result as JoinRecord | null;
      if (proof.usedAt) {
        if (!done?.joined || done.requestId !== body.requestId || Date.now() - proof.usedAt.getTime() > JOIN_REPLAY_MS) return { refused: 'invalid_proof' as const };
        // The account held first, as a closing holds it (review of the out-of-lot batch, I1).
        if (!(await holdAccount(tx, done.into))) return { refused: 'expired' as const };
        const lost = await tx.delete(sessions).where(eq(sessions.id, done.sessionId)).returning({ id: sessions.id });
        if (lost.length === 0) return { refused: 'expired' as const };
        const opened = await openSession(tx, done.into, proof.address ? 'code' : 'provider', deviceOf(req));
        await tx.update(identityProofs).set({ result: { ...done, sessionId: opened.sessionId } }).where(eq(identityProofs.id, proof.id));
        return { opened, into: done.into, added: done.added, rev: null, afterCommit: () => {}, said: { purchaseFollowed: done.purchaseFollowed ?? true, double: done.double ?? null } };
      }
      if (!body.token) return { refused: 'invalid_proof' as const };
      if (proof.expiresAt.getTime() < Date.now()) return { refused: 'expired' as const };
      if (!proof.targetUserId) return { refused: 'no_account' as const };
      const into = proof.targetUserId;

      await lockAccounts(tx, [me, into]);
      if (!(await isInvisible(tx, me))) return { refused: 'not_invisible' as const };
      const leads = await stillLeads(tx, proof);
      if (leads === 'moved') return { refused: 'identity_moved' as const };
      // Case 24: the identity is linked to the account that stays now, never before « Continuer ».
      if (leads === 'link') await tx.insert(oauthAccounts).values({ provider: proof.kind, subject: proof.subject!, userId: into });

      const [born] = await tx.select({ createdAt: users.createdAt }).from(users).where(eq(users.id, me)).limit(1);
      await countAccount(tx, laterKind('joined', born.createdAt, new Date(), await hasPurchase(tx, me)));
      const carried = await carriesPurchase(tx, me);
      const joined = await joinAccounts(tx, { from: me, into, reason: 'joined', provingSessionId: proof.sessionId ?? req.sessionId ?? null, copy: body.copy === true });
      const opened = await openSession(tx, into, proof.address ? 'code' : 'provider', deviceOf(req));
      if (joined.noticeId) await tx.update(accountNotices).set({ originSessionId: opened.sessionId }).where(eq(accountNotices.id, joined.noticeId));
      const record: JoinRecord = { joined: true, requestId: body.requestId, into, added: joined.added, sessionId: opened.sessionId };
      await tx.update(identityProofs).set({ usedAt: new Date(), result: record, keyHash: hashToken(body.key) }).where(eq(identityProofs.id, proof.id));
      return { opened, into, added: joined.added, rev: joined.rev, afterCommit: joined.afterCommit, proofId: proof.id, from: me, carried };
    }));
    if ('refused' in outcome) {
      const status = outcome.refused === 'invalid_proof' || outcome.refused === 'expired' ? 400 : outcome.refused === 'not_invisible' ? 403 : 409;
      res.status(status).json({ error: 'The join was refused', code: outcome.refused });
      return;
    }
    outcome.afterCommit();
    if (outcome.rev !== null) {
      notifySync(outcome.into, outcome.rev);
      // Its other phones open now hear it at once; the lasting notice is read at their next sync.
      if (outcome.added > 0) broadcast(outcome.into, 'trackers:added', { count: outcome.added });
    }
    const said = 'said' in outcome ? outcome.said : await afterJoin(outcome.proofId, outcome.from, outcome.into, outcome.carried);
    const [user] = await db.select().from(users).where(eq(users.id, outcome.into)).limit(1);
    setRefreshCookie(res, outcome.opened.refreshToken);
    res.json({ accessToken: outcome.opened.accessToken, refreshToken: outcome.opened.refreshToken, ...(await withRestoreKey(req, null, user)), added: outcome.added, ...said });
  } catch (err) {
    console.error('Join error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// « Ce compte existe déjà », by the key (cases 81 and 82): the phone holds
// the key of another invisible account; what is on each side, and what
// joining will do. Changes nothing.
router.post('/keys/preview', requireAuth, validate(keySchema.extend(copyFlag)), async (req, res) => {
  try {
    if (!(await isInvisible(db, req.userId!))) { res.status(403).json({ error: 'This account already has an identity', code: 'not_invisible' }); return; }
    const verdict = await resolveKey(db, req.body.id, req.body.key);
    if (!verdict.ok) { res.status(400).json({ error: 'This key opens no account', code: 'invalid_key' }); return; }
    if (verdict.userId === req.userId) { res.status(409).json({ error: 'This is the same account', code: 'same' }); return; }
    res.json(await summarize(db, req.userId!, verdict.userId, { copy: req.body.copy === true }));
  } catch (err) {
    console.error('Keys preview error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

type KeysJoinRecord = { keysJoin: true; added: number; sessionId: string; purchaseFollowed?: boolean; double?: Double | null };

// Two invisible accounts joined by the key (cases 81 and 82, rule « Réunir
// deux comptes invisibles »): the phone's account (`from`) goes into the one
// whose key it holds (`into`) — one operation (lib/joinAccounts.ts) — its
// keys become keys of the account that stays, and the phone gets a session
// there. Proved by both keys, without a session: the join ends the phone's
// own (`keys_merged`), and the same request again, its answer lost, gets
// the same answer with a session in place of the lost one.
router.post('/keys/join', validate(z.object({ from: keySchema, into: keySchema, requestId: z.guid(), ...copyFlag })), async (req, res) => {
  try {
    const { from, into, requestId, copy } = req.body as { from: z.infer<typeof keySchema>; into: z.infer<typeof keySchema>; requestId: string; copy?: boolean };
    const refused = (status: number, code: string) => { res.status(status).json({ error: 'The join was refused', code }); };
    const target = await resolveKey(db, into.id, into.key);
    if (!target.ok) { refused(400, 'invalid_key'); return; }
    const source = await resolveKey(db, from.id, from.key);
    if (!source.ok) { refused(400, 'invalid_key'); return; }
    const answer = async (opened: { accessToken: string; refreshToken: string }, said: { added: number; purchaseFollowed: boolean; double: Double | null }) => {
      const [user] = await db.select().from(users).where(eq(users.id, target.userId)).limit(1);
      setRefreshCookie(res, opened.refreshToken);
      res.json({ accessToken: opened.accessToken, refreshToken: opened.refreshToken, ...(await withRestoreKey(req, null, user)), ...said });
    };
    const answered = and(eq(syncMutations.userId, target.userId), eq(syncMutations.id, requestId));

    // Already done: the request's number is known of the account that stays,
    // and the key of the account that went opens it now. True when it
    // answered. Asked first, and once more when the join is refused for its
    // keys: the same request twice at once makes the join in one and finds
    // it made in the other — never `invalid_key` for a join that was done
    // (review of lot 5, M13).
    const replayed = async (): Promise<boolean> => {
      const [done] = await db.select({ result: syncMutations.result }).from(syncMutations).where(answered).limit(1);
      const record = done?.result as KeysJoinRecord | undefined;
      if (!record?.keysJoin) return false;
      const now = await resolveKey(db, from.id, from.key);
      if (!now.ok || now.userId !== target.userId) { refused(400, 'invalid_key'); return true; }
      // The key of the account that went opens the one that stays: a standing
      // proof, read again once the account is held — an identity given meanwhile
      // took the keys (review of the out-of-lot batch, I1).
      let opened: { accessToken: string; refreshToken: string };
      try {
        opened = await db.transaction(async (tx) => {
          if (!(await holdAccount(tx, target.userId))) throw new SessionNotOpened();
          await tx.delete(sessions).where(eq(sessions.id, record.sessionId)); // the session of the lost answer
          const session = await openSession(tx, target.userId, undefined, deviceOf(req), (inner) => opensWith(inner, target.userId, from.key));
          await tx.update(syncMutations).set({ result: { ...record, sessionId: session.sessionId } }).where(answered);
          return session;
        });
      } catch (err) {
        if (!(err instanceof SessionNotOpened)) throw err;
        refused(400, 'invalid_key');
        return true;
      }
      await answer(opened, { added: record.added, purchaseFollowed: record.purchaseFollowed ?? true, double: record.double ?? null });
      return true;
    };
    if (await replayed()) return;
    if (source.userId === target.userId) { refused(409, 'same'); return; }

    const outcome = await retryOnce(() => db.transaction(async (tx) => {
      const locked = await lockAccounts(tx, [source.userId, target.userId]);
      // Under the lock: both still there, still invisible, still opened by these keys.
      if (locked.length !== 2 || !(await opensWith(tx, source.userId, from.key)) || !(await opensWith(tx, target.userId, into.key))) return { refused: 'invalid_key' as const };
      if (!(await isInvisible(tx, source.userId)) || !(await isInvisible(tx, target.userId))) return { refused: 'not_invisible' as const };
      const hashes = (await tx.select({ keyHash: accountKeys.keyHash }).from(accountKeys).where(eq(accountKeys.userId, source.userId))).map((k) => k.keyHash);
      const carried = await carriesPurchase(tx, source.userId);
      await countAccount(tx, 'account.keys_merged');
      const joined = await joinAccounts(tx, { from: source.userId, into: target.userId, reason: 'keys_merged', copy: copy === true });
      await keysFollow(tx, hashes, target.userId);
      const opened = await openSession(tx, target.userId, undefined, deviceOf(req));
      if (joined.noticeId) await tx.update(accountNotices).set({ originSessionId: opened.sessionId }).where(eq(accountNotices.id, joined.noticeId));
      const kept: KeysJoinRecord = { keysJoin: true, added: joined.added, sessionId: opened.sessionId };
      await tx.insert(syncMutations).values({ id: requestId, userId: target.userId, result: kept });
      return { opened, added: joined.added, rev: joined.rev, afterCommit: joined.afterCommit, carried };
    }));
    if ('refused' in outcome) {
      if (outcome.refused === 'invalid_key' && await replayed()) return; // its twin made the join meanwhile
      refused(outcome.refused === 'invalid_key' ? 400 : 409, String(outcome.refused));
      return;
    }
    outcome.afterCommit();
    notifySync(target.userId, outcome.rev);
    if (outcome.added > 0) broadcast(target.userId, 'trackers:added', { count: outcome.added });
    // The purchase follows at RevenueCat too, then the account that stays is
    // put in step (cases 25 and 26); kept with the request, for its replay.
    const purchaseFollowed = await followPurchases(source.userId, target.userId, outcome.carried);
    const checked = await reconcile(target.userId, { path: 'join' });
    const said = { purchaseFollowed, double: checked.checked ? checked.double : null };
    await db.update(syncMutations).set({ result: sql`${syncMutations.result} || ${JSON.stringify(said)}::jsonb` }).where(answered);
    await answer(outcome.opened, { added: outcome.added, ...said });
  } catch (err) {
    console.error('Keys join error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// « Réunir » (case 77): the account at the new address joins mine — its
// trackers after mine, its purchase, its Apple or Google — and its address
// becomes mine; my password stays, its own is dropped. Only the session
// that changed the address, with that request's token. The old, proved
// address is told, with no undo link: write to support. The same request
// again gets the same answer.
router.post('/merge', requireAuth, validate(tokenSchema.extend({ requestId: z.guid() })), async (req, res) => {
  try {
    const me = req.userId!;
    if (!req.sessionId) { res.status(401).json({ error: 'Renew the session first' }); return; }
    const outcome = await retryOnce(() => db.transaction(async (tx) => {
      const [proof] = await tx.select().from(identityProofs).where(eq(identityProofs.tokenHash, hashToken(req.body.token))).for('update').limit(1);
      if (!proof || proof.kind !== 'merge' || proof.fromUserId !== me || proof.sessionId !== req.sessionId) return { refused: 'invalid_proof' as const };
      if (proof.usedAt) {
        const done = proof.result as { merged?: boolean; requestId?: string; added?: number; purchaseFollowed?: boolean; double?: Double | null } | null;
        return done?.merged && done.requestId === req.body.requestId
          ? { again: done.added ?? 0, said: { purchaseFollowed: done.purchaseFollowed ?? true, double: done.double ?? null } }
          : { refused: 'invalid_proof' as const };
      }
      if (proof.expiresAt.getTime() < Date.now()) return { refused: 'expired' as const };
      const into = proof.targetUserId!;
      await lockAccounts(tx, [me, into]);
      if (await stillLeads(tx, proof) === 'moved') return { refused: 'identity_moved' as const };
      const [user] = await tx.select().from(users).where(eq(users.id, me)).limit(1);
      const carried = await carriesPurchase(tx, into);
      const joined = await joinAccounts(tx, { from: into, into: me, reason: 'merged', originSessionId: req.sessionId });
      await countAccount(tx, 'account.merged');
      // Its address freed with it, it becomes mine; a proof was of the old one.
      const [updated] = await tx.update(users).set({ email: proof.address!, emailVerified: true }).where(eq(users.id, me)).returning();
      await tx.update(sessions).set({ provedAt: null, provedBy: null }).where(eq(sessions.userId, me));
      await tx.update(identityProofs).set({ usedAt: new Date(), result: { merged: true, requestId: req.body.requestId, added: joined.added } }).where(eq(identityProofs.id, proof.id));
      const old = user.email && user.emailVerified && !isRelayAddress(user.email) ? normalizeEmail(user.email) : null;
      if (old) {
        try {
          await sendEmailMergedEmail(old, maskEmail(proof.address!), resolveLang(askedLang(req), user.language));
        } catch (err) {
          console.error('Merge e-mail failed:', loggableError(err));
          throw new SendFailed();
        }
      }
      return { updated, joined, proofId: proof.id, absorbed: into, carried };
    })).catch((err) => {
      if (err instanceof SendFailed) return { sendFailed: true as const };
      throw err;
    });
    if ('sendFailed' in outcome) { res.status(503).json({ error: 'The e-mail could not be sent', code: 'send_failed' }); return; }
    if ('refused' in outcome) {
      res.status(outcome.refused === 'identity_moved' ? 409 : 400).json({ error: 'The merge was refused', code: outcome.refused });
      return;
    }
    if ('again' in outcome) {
      const [user] = await db.select().from(users).where(eq(users.id, me)).limit(1);
      res.json({ ...(await profileOf(user)), added: outcome.again, ...outcome.said });
      return;
    }
    outcome.joined.afterCommit();
    notifySync(me, outcome.joined.rev);
    if (outcome.joined.added > 0) broadcast(me, 'trackers:added', { count: outcome.joined.added });
    const said = await afterJoin(outcome.proofId, outcome.absorbed, me, outcome.carried);
    res.json({ ...(await profileOf(outcome.updated)), added: outcome.joined.added, ...said });
  } catch (err) {
    console.error('Merge error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// The invitation to create an account (case 11): the app shows a threshold
// (3, then 7 coloured days) only when this call claims it — once, whatever
// the device, even if an answer is lost.
router.post('/invitation', requireAuth, validate(z.object({ threshold: z.union([z.literal(3), z.literal(7)]) })), async (req, res) => {
  try {
    const [claimed] = await db.update(users).set({ invitationsShown: req.body.threshold })
      .where(and(eq(users.id, req.userId!), lt(users.invitationsShown, req.body.threshold))).returning({ id: users.id });
    res.json({ claimed: !!claimed });
  } catch (err) {
    console.error('Invitation error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// The occasional Premium pop-up (chantier 6), claimed by the phone when its
// copy says a reason is due: each reason once whatever the device, one
// every UPSELL_EVERY_DAYS days, never in the account's first days, never
// after the refusals in a row, never to Premium — all checked in the one
// update, so that two phones at the same moment get one pop-up.
router.post('/upsell', requireAuth, validate(z.object({ trigger: z.string().max(40) })), async (req, res) => {
  try {
    const s = env.UPSELL;
    const trigger: string = req.body.trigger;
    if (!isTrigger(trigger, new Date(), s)) { res.status(400).json({ error: 'Unknown trigger' }); return; }
    const premium = await hasActiveSubscription(req.userId!);
    let claimed = false;
    if (s.on && triggerOn(trigger, s) && !premium) {
      const [row] = await db.update(users)
        .set({ upsellShown: sql`array_append(${users.upsellShown}, ${trigger}::text)`, upsellLastAt: sql`now()` })
        .where(and(
          eq(users.id, req.userId!),
          eq(users.upsellOff, false),
          sql`${users.createdAt} <= now() - make_interval(days => ${s.afterDays}::int)`,
          sql`(${users.upsellLastAt} is null or ${users.upsellLastAt} <= now() - make_interval(days => ${s.everyDays}::int))`,
          sql`not (${trigger}::text = any(${users.upsellShown}))`,
          sql`${refusalsInARow(s.refusalsSince)} < ${s.refusals}::int`,
        ))
        .returning({ id: users.id });
      claimed = row !== undefined;
    }
    const [user] = await db.select().from(users).where(eq(users.id, req.userId!)).limit(1);
    if (!user) { res.status(404).json({ error: 'User not found' }); return; }
    res.json({ claimed, upsell: upsellBlock(user, s, premium) });
  } catch (err) {
    console.error('Upsell error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

/** The refusals in a row that count, in SQL: none from before UPSELL_REFUSALS_SINCE (lib/upsell.ts, refusalsCounted). */
function refusalsInARow(since: Date | null) {
  return since
    ? sql`(case when ${users.upsellRefusedAt} is null or ${users.upsellRefusedAt} < ${since.toISOString()}::timestamptz then 0 else ${users.upsellRefusals} end)`
    : sql`${users.upsellRefusals}`;
}

// What the person did with the pop-up: the button (the refusals in a row
// start again) or not (one more). Only for the last pop-up shown, and a
// refusal only once per pop-up: an answer sent again after a lost reply
// never counts twice. Always the block, so the phone stays current.
router.post('/upsell/answer', requireAuth, validate(z.object({ trigger: z.string().max(40), tapped: z.boolean() })), async (req, res) => {
  try {
    const s = env.UPSELL;
    const { trigger, tapped } = req.body as { trigger: string; tapped: boolean };
    if (!isTriggerName(trigger)) { res.status(400).json({ error: 'Unknown trigger' }); return; }
    const last = sql`${users.upsellShown}[cardinality(${users.upsellShown})] = ${trigger}::text`;
    if (tapped) {
      await db.update(users).set({ upsellRefusals: 0 }).where(and(eq(users.id, req.userId!), last));
    } else {
      await db.update(users)
        .set({ upsellRefusals: sql`${refusalsInARow(s.refusalsSince)} + 1`, upsellRefusedAt: sql`now()` })
        .where(and(eq(users.id, req.userId!), last, sql`(${users.upsellRefusedAt} is null or ${users.upsellRefusedAt} < ${users.upsellLastAt})`));
    }
    const [user] = await db.select().from(users).where(eq(users.id, req.userId!)).limit(1);
    if (!user) { res.status(404).json({ error: 'User not found' }); return; }
    res.json({ upsell: upsellBlock(user, s, await hasActiveSubscription(req.userId!)) });
  } catch (err) {
    console.error('Upsell answer error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// The copies a phone still holds of accounts absorbed into this one (H25):
// their queues go under this account, then the copies are erased. Says
// nothing of any other account.
router.post('/absorbed', requireAuth, validate(z.object({ ids: z.array(z.guid()).max(20) })), async (req, res) => {
  try {
    res.json({ ids: await absorbedInto(db, req.body.ids, req.userId!) });
  } catch (err) {
    console.error('Absorbed error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// « Ce n'est pas moi qui l'ai créé » (case 70) from an invisible account,
// which has no session on the account its proof leads to: that account's
// password goes, its sessions end (password_changed). The proof stays good.
router.post('/identity/disown', requireAuth, validate(z.object({ token: z.string().min(20).max(100) })), async (req, res) => {
  try {
    const outcome = await db.transaction(async (tx) => {
      const proof = await proofOf(tx, req.body.token, req.userId!);
      // Only where case 70's notice was said: the code just proved an address
      // never proved before, on an account that has a password (review, M7).
      if (!proof || proof.usedAt || proof.expiresAt.getTime() < Date.now() || !proof.targetUserId || !proof.passwordNotice) return null;
      const [target] = await tx.update(users).set({ passwordHash: null, passwordChangedAt: new Date() })
        .where(eq(users.id, proof.targetUserId)).returning();
      const closing = await closeSessions(tx, proof.targetUserId, { reason: 'password_changed' });
      if (target?.email) await clearLoginFailures(tx, normalizeEmail(target.email)); // last (lock order)
      return closing;
    });
    if (!outcome) { res.status(400).json({ error: 'Unknown or spent proof', code: 'invalid_proof' }); return; }
    outcome.afterCommit();
    res.json({ ok: true });
  } catch (err) {
    console.error('Disown error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// « Mot de passe oublié » of app 1.4.0, on the e-mail codes (chantier 9,
// lot 2): a code only to an address that has an account, as before, sent
// without waiting, so that the answer and its time are the same for any.
router.post('/forgot-password', validate(emailSchema), async (req, res) => {
  try {
    const address = normalizeEmail(req.body.email);
    // Counted for every address — a code drawn whether it has an account or
    // not — so that the send limits say nothing; e-mailed only to an account.
    const issued = await issueEmailCode(address);
    const user = await findUserByEmail(db, address);
    if (user && issued.ok) {
      sendCodeEmail(address, issued.code, askedLang(req) ?? 'en').catch((err) => console.error('Forgot password e-mail failed:', loggableError(err)));
    }
    res.json({ ok: true });
  } catch (err) {
    console.error('Forgot password error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Its reset: the code, then a password under the new rule (case 78 applies
// it to any password set), in sentences app 1.4.0 shows as they are. Every
// session of the account ends (case 51).
router.post('/reset-password', validate(emailSchema.extend({
  code: z.string().regex(/^\d{6}$/),
  password: text({ min: 1, max: 512 }),
})), async (req, res) => {
  try {
    const address = normalizeEmail(req.body.email);
    const { code, password } = req.body;
    if (passwordProblems(password).length > 0) {
      res.status(400).json({ error: passwordRuleSentence, code: 'weak_password', missing: passwordProblems(password) });
      return;
    }
    const passwordHash = await argon2.hash(password, { type: argon2.argon2id });
    const outcome = await db.transaction(async (tx) => {
      const checked = await verifyEmailCode(tx, address, code);
      if (!checked.ok) return { refused: checked.code };
      const user = await findUserByEmail(tx, address);
      if (!user) return { refused: 'expired' as const };
      await tx.update(users).set({ passwordHash, passwordChangedAt: new Date(), emailVerified: true }).where(eq(users.id, user.id));
      const closing = await closeSessions(tx, user.id, { reason: 'password_changed' });
      await clearLoginFailures(tx, address); // last (lock order)
      return { closing };
    });
    if ('refused' in outcome) {
      res.status(400).json({ error: outcome.refused === 'code_spent' ? 'Too many attempts, request a new code' : 'Invalid or expired code', code: outcome.refused });
      return;
    }
    outcome.closing.afterCommit();
    res.json({ ok: true });
  } catch (err) {
    console.error('Reset password error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Delete account
router.delete('/account', requireAuth, async (req, res) => {
  try {
    const [user] = await db.select({ email: users.email, language: users.language }).from(users).where(eq(users.id, req.userId!)).limit(1);

    // Cascade delete handles pages, cells, legends, tokens. Its sessions are
    // remembered as ended by a deletion: another phone of the account learns
    // it at its next request or renewal and erases its copy (H24, case 50).
    const closing = await db.transaction(async (tx) => {
      // The codes that name the account first, then the account: the order of
      // a code's check, whose row the deletion's cascade would wait for.
      await holdCodesOf(tx, [req.userId!]);
      const ended = await closeSessions(tx, req.userId!, { reason: 'account_deleted' });
      await dropOffersOf(tx, req.userId!); // the offers of its trackers go with it (case 39)
      await forgetBuyer(tx, req.userId!); // no buyer any more of a purchase held elsewhere
      await tx.delete(users).where(eq(users.id, req.userId!));
      // Remembered 24 months, by its id only: its key, or a copy of its data
      // restored on a phone, never brings it back (chantier 9).
      await tx.insert(deletedAccounts).values({ userId: req.userId!, reason: 'deleted' }).onConflictDoNothing();
      await countAccount(tx, 'account.deleted');
      return ended;
    });
    closing.afterCommit();
    // RevenueCat forgets its customer too (docs/REGISTRE.md, fiche 4), best
    // effort: the account is gone either way, and a failure is logged.
    const forgotten = await rc().deleteCustomer(req.userId!);
    if (!forgotten.ok && forgotten.reason !== 'off') console.warn(`RevenueCat customer of a deleted account not deleted (${forgotten.reason})`);

    res.clearCookie('refreshToken', { path: '/api/auth' });

    if (user?.email) {
      sendAccountDeletedEmail(user.email, resolveLang(askedLang(req), user.language)).catch(err => console.error('Email send error:', loggableError(err)));
    }

    res.json({ ok: true });
  } catch (err) {
    console.error('Delete account error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Refresh
// Renew a session. The token presented is replaced; it stays good while
// its successor has never been used, so a renewal whose answer was lost on
// the way can be made again (the unused successor is dropped). Once the
// successor has served, the old token is refused, saying why.
router.post('/refresh', async (req, res) => {
  try {
    const token = req.body?.refreshToken || req.cookies?.refreshToken;
    if (!token) { refuse(res, 'invalid'); return; }

    const tokenH = hashToken(token);
    const [stored] = await db.select().from(refreshTokens).where(eq(refreshTokens.tokenHash, tokenH)).limit(1);
    if (!stored) {
      const [ended] = await db.select({ reason: endedSessions.reason }).from(endedSessions).where(eq(endedSessions.tokenHash, tokenH)).limit(1);
      refuse(res, (ended?.reason as EndCode | undefined) ?? 'invalid');
      return;
    }
    if (stored.expiresAt < new Date()) { refuse(res, 'invalid'); return; }

    // The profile rides along with the new token pair so the app can skip
    // the /me round-trip on cold start.
    const [user] = await db.select().from(users).where(eq(users.id, stored.userId)).limit(1);
    // Gone between the two reads: absorbed by another account (lot 3) says
    // `joined` or `merged` — never `account_deleted`, which erases the copy.
    if (!user) { refuse(res, (await goneReason(stored.userId)) ?? 'account_deleted'); return; }

    if (stored.replacedById) {
      const [successor] = await db.select({ id: refreshTokens.id, replacedById: refreshTokens.replacedById })
        .from(refreshTokens).where(eq(refreshTokens.id, stored.replacedById)).limit(1);
      // The successor has served (it was renewed in turn): this token is spent.
      if (successor?.replacedById) { refuse(res, 'invalid'); return; }
      // Never used: its answer was lost. Drop it and issue another.
      if (successor) await db.delete(refreshTokens).where(eq(refreshTokens.id, successor.id));
    }

    const next = await newRefreshToken(stored.userId, stored.sessionId);
    await touchLastSeen(stored.userId, { sessionId: stored.sessionId, device: deviceOf(req) });
    await db.update(refreshTokens).set({ replacedById: next.id }).where(eq(refreshTokens.id, stored.id));
    // The token before this one is no longer needed: its successor (this
    // one) has now served.
    await db.delete(refreshTokens).where(eq(refreshTokens.replacedById, stored.id));

    const accessToken = await signAccessToken(stored.userId, stored.sessionId);
    setRefreshCookie(res, next.token);
    res.json({ accessToken, refreshToken: next.token, ...(await withRestoreKey(req, stored.sessionId, user)) });
  } catch (err) {
    console.error('Refresh error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Get current user info (vip status, settings, etc.)
router.get('/me', requireAuth, async (req, res) => {
  try {
    const [user] = await db.select().from(users).where(eq(users.id, req.userId!)).limit(1);
    if (!user) { res.status(404).json({ error: 'User not found' }); return; }
    // `id` as before; the profile adds `kind` and `methods` (chantier 9).
    res.json({ id: user.id, ...(await profileOf(user)) });
  } catch (err) {
    console.error('Get me error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// « Mes appareils » (chantier 9, lot 5, case 79): the sessions of the
// account, the one asking marked, the most recently seen first. What each
// phone said it is, and when it last spoke — nothing else is known of them.
router.get('/devices', requireAuth, async (req, res) => {
  try {
    const rows = await db.select({ id: sessions.id, device: sessions.device, lastSeenAt: sessions.lastSeenAt }).from(sessions)
      .where(eq(sessions.userId, req.userId!)).orderBy(desc(sessions.lastSeenAt), desc(sessions.createdAt));
    res.json({ devices: rows.map((s) => ({ current: s.id === req.sessionId, device: s.device, lastSeenAt: s.lastSeenAt.toISOString() })) });
  } catch (err) {
    console.error('Devices error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Update user settings
const settingsSchema = z.object({
  theme: text({ max: 50 }).optional(),
  language: text({ max: 10 }).nullable().optional(),
  cursorId: text({ max: 50 }).optional(),
  cursorEnabled: z.boolean().optional(),
}).strict();

router.patch('/settings', requireAuth, validate(settingsSchema), async (req, res) => {
  try {
    const updates: Record<string, unknown> = {};
    if (req.body.theme !== undefined) updates.theme = req.body.theme;
    if (req.body.language !== undefined) updates.language = req.body.language;
    if (req.body.cursorId !== undefined) updates.cursorId = req.body.cursorId;
    if (req.body.cursorEnabled !== undefined) updates.cursorEnabled = req.body.cursorEnabled;

    if (Object.keys(updates).length === 0) {
      res.json({ ok: true });
      return;
    }

    // Each setting is an element of its own for the offline rule: theme,
    // language, cursor (its id and whether it is on go together).
    await db.transaction(async (tx) => {
      const rev = await nextRev(tx, req.userId!);
      await tx.update(users).set({
        ...updates,
        ...(updates.theme !== undefined ? { themeRev: rev } : {}),
        ...(updates.language !== undefined ? { languageRev: rev } : {}),
        ...(updates.cursorId !== undefined || updates.cursorEnabled !== undefined ? { cursorRev: rev } : {}),
      }).where(eq(users.id, req.userId!));
    });
    notifySync(req.userId!); // the account's other phones take the setting live
    res.json({ ok: true });
  } catch (err) {
    console.error('Update settings error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// « Déconnecter mes autres appareils » (case 52): every session of the
// account but this one ends, saying so. A token issued before sessions had
// ids cannot say which one is "this one": 401, the app renews and asks again.
router.post('/sessions/close-others', requireAuth, async (req, res) => {
  try {
    if (!req.sessionId) { res.status(401).json({ error: 'Renew the session first' }); return; }
    const closing = await db.transaction((tx) => closeSessions(tx, req.userId!, { except: req.sessionId, reason: 'session_revoked' }));
    closing.afterCommit();
    res.json({ closed: closing.closed.length });
  } catch (err) {
    console.error('Close other sessions error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// --- The Android restore key (chantier 9, lot 6, case 89) ---------------------
// Google Play services make a key pair on the phone and carry it to the
// person's next Android. A session makes its key (`/restore-key`); a phone
// without a session opens by the key it holds (`/restore`), which makes a
// NEW session of the same account — the one that made the key, and its key,
// stay as they were. The key is tied to its session (schema.ts): whatever
// closes that session makes the server forget it.
const restoreOrigins = acceptedOrigins(env.ANDROID_CERT_SHA256);
const restoreOff = (res: Response) => { res.status(404).json({ error: 'Not found' }); };

// What is written to the log of a key: why one was refused and the origin it
// came from, and each origin accepted while there is no list — once each,
// 200 lines at most. An origin is written only when it is the hash of a
// certificate (`loggableOrigin`): it is text a client sent. The reason is
// one of this server's own words. Nothing else is written.
const restoreSaid = new Set<string>();
function sayRestore(what: string, origin: string | null) {
  const line = `${what}, origin ${loggableOrigin(origin)}`;
  if (restoreSaid.has(line) || restoreSaid.size >= 200) return;
  restoreSaid.add(line);
  console.warn(`Restore key: ${line}`);
}
const sayOrigin = (origin: string) => { if (restoreOrigins === 'any') sayRestore('accepted (no ANDROID_CERT_SHA256)', origin); };

// The challenge a session makes its key with.
router.post('/restore-key/options', requireAuth, async (req, res) => {
  try {
    if (!env.RESTORE_KEYS) { restoreOff(res); return; }
    if (!req.sessionId) { res.status(401).json({ error: 'Renew the session first' }); return; }
    if (!env.RESTORE_KEYS_INVISIBLE && await isInvisible(db, req.userId!)) { restoreOff(res); return; }
    res.json({ options: creationOptions(await newChallenge(db, req.sessionId), env.RESTORE_KEY_RP_ID) });
  } catch (err) {
    console.error('Restore key options error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// The key a session's phone made: its public half is kept for that session,
// beside the ones it made before (the three newest: schema.ts). The same key
// may come from another session of the same account (a restored phone
// handed the key it holds): both rows live. Never from another account,
// never with another public key. `refreshToken`: the session's own, as
// proof that the phone holds the session and not its access token alone.
const RESTORE_KEYS_KEPT = 3;
router.post('/restore-key', requireAuth, validate(z.object({ response: z.record(z.string(), z.unknown()), refreshToken: z.string().min(1).max(512).optional() })), async (req, res) => {
  try {
    if (!env.RESTORE_KEYS) { restoreOff(res); return; }
    if (!req.sessionId) { res.status(401).json({ error: 'Renew the session first' }); return; }
    if (!env.RESTORE_KEYS_INVISIBLE && await isInvisible(db, req.userId!)) { restoreOff(res); return; }
    const sessionId = req.sessionId;
    const userId = req.userId!;
    const refused = (why: string, origin: string | null) => {
      sayRestore(`not kept (${why.slice(0, 40)})`, origin);
      res.status(400).json({ error: 'This restore key was not accepted', code: 'invalid' });
    };
    // With its refresh token in hand: a key opens sessions for as long as
    // this one lives, so an access token alone — fifteen minutes of a
    // session, should one ever leak — must not be enough to make one.
    const proof = typeof req.body.refreshToken === 'string' ? req.body.refreshToken : '';
    const [own] = proof === '' ? [] : await db.select({ id: refreshTokens.id }).from(refreshTokens)
      .where(and(eq(refreshTokens.tokenHash, hashToken(proof)), eq(refreshTokens.sessionId, sessionId), gt(refreshTokens.expiresAt, new Date()))).limit(1);
    if (!own) { refused('session', null); return; }
    const challenge = challengeOf(req.body.response);
    if (!challenge || !(await takeChallenge(db, challenge, sessionId))) { refused('challenge', null); return; }
    const checked = await checkRegistration(req.body.response, { challenge, origins: restoreOrigins, rpId: env.RESTORE_KEY_RP_ID, packageName: env.ANDROID_PACKAGE });
    if (!checked.ok) { refused(checked.why, checked.origin); return; }
    const outcome = await db.transaction(async (tx) => {
      // The account first, then the session (the order of a join, a deletion, a purge).
      await lockAccounts(tx, [userId]);
      // A closing under way finishes first: a key is never kept for a session that is going.
      const [alive] = await tx.select({ id: sessions.id }).from(sessions).where(and(eq(sessions.id, sessionId), eq(sessions.userId, userId))).for('share');
      if (!alive) return 'gone' as const;
      const same = await tx.select({ userId: restoreKeys.userId, publicKey: restoreKeys.publicKey }).from(restoreKeys).where(eq(restoreKeys.credId, checked.credId));
      if (same.some((k) => k.userId !== userId || k.publicKey !== checked.publicKey)) return 'foreign' as const;
      const had = await tx.select({ credId: restoreKeys.credId }).from(restoreKeys).where(eq(restoreKeys.sessionId, sessionId)).orderBy(desc(restoreKeys.createdAt));
      await tx.insert(restoreKeys).values({ sessionId, userId, credId: checked.credId, publicKey: checked.publicKey }).onConflictDoNothing();
      if (had.length === 0) await countAccount(tx, 'account.restore_key.made');
      // The keys this session made before stay good with it — one of them may
      // already be on the person's next phone — the three newest, this one included.
      const older = had.filter((k) => k.credId !== checked.credId).slice(RESTORE_KEYS_KEPT - 1).map((k) => k.credId);
      if (older.length > 0) await tx.delete(restoreKeys).where(and(eq(restoreKeys.sessionId, sessionId), inArray(restoreKeys.credId, older)));
      return 'kept' as const;
    });
    if (outcome === 'gone') { res.status(401).json({ error: 'Session ended', code: 'invalid' }); return; }
    if (outcome === 'foreign') { refused('foreign', checked.origin); return; }
    sayOrigin(checked.origin);
    res.json({ ok: true });
  } catch (err) {
    console.error('Restore key error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// The challenge a phone without a session signs with the key it holds.
router.post('/restore/options', async (_req, res) => {
  try {
    if (!env.RESTORE_KEYS) { restoreOff(res); return; }
    res.json({ options: requestOptions(await newChallenge(db, null), env.RESTORE_KEY_RP_ID) });
  } catch (err) {
    console.error('Restore options error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// A phone opens by the restore key it holds (case 89). In this order, and
// nothing is said of an account before the signature is good:
// the server's challenge, taken before anything is looked at (`invalid`:
// whoever presents none learns nothing of a key); the key's rows by its id
// (`forgotten`: no session has this key — said of an id alone, 32 random
// bytes that only the phone, Google and the server ever held); the
// signature, the origin and the relying party (`invalid`); one of its
// sessions still alive, locked (`forgotten`: closed, or its tokens ran
// out); then only what the account is. The account opened is the one of the key's row — never one the answer
// names (`userHandle` is not signed).
// An account without an identity is opened only on a phone that holds its
// copy or its mark (`holds`, principle 7: `not_here`), and gets the account
// key that phone drew (`key`, principle 4): it then reopens by itself.
// `requestId`: the same request asked again (its answer was lost) replaces
// the session it had opened.
router.post('/restore', validate(z.object({
  response: z.record(z.string(), z.unknown()),
  requestId: z.guid(),
  holds: z.array(z.guid()).max(20).optional(),
  key: z.string().regex(/^[A-Za-z0-9_-]{43}$/, 'A key is 32 bytes in base64url').optional(),
})), async (req, res) => {
  try {
    if (!env.RESTORE_KEYS) { restoreOff(res); return; }
    const { response, requestId, holds = [], key } = req.body as { response: Record<string, unknown>; requestId: string; holds?: string[]; key?: string };
    const credId = typeof response.id === 'string' ? response.id : null;
    type Refusal = { refused: 'forgotten' | 'invalid' | 'not_here' | 'key_needed' | 'invisible_off'; why?: string; origin?: string | null };
    type Opened = { user: typeof users.$inferSelect; opened: Awaited<ReturnType<typeof openSession>>; origin: string };
    const outcome = await db.transaction(async (tx): Promise<Refusal | Opened> => {
      // The server's own challenge first, taken before anything is looked at:
      // without one, nothing is said of a key — not even that no session has it.
      const challenge = challengeOf(response);
      if (!challenge || !(await takeChallenge(tx, challenge, null))) return { refused: 'invalid', why: 'challenge', origin: null };
      const rows = credId ? await tx.select().from(restoreKeys).where(eq(restoreKeys.credId, credId)) : [];
      if (rows.length === 0) return { refused: 'forgotten' };
      // One key, one account, one public half — whatever the table holds.
      if (rows.some((row) => row.userId !== rows[0].userId || row.publicKey !== rows[0].publicKey)) return { refused: 'invalid', why: 'ambiguous', origin: null };
      const checked = await checkAssertion(response, { challenge, origins: restoreOrigins, rpId: env.RESTORE_KEY_RP_ID, publicKey: rows[0].publicKey, packageName: env.ANDROID_PACKAGE });
      if (!checked.ok) return { refused: 'invalid', why: checked.why, origin: checked.origin };
      // The account first, then its sessions — the order of every other
      // transaction that takes both (a join, a deletion, a purge): never a
      // wait in a circle.
      const userId = rows[0].userId;
      const [user] = await lockAccounts(tx, [userId]);
      if (!user) return { refused: 'forgotten' };
      // A closing under way finishes first: the key of a session just closed
      // opens nothing. And the key is read again once its sessions are held:
      // a closing may have kept a session and forgotten its key (« everyone
      // else out » forgets the asker's own, lib/closeSessions.ts).
      const alive = await tx.select({ id: sessions.id }).from(sessions).where(and(
        inArray(sessions.id, rows.map((row) => row.sessionId)),
        sql`exists (select 1 from ${refreshTokens} where ${refreshTokens.sessionId} = ${sessions.id} and ${refreshTokens.expiresAt} > now())`,
      )).for('share');
      if (alive.length === 0) return { refused: 'forgotten' };
      const still = await tx.select({ sessionId: restoreKeys.sessionId }).from(restoreKeys)
        .where(and(eq(restoreKeys.credId, rows[0].credId), inArray(restoreKeys.sessionId, alive.map((session) => session.id)))).limit(1);
      if (still.length === 0) return { refused: 'forgotten' };
      const providers = (await tx.select({ provider: oauthAccounts.provider }).from(oauthAccounts).where(eq(oauthAccounts.userId, userId))).map((row) => row.provider);
      const kind = accountKind(user, providers).kind;
      const kept = invisibleRefusal(kind, userId, holds, key, env.RESTORE_KEYS_INVISIBLE);
      if (kept !== null) return { refused: kept };
      const lost = await tx.delete(sessions).where(and(eq(sessions.userId, userId), eq(sessions.restoreRequest, requestId))).returning({ id: sessions.id });
      const opened = await openSession(tx, userId, undefined, deviceOf(req));
      await tx.update(sessions).set({ restoreRequest: requestId }).where(eq(sessions.id, opened.sessionId));
      if (kind === 'invisible') await tx.insert(accountKeys).values({ userId, keyHash: hashToken(key!) }).onConflictDoNothing();
      if (lost.length === 0) await countAccount(tx, `account.restored.${kind}`);
      return { user, opened, origin: checked.origin };
    });
    if ('refused' in outcome) {
      const refusal = outcome;
      if (refusal.refused === 'invalid') sayRestore(`opened nothing (${(refusal.why ?? '').slice(0, 40)})`, refusal.origin ?? null);
      if (refusal.refused !== 'key_needed') await countAccount(db, `account.restore.refused.${refusal.refused}`);
      // The switch off answers as « not here » (the copy's path, case 85), counted apart.
      const conflict = refusal.refused === 'not_here' || refusal.refused === 'key_needed' || refusal.refused === 'invisible_off';
      res.status(conflict ? 409 : 401).json({ error: 'This restore key opens nothing', code: refusal.refused === 'invisible_off' ? 'not_here' : refusal.refused });
      return;
    }
    sayOrigin(outcome.origin);
    // A contact, as opening by the account key is: the automatic erasures count from it.
    await touchLastSeen(outcome.user.id);
    setRefreshCookie(res, outcome.opened.refreshToken);
    res.json({
      accessToken: outcome.opened.accessToken,
      refreshToken: outcome.opened.refreshToken,
      ...(await withRestoreKey(req, null, outcome.user)),
    });
  } catch (err) {
    console.error('Restore error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

// Logout. With the access token, as ever. Without one, by the session's own
// refresh token alone (lot 6): a sign-out made offline is told when the
// network returns — until then the server had forgotten nothing, restore
// key included (case 89). The same answer whether the token is known or not.
router.post('/logout', optionalAuth, async (req, res) => {
  try {
    if (!req.userId) {
      const told = req.body?.refreshToken || req.cookies?.refreshToken;
      if (typeof told !== 'string' || told === '') { res.status(401).json({ error: 'Missing token' }); return; }
      const [held] = await db.select({ sessionId: refreshTokens.sessionId }).from(refreshTokens).where(eq(refreshTokens.tokenHash, hashToken(told))).limit(1);
      if (held?.sessionId) await db.delete(sessions).where(eq(sessions.id, held.sessionId));
      res.clearCookie('refreshToken', { path: '/api/auth' });
      res.json({ ok: true });
      return;
    }
    // The whole session closes: every token of its chain goes with it (a
    // token left before the last renewal would otherwise still renew it).
    const token = req.body?.refreshToken || req.cookies?.refreshToken;
    const [owned] = token
      ? await db.select({ sessionId: refreshTokens.sessionId }).from(refreshTokens)
        .where(and(eq(refreshTokens.tokenHash, hashToken(token)), eq(refreshTokens.userId, req.userId!))).limit(1)
      : [];
    const sessionId = owned?.sessionId ?? req.sessionId;
    if (sessionId) await db.delete(sessions).where(and(eq(sessions.id, sessionId), eq(sessions.userId, req.userId!)));

    res.clearCookie('refreshToken', { path: '/api/auth' });
    res.json({ ok: true });
  } catch (err) {
    console.error('Logout error:', loggableError(err));
    res.status(500).json({ error: 'Server error' });
  }
});

export default router;
