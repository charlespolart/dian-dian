/**
 * The keys of invisible accounts (chantier 9). An account may have several
 * (lot 5): joining two invisible accounts by the key gives the one that
 * stays the keys of the one that goes, so that a device holding only that
 * one still has its way in (case 55: « continuent sur le compte qui reste »).
 * Attaching an identity, joining an attached account or deleting removes
 * them all. Only SHA-256 hashes are kept.
 */
import crypto from 'crypto';
import { eq } from 'drizzle-orm';
import type { db as database } from '../db/index.js';
import { accountKeys, deletedAccounts, oauthAccounts, users } from '../db/schema.js';
import { accountKind } from './accountKind.js';
import { hashToken } from './jwt.js';
import type { Tx } from './revs.js';

type Executor = Tx | typeof database;

/** Whether [key] is the one whose hash is [stored], in constant time. */
export function sameKey(stored: string, key: string): boolean {
  const a = Buffer.from(stored, 'hex');
  const b = Buffer.from(hashToken(key), 'hex');
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

/** Whether [key] is one of the keys of the account [userId]. */
export async function opensWith(ex: Executor, userId: string, key: string): Promise<boolean> {
  const held = await ex.select({ keyHash: accountKeys.keyHash }).from(accountKeys).where(eq(accountKeys.userId, userId));
  return held.some((k) => sameKey(k.keyHash, key));
}

/**
 * What a key is worth for the account it was made for:
 * - the account it opens — itself, or the one that absorbed it by the key
 *   (`moved`), followed as far as that goes;
 * - or why it opens nothing: `identity_added` (the account, or the one it
 *   went into, has an identity now), `joined` / `merged` (absorbed by an
 *   attached account), `account_deleted`, `purged`, `unknown` (never known
 *   here), `invalid` (not a key of that account).
 */
export type KeyVerdict =
  | { ok: true; userId: string; moved: boolean }
  | { ok: false; code: 'identity_added' | 'joined' | 'merged' | 'account_deleted' | 'purged' | 'unknown' | 'invalid' };

export async function resolveKey(ex: Executor, id: string, key: string): Promise<KeyVerdict> {
  let current = id;
  let moved = false;
  for (let hop = 0; hop < 8; hop++) {
    const [user] = await ex.select().from(users).where(eq(users.id, current)).limit(1);
    if (user) {
      const held = await ex.select({ keyHash: accountKeys.keyHash }).from(accountKeys).where(eq(accountKeys.userId, current));
      if (held.some((k) => sameKey(k.keyHash, key))) return { ok: true, userId: current, moved };
      if (held.length > 0) return { ok: false, code: 'invalid' };
      // No key left: it went when the account received an identity (lot 3).
      const providers = (await ex.select({ provider: oauthAccounts.provider }).from(oauthAccounts).where(eq(oauthAccounts.userId, current))).map((r) => r.provider);
      return { ok: false, code: accountKind(user, providers).kind === 'attached' ? 'identity_added' : 'invalid' };
    }
    const [gone] = await ex.select({ reason: deletedAccounts.reason, mergedInto: deletedAccounts.mergedInto }).from(deletedAccounts)
      .where(eq(deletedAccounts.userId, current)).limit(1);
    if (!gone) return { ok: false, code: 'unknown' };
    if (gone.reason === 'keys_merged' && gone.mergedInto) {
      current = gone.mergedInto;
      moved = true;
      continue;
    }
    if (gone.reason === 'joined' || gone.reason === 'merged' || gone.reason === 'purged') return { ok: false, code: gone.reason };
    return { ok: false, code: 'account_deleted' };
  }
  return { ok: false, code: 'unknown' };
}

/** What `keys/peek` says of a key that opens nothing (case 80). */
export function peekState(code: Exclude<KeyVerdict, { ok: true }>['code']): 'attached' | 'deleted' | 'purged' | 'unknown' {
  if (code === 'identity_added' || code === 'joined' || code === 'merged') return 'attached';
  if (code === 'account_deleted') return 'deleted';
  return code === 'purged' ? 'purged' : 'unknown';
}

/** The keys of [from] become keys of [into] (two invisible accounts joined by the key). */
export async function keysFollow(tx: Tx, hashes: string[], into: string): Promise<void> {
  if (hashes.length === 0) return;
  await tx.insert(accountKeys).values(hashes.map((keyHash) => ({ userId: into, keyHash }))).onConflictDoNothing();
}
