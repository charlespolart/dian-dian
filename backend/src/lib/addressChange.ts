import { and, eq, gt, isNull, ne } from 'drizzle-orm';
import type { db as database } from '../db/index.js';
import type { Tx } from './revs.js';
import { emailChanges } from '../db/schema.js';

/**
 * Changing an account's address (chantier 9, lot 2, case 77): which proof
 * of the account it asks first, and which old addresses are held.
 */
export type ProofKind = 'code' | 'password' | 'provider';

/** Apple's relay addresses: no one reads them, so they prove nothing (case 77). */
export function isRelayAddress(email: string): boolean {
  return /@(privaterelay\.appleid\.com|private\.icloud\.com)$/i.test(email.trim());
}

/**
 * The proofs that do, by what the account is: a code to its address when
 * that address was proved and is read by someone; its password when the
 * address was never proved (an account of today, perhaps a mistyped one);
 * otherwise a new sign-in by a linked Apple or Google. Empty: nothing can
 * prove it (an invisible account attaches first, lot 3).
 */
export function proofsFor(user: { email: string | null; emailVerified: boolean; passwordHash: string | null }, providers: string[]): ProofKind[] {
  if (user.email && !isRelayAddress(user.email) && user.emailVerified) return ['code'];
  if (user.email && !isRelayAddress(user.email) && user.passwordHash) return ['password'];
  if (providers.length > 0) return ['provider'];
  if (user.passwordHash) return ['password'];
  return [];
}

/**
 * Whether [address] is the old address of a change that can still be
 * undone — another account's change, when [exceptUserId] is given (one's
 * own old address is not « another account's »).
 */
export async function isHeldAddress(executor: Tx | typeof database, address: string, exceptUserId?: string, now = new Date()): Promise<boolean> {
  const [held] = await executor.select({ id: emailChanges.id }).from(emailChanges)
    .where(and(
      eq(emailChanges.oldEmail, address), isNull(emailChanges.usedAt), gt(emailChanges.expiresAt, now),
      exceptUserId ? ne(emailChanges.userId, exceptUserId) : undefined,
    )).limit(1);
  return held !== undefined;
}
