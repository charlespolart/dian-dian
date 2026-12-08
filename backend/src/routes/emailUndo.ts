import express, { Router, type Request, type Response } from 'express';
import { and, eq, gt, gte, isNull } from 'drizzle-orm';
import { db } from '../db/index.js';
import { emailChanges, oauthAccounts, users } from '../db/schema.js';
import { closeSessions } from '../lib/closeSessions.js';
import { findUserByEmail } from '../lib/emailAddress.js';
import { undoPage } from '../lib/emailTexts.js';
import { hashToken } from '../lib/jwt.js';
import { maskEmail } from '../lib/maskEmail.js';
import { detectLang, fromThisSite, layout, type Lang } from './legal.js';
import { loggableError } from '../lib/pgError.js';

/**
 * The link sent to the old address of an account whose address changed
 * (chantier 9, lot 2, case 77). Opening it only shows the page (mail
 * scanners follow links); its button undoes the change: the old address
 * back, the identities and the password added since removed, the account's
 * other undo links spent, every session closed.
 */
const router = Router();

const escape = (text: string) => text.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

function page(res: Response, lang: Lang, body: string, status = 200) {
  // The page depends on its link: never cached; its form posts to this site.
  res.set('Cache-Control', 'no-store');
  res.set('Referrer-Policy', 'same-origin');
  res.status(status).type('html').send(layout(undoPage.title[lang], `<h1>${undoPage.title[lang]}</h1>${body}`, lang));
}

const said = (text: string) => `<p>${escape(text)}</p>`;

/** The change a link undoes, while it can. */
async function pending(token: string) {
  const [row] = await db.select().from(emailChanges)
    .where(and(eq(emailChanges.tokenHash, hashToken(token)), isNull(emailChanges.usedAt), gt(emailChanges.expiresAt, new Date()))).limit(1);
  return row;
}

const tokenOf = (value: unknown) => (typeof value === 'string' && /^[A-Za-z0-9_-]{43}$/.test(value) ? value : null);

router.get('/account/email-undo', async (req: Request, res: Response) => {
  const lang = detectLang(req);
  try {
    const token = tokenOf(req.query.token);
    const row = token ? await pending(token) : undefined;
    if (!token || !row) { page(res, lang, said(undoPage.invalid[lang])); return; }
    page(res, lang, `${said(undoPage.ask[lang].replace('{masked}', maskEmail(row.newEmail)))}
    <form method="post" action="/account/email-undo?lang=${lang}" style="margin-top:20px;text-align:center;">
      <input type="hidden" name="token" value="${escape(token)}" />
      <button type="submit" style="padding:12px 28px;background:#d8e8c8;border:2px solid #b0c8a0;border-radius:10px;color:#708060;font:inherit;font-weight:600;cursor:pointer;">${escape(undoPage.button[lang])}</button>
    </form>`);
  } catch (err) {
    console.error('Address undo page error:', loggableError(err));
    res.status(500).type('text').send('Server error');
  }
});

router.post('/account/email-undo', express.urlencoded({ extended: false, limit: '1kb' }), async (req: Request, res: Response) => {
  const lang = detectLang(req);
  // Only this site's own page acts: a form elsewhere must not undo for someone.
  if (!fromThisSite(req)) { res.status(403).type('text').send('Forbidden'); return; }
  try {
    const token = tokenOf((req.body as { token?: unknown } | undefined)?.token);
    if (!token) { page(res, lang, said(undoPage.invalid[lang])); return; }
    const outcome = await db.transaction(async (tx) => {
      const [row] = await tx.select().from(emailChanges)
        .where(and(eq(emailChanges.tokenHash, hashToken(token)), isNull(emailChanges.usedAt), gt(emailChanges.expiresAt, new Date())))
        .for('update').limit(1);
      if (!row) return 'invalid' as const;
      const holder = await findUserByEmail(tx, row.oldEmail);
      if (holder && holder.id !== row.userId) return 'taken' as const;
      const [user] = await tx.select().from(users).where(eq(users.id, row.userId)).limit(1);
      if (!user) return 'invalid' as const;
      const passwordSince = user.passwordChangedAt !== null && user.passwordChangedAt > row.createdAt;
      await tx.update(users).set({
        email: row.oldEmail,
        emailVerified: true,
        ...(passwordSince ? { passwordHash: null, passwordChangedAt: new Date() } : {}),
      }).where(eq(users.id, user.id));
      // Linked since the change, or with it (an empty account it replaced, case 77).
      await tx.delete(oauthAccounts).where(and(eq(oauthAccounts.userId, user.id), gte(oauthAccounts.createdAt, row.createdAt)));
      // This link and the account's other ones are spent: a later change's
      // link cannot put back what this one undid.
      await tx.update(emailChanges).set({ usedAt: new Date() }).where(and(eq(emailChanges.userId, user.id), isNull(emailChanges.usedAt)));
      return closeSessions(tx, user.id, { reason: 'session_revoked' });
    });
    if (outcome === 'invalid') { page(res, lang, said(undoPage.invalid[lang])); return; }
    if (outcome === 'taken') { page(res, lang, said(undoPage.taken[lang])); return; }
    outcome.afterCommit();
    page(res, lang, said(undoPage.done[lang]));
  } catch (err) {
    console.error('Address undo error:', loggableError(err));
    res.status(500).type('text').send('Server error');
  }
});

export default router;
