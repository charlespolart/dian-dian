/**
 * The measure of accounts (chantier 9, lot 3): counts only, no account,
 * in `sync_stats` under kinds `account.*` (scripts/prod-accounts.sql). Each
 * is counted inside the transaction of its fact — a rolled-back join counts
 * nothing — and never on a replayed request.
 *
 * Kinds: account.created.invisible / .code / .apple / .google,
 * account.signin.code, account.attached_later.<age>.<paid|free>,
 * account.joined.<age>.<paid|free> (an invisible account that got an
 * identity later, by attaching it or joining an account: how old it was,
 * and whether it had bought), account.merged, account.replaced (case 77),
 * account.deleted, account.codes_never_entered (addresses, per day);
 * lot 4: account.purged.12m / .30d (invisible accounts erased, cases 61 and
 * 62), account.taken_back (case 44), purchase.by_invisible (a purchase made
 * by an invisible account), purchase.kept_unresolved (rows a reconciliation
 * kept because RevenueCat could not find them or did not answer);
 * lot 5: account.found_by_key.device / .synced (« Les retrouver ici »: an
 * invisible account opened by a key found on the phone, in this device's
 * entry or in the one Apple synchronizes), account.keys_merged (two
 * invisible accounts joined by the key), account.created.copy (an account
 * made from a phone's copy: restored without its key, or « Continuer sans
 * compte avec les trackers de cet appareil »), account.copy.returned (an
 * account erased by the server, or never known, back under its id and key),
 * account.copy.refused_deleted (a copy of data deleted on request, case
 * 86), account.copy.replayed (a copy returned to its original with trackers
 * left to the phone's replay);
 * lot 6: account.restore_key.made (a session of an Android whose phone made
 * its restore key — not a key made again), account.restored.attached /
 * .invisible (a session opened by a restore key, once per request),
 * account.restore.refused.forgotten / .invalid / .not_here (a key that
 * opened nothing: its session closed; a signature, an origin or a challenge
 * refused; an account without an identity on a phone that does not hold it).
 */
import { sql } from 'drizzle-orm';
import type { db as database } from '../db/index.js';
import { syncStats } from '../db/schema.js';
import type { Tx } from './revs.js';
import { weekOf } from './syncStats.js';

const DAY_MS = 24 * 60 * 60 * 1000;

/** How long an account had lived: 0, 1–2, 3–6, 7–29 or 30+ days. */
export function ageBucket(createdAt: Date, now: Date): 'd0' | 'd1_2' | 'd3_6' | 'd7_29' | 'd30plus' {
  const days = Math.floor((now.getTime() - createdAt.getTime()) / DAY_MS);
  if (days < 1) return 'd0';
  if (days < 3) return 'd1_2';
  if (days < 7) return 'd3_6';
  if (days < 30) return 'd7_29';
  return 'd30plus';
}

/** The kind of an invisible account that got an identity later. */
export function laterKind(how: 'attached_later' | 'joined', createdAt: Date, now: Date, paid: boolean): string {
  return `account.${how}.${ageBucket(createdAt, now)}.${paid ? 'paid' : 'free'}`;
}

/** Adds [n] to [kind] for the week of [now], inside [ex]'s transaction. */
export async function countAccount(ex: Tx | typeof database, kind: string, now = new Date(), n = 1): Promise<void> {
  if (n <= 0) return;
  await ex.insert(syncStats).values({ week: weekOf(now), kind, count: n })
    .onConflictDoUpdate({ target: [syncStats.week, syncStats.kind], set: { count: sql`${syncStats.count} + excluded.count` } });
}
