/**
 * The four accounts of the store screenshots, one per app language, in the
 * LOCAL database (Charles, 2026-12-11: « fais plein de trackers, remplis
 * toutes les données »). Each gets a fresh random password, its language,
 * and the default theme; the trackers and their days come from
 * scripts/seed-stats-local.ts, run after this one for each account.
 * Writes « <language> <email> <password> » lines to the file given (never
 * to the terminal), read by the screenshots run.
 *
 *   cd backend && npx tsx scripts/seed-store-accounts.ts <out file> [prefix]
 *
 * [prefix] names another set of four (« promo »: the accounts of the promo
 * videos, promo-en@example.com…); « store » when absent. The file's name
 * starts with its set's: store-accounts.txt, promo-accounts.txt.
 */
import 'dotenv/config';
import { randomBytes } from 'node:crypto';
import { basename } from 'node:path';
import { writeFileSync } from 'node:fs';
import * as argon2 from 'argon2';
import { sql } from 'drizzle-orm';
import { db } from '../src/db/index.js';
import { users } from '../src/db/schema.js';
import { isLoopbackDatabase } from '../src/lib/loopback.js';

const LANGUAGES = ['en', 'fr', 'zhCN', 'zhTW'] as const;

async function main() {
  const out = process.argv[2];
  if (!out) throw new Error('usage: seed-store-accounts.ts <out file> [prefix]');
  const prefix = process.argv[3] ?? 'store';
  if (!/^[a-z]+$/.test(prefix)) throw new Error('prefix: lowercase letters only');
  // The file is named after its set: a prefix forgotten would give the
  // store accounts new passwords and write them into the other set's file.
  if (!basename(out).startsWith(`${prefix}-`)) throw new Error(`the « ${prefix} » accounts go to a file named ${prefix}-…, not ${basename(out)}`);
  if (!isLoopbackDatabase(process.env.DATABASE_URL)) throw new Error('Local database only');
  const lines: string[] = [];
  for (const language of LANGUAGES) {
    const email = `${prefix}-${language.toLowerCase()}@example.com`;
    const password = randomBytes(12).toString('base64url');
    const passwordHash = await argon2.hash(password, { type: argon2.argon2id });
    const [found] = await db.select({ id: users.id }).from(users).where(sql`lower(${users.email}) = ${email}`).limit(1);
    if (found) {
      await db.update(users).set({ passwordHash, emailVerified: true, language, theme: 'defaultTheme' }).where(sql`${users.id} = ${found.id}`);
    } else {
      await db.insert(users).values({ email, emailVerified: true, passwordHash, language, theme: 'defaultTheme' });
    }
    lines.push(`${language} ${email} ${password}`);
  }
  writeFileSync(out, lines.join('\n') + '\n', { mode: 0o600 });
  console.log(`${lines.length} accounts ready`);
  await db.$client.end();
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
