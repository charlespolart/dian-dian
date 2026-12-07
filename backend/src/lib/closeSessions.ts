import { and, eq, inArray, ne } from 'drizzle-orm';
import type { Tx } from './revs.js';
import { endedSessions, refreshTokens, restoreKeys, sessions, users } from '../db/schema.js';
import type { EndReason } from './sessions.js';
import { closeSessionSockets } from './ws.js';

/**
 * Closes the sessions of [userId] (chantier 9): all of them, or all but
 * [except]. Each token of each session is remembered as ended with
 * [reason], so that the phone's next request and its next renewal both say
 * why. The sessions are locked first: a renewal of one of them waits for
 * the closing, so that no token escapes the memory. Returns the sessions
 * closed; [afterCommit] then closes their live channels — call it once the
 * transaction is committed.
 *
 * The account's row is held first, then its sessions — the order of every
 * opening of a session (routes/auth.ts, `holdAccount`), replays of a lost
 * answer included. Held `FOR NO KEY UPDATE`: it excludes an opening, which
 * holds it so too, and `lockAccounts` (`FOR UPDATE`), but not the key-share
 * lock every row that names the account takes (a renewal's token, a
 * change, an event) — those need not wait for a closing, and could
 * deadlock with it if they did (review of the out-of-lot batch, M7).
 *
 * And the Android restore keys (chantier 9, lot 6, case 89):
 * - EVERY session of the account is locked, the one that stays included,
 *   and the ones to close are read again afterwards: an opening by a
 *   restore key holds its key's session while it makes a new one, so the
 *   closing waits for it, and then sees the session it made — closed with
 *   the others (final review, I2);
 * - the keys of the session that stays are forgotten too: « everyone else
 *   out » leaves no key that opens the account from elsewhere, the asker's
 *   own included — a copy of it may sit on a phone not opened yet. That
 *   session is told at its next renewal that it has no key, and makes one
 *   (final review, M17). The keys of the sessions closed go with them.
 */
export async function closeSessions(
  tx: Tx,
  userId: string,
  { except, reason }: { except?: string | null; reason: Exclude<EndReason, 'invalid'> },
): Promise<{ closed: string[]; afterCommit: () => void }> {
  const where = and(eq(sessions.userId, userId), except ? ne(sessions.id, except) : undefined);
  // The account's row first, as every opening of a session takes it
  // (routes/auth.ts, `openSession`): a sign-in on its way either opened its
  // session before — it is closed below with the others — or waits for this
  // closing, and then reads its proof again on the account as it is now.
  await tx.select({ id: users.id }).from(users).where(eq(users.id, userId)).for('no key update');
  await tx.select({ id: sessions.id }).from(sessions).where(eq(sessions.userId, userId)).for('update');
  if (except) await tx.delete(restoreKeys).where(eq(restoreKeys.sessionId, except));
  const closing = (await tx.select({ id: sessions.id }).from(sessions).where(where).for('update')).map((s) => s.id);
  if (closing.length === 0) return { closed: [], afterCommit: () => {} };
  {
    const tokens = await tx.select({ tokenHash: refreshTokens.tokenHash, sessionId: refreshTokens.sessionId })
      .from(refreshTokens).where(inArray(refreshTokens.sessionId, closing));
    if (tokens.length > 0) {
      await tx.insert(endedSessions).values(tokens.map((t) => ({ tokenHash: t.tokenHash, sessionId: t.sessionId, reason })))
        .onConflictDoNothing();
    }
  }
  await tx.delete(sessions).where(inArray(sessions.id, closing));
  return { closed: closing, afterCommit: () => closeSessionSockets(closing, reason) };
}
