import { asc, desc, eq, sql } from 'drizzle-orm';
import type { db as database } from '../db/index.js';
import type { Tx } from './revs.js';
import { users } from '../db/schema.js';

/**
 * An address as the server keeps and compares it (chantier 9, lot 2): no
 * surrounding spaces, lower case. Every lookup, write, code, limit and
 * counter goes through it.
 */
export function normalizeEmail(email: string): string {
  return email.trim().toLowerCase();
}

/**
 * The account of an address, compared without case (accounts of today may
 * keep capitals). Two accounts that differ only by case: the exact address
 * wins, else the oldest.
 */
export async function findUserByEmail(executor: Tx | typeof database, typed: string) {
  const address = normalizeEmail(typed);
  const [user] = await executor.select().from(users)
    .where(sql`lower(${users.email}) = lower(${address})`)
    .orderBy(desc(eq(users.email, typed.trim())), asc(users.createdAt))
    .limit(1);
  return user;
}
