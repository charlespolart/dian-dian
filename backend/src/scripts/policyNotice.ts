/**
 * The e-mail that tells the accounts the privacy policy changed: its section
 * « Modifications » promises one for an important change, and the single
 * release rewrites it (Charles, 2026-12-09). Run once, on the release day,
 * after the backend's deploy, on the server:
 *
 *   docker compose exec backend node dist/scripts/policyNotice.js                 (counts, sends nothing)
 *   docker compose exec backend node dist/scripts/policyNotice.js --send          (sends — only on Charles's go)
 *   docker compose exec backend node dist/scripts/policyNotice.js --send --after <id>   (goes on after a stop)
 *
 * Every address of an account but Apple's relays and the test accounts
 * (lib/policyNotice.ts), in its account's language — the four versions when
 * the person never chose one in the app —, in the accounts' order;
 * one e-mail every 600 ms, under Resend's two a second. Stops at the first
 * refusal and says which id to go on after. Prints counts and ids, never an
 * address.
 */
import { and, asc, gt, isNotNull } from 'drizzle-orm';
import { db } from '../db/index.js';
import { users } from '../db/schema.js';
import { sendPolicyChangedEmail } from '../lib/email.js';
import { accountMailLang } from '../lib/emailTexts.js';
import { env } from '../lib/env.js';
import { loggableError } from '../lib/pgError.js';
import { policyNoticeAddress } from '../lib/policyNotice.js';

const send = process.argv.includes('--send');
const at = process.argv.indexOf('--after');
const after = at > 0 ? process.argv[at + 1] : null;
if (after !== null && !/^[0-9a-f-]{36}$/i.test(after ?? '')) {
  console.error('--after takes the id printed when the sending stopped.');
  process.exit(1);
}
if (send && !env.EMAIL_SEND) {
  console.error('EMAIL_SEND is off: nothing would leave. Nothing sent.');
  process.exit(1);
}

const rows = await db.select({ id: users.id, email: users.email, language: users.language }).from(users)
  .where(after ? and(isNotNull(users.email), gt(users.id, after)) : isNotNull(users.email))
  .orderBy(asc(users.id));
const told = rows.filter((row) => policyNoticeAddress(row.email));
const langs: Record<string, number> = { en: 0, fr: 0, 'zh-CN': 0, 'zh-TW': 0, unknown: 0 };
for (const row of told) langs[accountMailLang(row.language) ?? 'unknown'] += 1;
console.log(`${told.length} account(s) to tell${after ? ` after ${after}` : ''} (en ${langs.en}, fr ${langs.fr}, zh-CN ${langs['zh-CN']}, zh-TW ${langs['zh-TW']}, never chosen — the four versions — ${langs.unknown}); `
  + `${rows.length - told.length} address(es) left out (Apple relay or test account).`);
if (!send) {
  console.log('Nothing sent: run again with --send.');
  await db.$client.end();
  process.exit(0);
}

let sent = 0;
let last: string | null = after;
for (const row of told) {
  try {
    await sendPolicyChangedEmail(row.email!, accountMailLang(row.language));
  } catch (err) {
    console.error(`Stopped after ${sent} sent. Go on with: --send${last ? ` --after ${last}` : ''}`, loggableError(err));
    await db.$client.end();
    process.exit(2);
  }
  sent += 1;
  last = row.id;
  if (sent % 25 === 0) console.log(`${sent}/${told.length} sent, last ${last}`);
  await new Promise((resolve) => setTimeout(resolve, 600));
}
console.log(`${sent} sent${last ? `, last ${last}` : ''}.`);
await db.$client.end();
