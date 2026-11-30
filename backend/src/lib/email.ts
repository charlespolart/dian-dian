import { Resend } from 'resend';
import { env } from './env.js';
import { accountDeletedEmail, codeEmail, emailChangedEmail, emailMergedEmail, type MailLang } from './emailTexts.js';

const resend = new Resend(env.RESEND_API_KEY);

const FROM_EMAIL = 'contact@diandian.overridedev.com';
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
  await resend.emails.send({
    from: `${fromName} <${FROM_EMAIL}>`,
    to: opts.to,
    replyTo: opts.replyTo,
    subject: opts.subject,
    html: opts.html,
  });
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
