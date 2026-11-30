import { randomInt, timingSafeEqual } from 'node:crypto';
import { eq, lt } from 'drizzle-orm';
import { db } from '../db/index.js';
import { emailCodes } from '../db/schema.js';
import { countAccount } from './accountCounts.js';
import type { Tx } from './revs.js';
import { codeDigest } from './codeDigest.js';

/**
 * The e-mail code (chantier 9, lot 2; rules « Identité »): 6 digits, 10
 * minutes, 5 tries, kept as an HMAC — the latest code, and the one before
 * until its own expiry. Sends are capped per address and network in
 * index.ts (5 a quarter of an hour, 10 a day), and per address here, to
 * bound what an inbox receives: 15 a quarter of an hour, 30 a day (case 72).
 */
const CODE_MS = 10 * 60 * 1000;
const WINDOW_MS = 15 * 60 * 1000;
const WINDOW_SENDS = 15;
const DAY_MS = 24 * 60 * 60 * 1000;
const DAY_SENDS = 30;
const TRIES = 5;

export type IssueResult = { ok: true; code: string } | { ok: false; retryAfter: number };

const secondsLeft = (start: Date, length: number, now: Date) => Math.max(1, Math.ceil((start.getTime() + length - now.getTime()) / 1000));

/**
 * Draws a new code for [address] (normalized), replacing the one before,
 * within the send limits. The caller sends it.
 */
export async function issueEmailCode(address: string, now = new Date()): Promise<IssueResult> {
  return db.transaction(async (tx) => {
    await tx.insert(emailCodes).values({ address, codeDigest: '', expiresAt: now, windowStart: now, dayStart: now }).onConflictDoNothing();
    const [row] = await tx.select().from(emailCodes).where(eq(emailCodes.address, address)).for('update');
    let { windowStart, windowSends, dayStart, daySends } = row;
    if (now.getTime() - windowStart.getTime() >= WINDOW_MS) { windowStart = now; windowSends = 0; }
    if (now.getTime() - dayStart.getTime() >= DAY_MS) { dayStart = now; daySends = 0; }
    if (daySends >= DAY_SENDS) return { ok: false, retryAfter: secondsLeft(dayStart, DAY_MS, now) } as const;
    if (windowSends >= WINDOW_SENDS) return { ok: false, retryAfter: secondsLeft(windowStart, WINDOW_MS, now) } as const;
    const code = randomInt(0, 1_000_000).toString().padStart(6, '0');
    // The code before stays good to its expiry, unless it was used.
    const keepPrev = !row.usedAt && row.codeDigest !== '' && row.expiresAt.getTime() > now.getTime();
    await tx.update(emailCodes).set({
      prevCodeDigest: keepPrev ? row.codeDigest : null,
      prevExpiresAt: keepPrev ? row.expiresAt : null,
      codeDigest: codeDigest(address, code), attempts: 0, expiresAt: new Date(now.getTime() + CODE_MS), sentAt: now,
      windowStart, windowSends: windowSends + 1, dayStart, daySends: daySends + 1,
      usedAt: null, requestId: null, userId: null, sessionId: null, created: null, passwordNotice: null,
    }).where(eq(emailCodes.address, address));
    return { ok: true, code } as const;
  });
}

export type CodeRefusal = 'wrong_code' | 'code_spent' | 'expired';
export type VerifyResult =
  | { ok: true; replay: false }
  | { ok: true; replay: true; userId: string; sessionId: string | null; created: boolean; passwordNotice: boolean }
  | { ok: false; code: CodeRefusal };

function same(a: string, b: string): boolean {
  const x = Buffer.from(a, 'hex');
  const y = Buffer.from(b, 'hex');
  return x.length === y.length && timingSafeEqual(x, y);
}

/**
 * Checks [code] for [address] inside [tx], which holds the row until it
 * ends: tries made at the same time are counted one after the other. A
 * wrong try is counted in the same transaction, which the caller commits
 * even when it refuses. A code already used, presented again with the same
 * [requestId] within 10 minutes of its use, is the same request whose
 * answer was lost (case 22): it gives what it gave.
 */
export async function verifyEmailCode(tx: Tx, address: string, code: string, requestId?: string, now = new Date()): Promise<VerifyResult> {
  const [row] = await tx.select().from(emailCodes).where(eq(emailCodes.address, address)).for('update');
  if (!row || !row.codeDigest) return { ok: false, code: 'expired' };
  const digest = codeDigest(address, code);
  const matches = same(row.codeDigest, digest);
  const matchesPrev = !row.usedAt && row.prevCodeDigest !== null && row.prevExpiresAt !== null
    && row.prevExpiresAt.getTime() >= now.getTime() && same(row.prevCodeDigest, digest);
  if (row.usedAt) {
    const replay = matches && requestId !== undefined && row.requestId === requestId && row.userId !== null
      && now.getTime() - row.usedAt.getTime() < CODE_MS;
    return replay
      ? { ok: true, replay: true, userId: row.userId!, sessionId: row.sessionId, created: row.created === true, passwordNotice: row.passwordNotice === true }
      : { ok: false, code: 'expired' };
  }
  if (row.attempts >= TRIES) return { ok: false, code: 'code_spent' };
  if (matchesPrev) {
    await tx.update(emailCodes).set({ usedAt: now, requestId: requestId ?? null, prevCodeDigest: null, prevExpiresAt: null }).where(eq(emailCodes.address, address));
    return { ok: true, replay: false };
  }
  if (row.expiresAt.getTime() < now.getTime()) return { ok: false, code: 'expired' };
  if (!matches) {
    const attempts = row.attempts + 1;
    await tx.update(emailCodes).set({ attempts }).where(eq(emailCodes.address, address));
    return { ok: false, code: attempts >= TRIES ? 'code_spent' : 'wrong_code' };
  }
  await tx.update(emailCodes).set({ usedAt: now, requestId: requestId ?? null }).where(eq(emailCodes.address, address));
  return { ok: true, replay: false };
}

/** What a used code opened, kept for its replay. */
export async function recordCodeUse(
  tx: Tx,
  address: string,
  use: { userId?: string; sessionId: string; created?: boolean; passwordNotice?: boolean },
): Promise<void> {
  await tx.update(emailCodes).set(use).where(eq(emailCodes.address, address));
}

/** Codes whose last send is a day old: their limits and replays are over. */
export async function purgeEmailCodes(now = new Date()): Promise<void> {
  const gone = await db.delete(emailCodes).where(lt(emailCodes.sentAt, new Date(now.getTime() - DAY_MS))).returning({ usedAt: emailCodes.usedAt });
  // The measure (lot 3): codes sent and never typed — one row per address, so per address and day.
  await countAccount(db, 'account.codes_never_entered', now, gone.filter((r) => r.usedAt === null).length);
}
