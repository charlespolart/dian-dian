/**
 * RevenueCat's id for the purchases the server knew before lot 4 (chantier 9,
 * lot 4). Run once at the deploy of the release, on the server, after the
 * migrations:
 *
 *   docker compose exec backend node dist/scripts/rcBackfill.js     (in the image)
 *   cd backend && npx tsx src/scripts/rcBackfill.ts [--dry-run]   (from a checkout)
 *
 * Each row without `rc_id` is searched at RevenueCat by its latest store id,
 * then its original one (lib/purchases.ts `learnRcId`); a second row found
 * for the same purchase is made one with it. Nothing else changes: who holds
 * what is the reconciliation's business, when the app or the webhook asks.
 * `--dry-run` searches and counts without writing. Safe to run again: rows
 * that know their id are skipped. Prints counts only.
 */
import { isNull } from 'drizzle-orm';
import { db } from '../db/index.js';
import { subscriptions } from '../db/schema.js';
import { env } from '../lib/env.js';
import { learnRcId } from '../lib/purchases.js';
import { startRevenueCat } from '../lib/revenuecat.js';

const dryRun = process.argv.includes('--dry-run');
const mode = startRevenueCat({ key: env.REVENUECAT_API_KEY, projectId: env.REVENUECAT_PROJECT_ID, stub: env.REVENUECAT_STUB, nodeEnv: process.env.NODE_ENV });
if (mode === 'off') {
  console.error('REVENUECAT_API_KEY is not set: nothing can be learnt.');
  process.exit(1);
}

const rows = await db.select({ original: subscriptions.originalTransactionId, latest: subscriptions.latestTransactionId })
  .from(subscriptions).where(isNull(subscriptions.rcId));
const counts: Record<string, number> = { known: 0, learnt: 0, merged: 0, not_found: 0, no_answer: 0 };
for (const row of rows) {
  counts[await learnRcId(row.original, row.latest, { dryRun })] += 1;
  await new Promise((resolve) => setTimeout(resolve, 300)); // well under RevenueCat's 480 calls a minute
}
console.log(`${dryRun ? 'Dry run: ' : ''}${rows.length} purchase(s) without a RevenueCat id (${mode}): `
  + `${counts.learnt} ${dryRun ? 'would learn it' : 'learnt'}, ${counts.merged} made one with a twin, `
  + `${counts.not_found} not found at RevenueCat, ${counts.no_answer} unanswered (run again), ${counts.known} learnt meanwhile.`);
await db.$client.end();
process.exit(counts.no_answer > 0 ? 2 : 0);
