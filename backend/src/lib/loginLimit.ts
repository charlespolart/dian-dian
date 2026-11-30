import argon2 from 'argon2';
import { eq, lt, sql } from 'drizzle-orm';
import { db } from '../db/index.js';
import type { Tx } from './revs.js';
import { loginFailures } from '../db/schema.js';

/**
 * The limit on passwords, per address (chantier 9, lot 2, case 76), after
 * the CNIL's recommendation of 2022 (deliberation 2022-100, §43): five
 * free tries, then a wait that doubles from one minute up to two hours —
 * at most 22 tries a day. A success, or a day without a failure, starts it
 * again. Kept per address whether it has an account or not: the limit says
 * nothing about one.
 */
const FREE = 5;

/** Seconds to wait after [failures] failures in a row. */
export function waitAfter(failures: number): number {
  return failures < FREE ? 0 : Math.min(2 * 60 * 60, 60 * 2 ** (failures - FREE));
}

/**
 * Reserves one try for [address], counted as a failure before the password
 * is checked (a success then clears it): tries made at the same time are
 * counted one after the other, never all past a count that reads 4.
 */
export async function reserveLoginTry(address: string): Promise<{ ok: true } | { ok: false; retryAfter: number }> {
  await db.insert(loginFailures).values({ address, failures: 0, lastFailedAt: new Date(0) }).onConflictDoNothing();
  const reserved = await db.execute(sql`
    update login_failures set
      failures = case when last_failed_at < now() - interval '24 hours' then 1 else failures + 1 end,
      last_failed_at = now()
    where address = ${address}
      and (failures < ${FREE}
        or last_failed_at < now() - interval '24 hours'
        -- the exponent capped: 2^7 minutes already exceeds the two hours, and a larger one overflows an interval
        or last_failed_at + least(interval '2 hours', interval '1 minute' * power(2, least(failures - ${FREE}, 7))) <= now())
    returning failures`);
  if (reserved.length > 0) return { ok: true };
  const [row] = await db.select().from(loginFailures).where(eq(loginFailures.address, address)).limit(1);
  const left = waitAfter(row.failures) - (Date.now() - row.lastFailedAt.getTime()) / 1000;
  return { ok: false, retryAfter: Math.max(1, Math.ceil(left)) };
}

/** A success: the count starts again. */
export async function clearLoginFailures(executor: Tx | typeof db, address: string): Promise<void> {
  await executor.delete(loginFailures).where(eq(loginFailures.address, address));
}

/** Counts a day old: over (hourly). */
export async function purgeLoginFailures(now = new Date()): Promise<void> {
  await db.delete(loginFailures).where(lt(loginFailures.lastFailedAt, new Date(now.getTime() - 24 * 60 * 60 * 1000)));
}

let dummy: Promise<string> | null = null;

/**
 * Checks [password] against [hash], or against a hash of nothing when there
 * is none (no account, or no password): the answer takes the same time.
 */
export async function passwordMatches(hash: string | null | undefined, password: string): Promise<boolean> {
  dummy ??= argon2.hash('no account behind this address', { type: argon2.argon2id });
  const matches = await argon2.verify(hash ?? await dummy, password);
  return matches && !!hash;
}

/** What a refused try says, for app 1.4.0, which shows it as it is. */
export function tooManyTriesText(retryAfter: number): string {
  const minutes = Math.ceil(retryAfter / 60);
  return minutes <= 1 ? 'Too many attempts. Try again in a minute.' : `Too many attempts. Try again in ${minutes} minutes.`;
}
