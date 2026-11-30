/**
 * An account to join, for the device test of « J'ai déjà un compte »
 * (chantier 9, lot 3), in the LOCAL database: an address with one tracker
 * and one day, and a code for that address known to the test (the code the
 * app then asks stays second to it, both valid). Prints the --dart-define
 * arguments the test takes; the test deletes the account.
 *
 *   cd backend && npx tsx scripts/seed-join-account.ts
 */
import 'dotenv/config';
import { sql } from 'drizzle-orm';
import { db } from '../src/db/index.js';
import { cells, emailCodes, pages, users } from '../src/db/schema.js';
import { codeDigest } from '../src/lib/codeDigest.js';
import { isLoopbackDatabase } from '../src/lib/loopback.js';

async function main() {
  if (!isLoopbackDatabase(process.env.DATABASE_URL)) throw new Error('Local database only');
  const email = `join-${Date.now()}@example.com`;
  const code = String(Math.floor(100000 + Math.random() * 900000));
  const [user] = await db.insert(users).values({ email, emailVerified: true, rev: 1 }).returning();
  const [page] = await db.insert(pages).values({ userId: user.id, title: 'Sport', rev: 1, editRev: 1, contentRev: 1 }).returning();
  const today = new Date();
  await db.insert(cells).values({ pageId: page.id, year: today.getFullYear(), month: today.getMonth() + 1, day: 1, color: '#A5D8FF', rev: 1, editRev: 1 });
  await db.insert(emailCodes).values({ address: email, codeDigest: codeDigest(email, code), expiresAt: sql`now() + interval '10 minutes'` });
  console.log(`--dart-define=JOIN_EMAIL=${email} --dart-define=JOIN_CODE=${code}`);
  await db.$client.end();
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
