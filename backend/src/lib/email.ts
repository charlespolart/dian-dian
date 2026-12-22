import { Resend } from 'resend';
import { env } from './env.js';
import { accountDeletedEmail, codeEmail, emailChangedEmail, emailMergedEmail, policyChangedEmail, type MailLang } from './emailTexts.js';
import { MAIL_SENDER } from './siteHosts.js';

const resend = new Resend(env.RESEND_API_KEY);

const FROM_EMAIL = MAIL_SENDER;
const FROM_NAME = 'Dian Dian';

export interface EmailOptions {
  to: string;
  subject: string;
  html: string;
  /** Display name for the From header. Defaults to "Dian Dian". */
  fromName?: string;
  /** Address used when the recipient hits Reply. */
  replyTo?: string;
}

/**
 * Sends an e-mail — in production only (`EMAIL_SEND`, chantier 9, lot 2).
 * Elsewhere it is written to the log instead, so that the test suites never
 * mail anyone; a code shows there only outside production.
 */
export async function sendEmail(opts: EmailOptions): Promise<void> {
  if (!env.EMAIL_SEND) {
    const subject = process.env.NODE_ENV === 'production' ? opts.subject.replace(/\d/g, '•') : opts.subject;
    console.log(`email not sent (EMAIL_SEND off): ${subject}`);
    return;
  }
  const fromName = opts.fromName ?? FROM_NAME;
  await deliver(resend.emails, {
    from: `${fromName} <${FROM_EMAIL}>`,
    to: opts.to,
    replyTo: opts.replyTo,
    subject: opts.subject,
    html: opts.html,
  });
}

/** How long the provider has to take an e-mail. */
export const EMAIL_TIMEOUT_MS = 10_000;

/** What sends: Resend's `emails`, or a test's stand-in. */
export type Sender = {
  send(
    payload: { from: string; to: string; replyTo?: string; subject: string; html: string },
    options?: { signal?: AbortSignal },
  ): Promise<{ data: unknown; error: { name?: string; statusCode?: number | null; message?: string } | null }>;
};

/**
 * Hands [payload] to [sender], within [timeoutMs]. Throws when the provider
 * refused it — Resend answers `{ error }` and never throws, so a refused code
 * used to look sent (review of the out-of-lot batch, with M8) — or did not
 * answer in time: some routes send while they hold the account's row, and
 * every sign-in of that account waits behind them (M8). The error names the
 * provider's reason, never the address.
 */
export async function deliver(sender: Sender, payload: Parameters<Sender['send']>[0], timeoutMs = EMAIL_TIMEOUT_MS): Promise<void> {
  const { error } = await sender.send(payload, { signal: AbortSignal.timeout(timeoutMs) });
  if (error) throw new Error(`E-mail not sent: ${error.name ?? 'error'}${error.statusCode ? ` (${error.statusCode})` : ''}`);
}

// ---------------------------------------------------------------------------
// Templates (texts in lib/emailTexts.ts, four languages)
// ---------------------------------------------------------------------------

/** The code e-mail: the same text whether the address has an account or not. */
export async function sendCodeEmail(to: string, code: string, lang: MailLang) {
  await sendEmail({ to, ...codeEmail(lang, code) });
}

/** To the old address of an account whose address was replaced, with its undo link (case 77). */
export async function sendEmailChangedEmail(to: string, masked: string, link: string, lang: MailLang) {
  await sendEmail({ to, ...emailChangedEmail(lang, masked, link) });
}

export async function sendEmailMergedEmail(to: string, masked: string, lang: MailLang) {
  await sendEmail({ to, ...emailMergedEmail(lang, masked) });
}

export async function sendAccountDeletedEmail(to: string, lang: MailLang) {
  await sendEmail({ to, ...accountDeletedEmail(lang) });
}

/** The privacy policy changed (scripts/policyNotice.ts, once at the release). */
export async function sendPolicyChangedEmail(to: string, lang: MailLang | null) {
  await sendEmail({ to, ...policyChangedEmail(lang) });
}
