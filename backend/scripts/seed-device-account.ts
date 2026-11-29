/**
 * An account by address and password for the device tests, in the LOCAL
 * database (chantier 9, lot 2: no route creates one any more). Prints the
 * --dart-define arguments the test takes; the test deletes the account.
 *
 *   cd backend && npx tsx scripts/seed-device-account.ts
 */
import 'dotenv/config';
import * as argon2 from 'argon2';
import { db } from '../src/db/index.js';
import { users } from '../src/db/schema.js';
import { isLoopbackDatabase } from '../src/lib/loopback.js';

async function main() {
  if (!isLoopbackDatabase(process.env.DATABASE_URL)) throw new Error('Local database only');
  const email = `device-${Date.now()}@example.com`;
  const password = 'Device-password-123';
  await db.insert(users).values({ email, emailVerified: true, passwordHash: await argon2.hash(password, { type: argon2.argon2id }) });
  console.log(`--dart-define=DEVICE_EMAIL=${email} --dart-define=DEVICE_PASSWORD=${password}`);
  await db.$client.end();
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
