import { and, eq, lt, notExists, sql } from 'drizzle-orm';
import { db } from '../db/index.js';
import { deletedAccounts, endedSessions, refreshTokens, sessions, users } from '../db/schema.js';
import type { Device } from './device.js';
import type { Tx } from './revs.js';

/**
 * Why a session is over, as a refused request says it (chantier 9). The app
 * ends the session without trying to renew it for the first three; `invalid`
 * (expired, signed out, never known) goes through a renewal first.
 */
// identity_added: the invisible account received an identity from another
// device; joined / merged: the account was absorbed by another (lot 3);
// keys_merged: two invisible accounts were joined by the key (lot 5) — the
// phone goes on, on the account that stays, with the key it has.
export type EndReason = 'account_deleted' | 'password_changed' | 'session_revoked' | 'identity_added' | 'joined' | 'merged' | 'purged' | 'keys_merged' | 'invalid';

/** Whether a session still exists, or why it does not. One indexed read, no cache. */
export async function sessionStatus(sessionId: string): Promise<'alive' | EndReason> {
  const [alive] = await db.select({ id: sessions.id }).from(sessions).where(eq(sessions.id, sessionId)).limit(1);
  if (alive) return 'alive';
  const [ended] = await db.select({ reason: endedSessions.reason }).from(endedSessions)
    .where(eq(endedSessions.sessionId, sessionId)).limit(1);
  return (ended?.reason as EndReason | undefined) ?? 'invalid';
}

/**
 * Why the account is gone, if it is: `account_deleted` (asked for), or
 * `joined` / `merged` (absorbed by another account, lot 3 — never
 * `account_deleted`, which makes the phone erase its copy and its queue).
 */
export async function goneReason(userId: string): Promise<'account_deleted' | 'joined' | 'merged' | 'purged' | 'keys_merged' | null> {
  const [gone] = await db.select({ reason: deletedAccounts.reason }).from(deletedAccounts).where(eq(deletedAccounts.userId, userId)).limit(1);
  if (!gone) return null;
  // `purged` (an invisible account erased, cases 61 and 62): the phone keeps
  // its copy — never `account_deleted`, which would erase it (lot 4).
  return gone.reason === 'joined' || gone.reason === 'merged' || gone.reason === 'purged' || gone.reason === 'keys_merged' ? gone.reason : 'account_deleted';
}

/** A new session of [userId]: a sign-in, a sign-up, an account created. */
export async function newSession(userId: string, tx: Tx | typeof db = db, device: Device | null = null): Promise<string> {
  const [row] = await tx.insert(sessions).values({ userId, device }).returning({ id: sessions.id });
  return row.id;
}

/** Sessions whose every token has expired or gone: nothing can renew them. */
export async function purgeEmptySessions(): Promise<void> {
  await db.delete(sessions).where(notExists(
    db.select({ id: refreshTokens.id }).from(refreshTokens).where(eq(refreshTokens.sessionId, sessions.id)),
  ));
}

/**
 * The app spoke to the server for this account: its last contact, at most
 * once an hour (the erasures of invisible accounts count from it). With the
 * [session] that spoke: its own last contact, and the device it names when
 * it names one — at most once an hour too, or at once when the device
 * differs (« Mes appareils », case 79).
 */
export async function touchLastSeen(userId: string, session?: { sessionId?: string | null; device?: Device | null }): Promise<void> {
  await db.update(users).set({ lastSeenAt: sql`now()` })
    .where(and(eq(users.id, userId), lt(users.lastSeenAt, sql`now() - interval '1 hour'`)));
  if (!session?.sessionId) return;
  const device = session.device ?? null;
  const stale = lt(sessions.lastSeenAt, sql`now() - interval '1 hour'`);
  await db.update(sessions).set({ lastSeenAt: sql`now()`, ...(device ? { device } : {}) })
    .where(and(eq(sessions.id, session.sessionId), device ? sql`(${stale} or ${sessions.device} is distinct from ${device})` : stale));
}
