import express from 'express';
import helmet from 'helmet';
import cors from 'cors';
import cookieParser from 'cookie-parser';
import rateLimit from 'express-rate-limit';
import { createServer } from 'http';
import path from 'path';
import { readFileSync } from 'fs';
import { fileURLToPath } from 'url';
import { sql, lt } from 'drizzle-orm';
import { refreshTokens, emailChanges, identityProofs, accountNotices } from './db/schema.js';
import { purgeEmailCodes } from './lib/emailCodes.js';
import { purgeLoginFailures } from './lib/loginLimit.js';
import { env } from './lib/env.js';
import { db } from './db/index.js';
import { RETENTION_PURGE_EVERY_MS, runInvisibleErasures, runRetentionPurge } from './lib/retention.js';
import { setupWebSocket } from './lib/ws.js';
import { purgeEmptySessions } from './lib/sessions.js';
import { acceptedOrigins, purgeRestoreChallenges } from './lib/restoreKeys.js';
import { addressKey } from './lib/addressKey.js';
import { testTokensAllowed } from './lib/identityGuard.js';
import { rcStub, startRevenueCat } from './lib/revenuecat.js';
import authRoutes from './routes/auth.js';
import pagesRoutes from './routes/pages.js';
import cellsRoutes from './routes/cells.js';
import legendsRoutes from './routes/legends.js';
import legalRoutes, { detectLang, notFoundPage } from './routes/legal.js';
import emailUndoRoutes from './routes/emailUndo.js';
import landingRoutes from './routes/landing.js';
import purchaseRoutes from './routes/purchase.js';
import bootstrapRoutes from './routes/bootstrap.js';
import statsRoutes from './routes/stats.js';
import eventsRoutes from './routes/events.js';
import syncRoutes from './routes/sync.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

// The running version, read from package.json (next to dist/ in the image,
// next to src/ in dev). ops/scripts/deploy-prod.sh waits for /api/health to
// report the version it just installed.
const VERSION = (JSON.parse(readFileSync(path.join(__dirname, '../package.json'), 'utf8')) as { version: string }).version;

if (testTokensAllowed(env.OAUTH_TEST_TOKENS, process.env.NODE_ENV)) {
  console.warn('OAUTH_TEST_TOKENS is on: test tokens stand for Apple and Google (refused in production)');
}

// RevenueCat (chantier 9, lot 4). The stub in production throws here: the
// server does not start.
switch (startRevenueCat({ key: env.REVENUECAT_API_KEY, projectId: env.REVENUECAT_PROJECT_ID, stub: env.REVENUECAT_STUB, nodeEnv: process.env.NODE_ENV })) {
  case 'off':
    console.warn('REVENUECAT_API_KEY is not set: purchases follow the webhook alone, RevenueCat is never asked');
    break;
  case 'stub':
    console.warn('REVENUECAT_STUB is on: RevenueCat is a stub in memory, set through /api/test/revenuecat (refused in production)');
    break;
  case 'live':
    break;
}

const app = express();
const server = createServer(app);

// Trust proxy (behind nginx)
app.set('trust proxy', 1);

// Security. CSP is tuned for the server-rendered landing + legal pages, which
// use inline <style>, inline <script> and inline event handlers. Their fonts
// are served from here (public/fonts): the pages load nothing from a third
// party, and the policy allows no other host.
// No user-controlled HTML is rendered (the ?lang param is allow-listed), so
// 'unsafe-inline' here carries no real XSS risk. The mobile app hits /api/*
// (JSON) — CSP is a browser directive and does not affect it.
app.use(helmet({
  contentSecurityPolicy: {
    useDefaults: true,
    directives: {
      defaultSrc: ["'self'"],
      imgSrc: ["'self'", 'data:'],
      styleSrc: ["'self'", "'unsafe-inline'"],
      fontSrc: ["'self'"],
      scriptSrc: ["'self'", "'unsafe-inline'"],
      scriptSrcAttr: ["'unsafe-inline'"],
      connectSrc: ["'self'"],
      frameAncestors: ["'none'"],
      baseUri: ["'self'"],
      formAction: ["'self'"],
      objectSrc: ["'none'"],
    },
  },
}));
app.use(cors({ origin: env.CORS_ORIGIN, credentials: true }));
// A phone's whole copy (chantier 9, lot 5): its own, larger reader, before
// the reader of every other route — which then finds the body already read.
// An account made from a copy is created without proof, like an invisible
// account, and each request may weigh megabytes: its own, smaller budget,
// spent BEFORE the body is read (review of lot 5, I1) — nobody makes the
// server parse 20 MB without a limit. A lost answer is asked again, and the
// phones of a household share an address.
const copyLimiter = rateLimit({
  windowMs: 60 * 60 * 1000, // 1 hour
  max: Number(process.env.COPIES_PER_HOUR ?? 10),
  keyGenerator: (req) => addressKey(req.ip), // an IPv6 customer by its /56
  message: { error: 'Too many copies sent from this network', code: 'too_many' },
});
app.post('/api/auth/copy', copyLimiter, express.json({ limit: '20mb' }));
app.use(express.json({ limit: '1mb' }));
app.use(cookieParser());

// Dev-only request log: one line per API call with status, duration and
// response size — the quickest way to see how many round-trips a screen
// costs. Never enabled in production (log volume + no PII policy).
if (process.env.NODE_ENV !== 'production') {
  app.use('/api', (req, res, next) => {
    const started = process.hrtime.bigint();
    res.on('finish', () => {
      const ms = Number(process.hrtime.bigint() - started) / 1e6;
      const size = res.getHeader('content-length') ?? '-';
      console.log(`${req.method} ${req.originalUrl} → ${res.statusCode} ${ms.toFixed(1)}ms ${size}B`);
    });
    next();
  });
}

// Rate limiting. IP-keyed (trust proxy is set → real client IP via Caddy's
// X-Forwarded-For). Login/register brute-force, plus password-reset and OAuth
// which either send email (spam/cost) or run JWKS verification (cost).
/**
 * A limiter's refusal, with a code and a wait the app reads (chantier 9,
 * lot 2): `too_many_attempts` for sign-ins, `too_many_codes` for codes.
 */
const refusedWith = (code: string, error: string) => (req: express.Request, res: express.Response) => {
  const resetTime = (req as express.Request & { rateLimit?: { resetTime?: Date } }).rateLimit?.resetTime;
  const retryAfter = resetTime ? Math.max(1, Math.ceil((resetTime.getTime() - Date.now()) / 1000)) : 900;
  res.status(429).json({ error, code, retryAfter });
};

const authLimiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 min
  max: 30,
  handler: refusedWith('too_many_attempts', 'Too many attempts, try again in 15 minutes'),
});
// The routes of a signed-in account's proofs and of the e-mail codes have
// their own budget, so that a crowded network's sign-ins never spend it.
const accountLimiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 min
  max: 60,
  keyGenerator: (req) => addressKey(req.ip),
  handler: refusedWith('too_many_attempts', 'Too many attempts, try again in 15 minutes'),
});
// E-mail codes, per network (chantier 9, lot 2): one budget for
// /email/code and /forgot-password together, counted before any account is
// looked up, so that a refusal never says whether an address has one. Per
// address, lib/emailCodes.ts caps the sends.
const codeLimiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 min
  max: 20,
  keyGenerator: (req) => addressKey(req.ip),
  handler: refusedWith('too_many_codes', 'Too many codes requested'),
});
// Per address AND network: 5 a quarter of an hour, 10 a day. A stranger
// spending them blocks only their own network's sends to that address; the
// address's own caps (lib/emailCodes.ts) bound what its inbox receives.
const codePairKey = (req: express.Request) => {
  const email = typeof req.body?.email === 'string' ? req.body.email.trim().toLowerCase() : '';
  return `${email}|${addressKey(req.ip)}`;
};
const codePairLimiter = rateLimit({
  windowMs: 15 * 60 * 1000, max: 5, keyGenerator: codePairKey, handler: refusedWith('too_many_codes', 'Too many codes requested'),
});
const codePairDailyLimiter = rateLimit({
  windowMs: 24 * 60 * 60 * 1000, max: 10, keyGenerator: codePairKey, handler: refusedWith('too_many_codes', 'Too many codes requested'),
});

// Product events are cheap but unbounded by design: cap them per IP.
const eventsLimiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 min
  max: 120,
  message: { error: 'Too many events' },
});

// Routes
// Invisible accounts (chantier 9): created without proof, so their number
// is capped per address — generous for a shared network, not for a robot.
// Over it, the app keeps writing on the phone and tries again later (case 6).
const invisibleLimiter = rateLimit({
  windowMs: 60 * 60 * 1000, // 1 hour
  max: Number(process.env.INVISIBLE_PER_HOUR ?? 30),
  keyGenerator: (req) => addressKey(req.ip), // an IPv6 customer by its /56
  message: { error: 'Too many accounts created from this network', code: 'too_many' },
});
// Reopening an invisible account by its key: its own budget, so that phones
// that keep asking (a database restored to before their account) never eat
// the sign-in budget of their network. A key is 256 bits: nothing to guess.
const keyLimiter = rateLimit({
  windowMs: 15 * 60 * 1000, // 15 min
  max: 120,
  keyGenerator: (req) => addressKey(req.ip),
  message: { error: 'Too many attempts, try again in 15 minutes' },
});

app.use('/api/auth/invisible', invisibleLimiter);
app.use('/api/auth/key', keyLimiter);
// What the keys found on a phone are worth, and joining by the key (lot 5):
// looking shares the key's budget, joining the accounts'.
app.use('/api/auth/keys/peek', keyLimiter);
app.use('/api/auth/copy/status', keyLimiter);
// (`POST /api/auth/copy` has its limiter with its reader, above.)
// The Android restore key (lot 6): opening by one has the budget of the
// account keys (it is asked without a session); a session making its key,
// the budget of a signed-in account's proofs. `/restore` covers
// `/restore/options` (a whole path segment), not `/restore-key`.
app.use('/api/auth/restore', keyLimiter);
app.use('/api/auth/restore-key', accountLimiter);
// A sign-out told late, by its refresh token alone, is asked without a
// session: a budget of its own, so that it never spends the one of the
// account keys. A sign-out with its access token — the only one apps before
// this lot make — is not counted, as it never was.
app.use('/api/auth/logout', rateLimit({
  windowMs: 15 * 60 * 1000, // 15 min
  max: 30,
  keyGenerator: (req) => addressKey(req.ip),
  skip: (req) => Boolean(req.headers.authorization),
  message: { error: 'Too many attempts, try again in 15 minutes' },
}));
app.use('/api/auth/keys/preview', accountLimiter);
app.use('/api/auth/keys/join', accountLimiter);
app.use('/api/auth/login', authLimiter);
app.use('/api/auth/register', authLimiter);
app.use('/api/auth/email/code', codeLimiter, codePairLimiter, codePairDailyLimiter);
app.use('/api/auth/forgot-password', codeLimiter, codePairLimiter, codePairDailyLimiter);
app.use('/api/auth/email/verify', accountLimiter);
app.use('/api/auth/email/change', accountLimiter);
app.use('/api/auth/proof', accountLimiter);
app.use('/api/auth/password', accountLimiter);
app.use('/api/auth/identity', accountLimiter);
app.use('/api/auth/attach', accountLimiter);
app.use('/api/auth/join', accountLimiter);
app.use('/api/auth/oauth', authLimiter); // /oauth/link included
app.use('/api/auth', authRoutes);
app.use('/api/pages', pagesRoutes);
app.use('/api/cells', cellsRoutes);
app.use('/api/legends', legendsRoutes);
app.use('/api/purchase', purchaseRoutes);
app.use('/api/bootstrap', bootstrapRoutes);
app.use('/api/stats', statsRoutes);
app.use('/api/events', eventsLimiter, eventsRoutes);
app.use('/api/sync', syncRoutes); // limited per account inside (lib/syncLimit.ts)

// The RevenueCat stub of the test suites: what each customer holds, whether
// RevenueCat is down. Only with the stub, which never runs in production.
const stub = rcStub();
if (stub !== null) {
  app.get('/api/test/revenuecat', (_req, res) => { res.json(stub.state()); });
  app.post('/api/test/revenuecat', (req, res) => {
    const change = typeof req.body === 'object' && req.body !== null ? req.body : {};
    res.json(stub.apply(change));
  });
}

// Liveness — deliberately cheap and DB-free. This is what the container
// healthcheck polls: if it depended on Postgres, every DB blip would mark the
// backend unhealthy and stall `compose up --wait` during a deploy.
app.get('/api/health', (_req, res) => res.json({ ok: true, version: VERSION }));

// Expired refresh / reset tokens are dead weight: they only ever get deleted
// on an explicit logout, so the tables grow forever and every refresh scans
// more rows. Sweep hourly (and once at boot).
async function purgeExpiredTokens() {
  const now = new Date();
  try {
    await db.delete(refreshTokens).where(lt(refreshTokens.expiresAt, now));
    await purgeEmptySessions(); // a session whose tokens are all gone renews nothing
    await purgeEmailCodes(now);
    await purgeLoginFailures(now);
    await purgeRestoreChallenges(now); // challenges nobody answered in their 5 minutes
    await db.delete(identityProofs).where(lt(identityProofs.expiresAt, new Date(now.getTime() - 60 * 60 * 1000))); // proofs, an hour past their expiry
    await db.delete(accountNotices).where(lt(accountNotices.createdAt, new Date(now.getTime() - 90 * 24 * 60 * 60 * 1000))); // notices, 90 days
    await db.delete(emailChanges).where(lt(emailChanges.expiresAt, now)); // undo links over: their old addresses free again
  } catch (err) {
    console.error('Token purge failed:', loggableError(err));
  }
}
purgeExpiredTokens();
setInterval(purgeExpiredTokens, 60 * 60 * 1000).unref();

// Product events, and purchase events that name no account, are kept 13
// months at most (docs/REGISTRE.md): once at boot, then hourly. A run that
// fails is logged and the next one tries again.
void runRetentionPurge(db, new Date());
setInterval(() => { void runRetentionPurge(db, new Date()); }, RETENTION_PURGE_EVERY_MS).unref();

// Invisible accounts the app has not opened for 12 months (30 days without a
// point) are erased (chantier 9, cases 61 and 62): a minute after boot, then
// daily. A run that fails is logged; the next one goes on.
setTimeout(() => { void runInvisibleErasures(new Date()); }, 60 * 1000).unref();
setInterval(() => { void runInvisibleErasures(new Date()); }, 24 * 60 * 60 * 1000).unref();

// The trackers made before their settings existed are recognised once, when
// their legend is a template's (chantier 5): a few seconds after boot, so the
// server answers first. A run that fails is logged; the next boot goes on.
setTimeout(() => {
  recognizeExisting()
    .then((r) => { if (r) console.log(`Trackers recognised from their templates: ${r.recognized}`); })
    .catch((err) => console.error('Recognising trackers failed:', loggableError(err)));
}, 5 * 1000).unref();

// Readiness — actually proves the DB is reachable. /api/health returning 200
// says nothing about Postgres, so a green healthcheck can hide a dead DB
// (seen during the pgBackRest rollout). Use this one for monitoring.
app.get('/api/ready', async (_req, res) => {
  try {
    await db.execute(sql`SELECT 1`);
    res.json({ ok: true, db: 'up', version: VERSION });
  } catch (err) {
    console.error('Readiness check failed:', loggableError(err));
    res.status(503).json({ ok: false, db: 'down' });
  }
});

// Contact form
import { sendEmail } from './lib/email.js';
import { recognizeExisting } from './lib/recognize.js';
import { loggableError } from './lib/pgError.js';
import { CONTACT_EMAIL } from './lib/siteHosts.js';
function escapeHtml(s: string): string {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}
const contactLimiter = rateLimit({ windowMs: 15 * 60 * 1000, max: 5, message: { error: 'Too many messages, try again later' } });
app.post('/api/contact', contactLimiter, async (req, res) => {
  const { name, email, message } = req.body;
  if (!name?.trim() || !email?.trim() || !message?.trim()) {
    res.status(400).json({ error: 'All fields are required' });
    return;
  }
  const safeName = escapeHtml(name.trim());
  const safeEmail = escapeHtml(email.trim());
  const safeMessage = escapeHtml(message.trim()).replace(/\n/g, '<br/>');
  try {
    await sendEmail({
      to: CONTACT_EMAIL,
      fromName: 'Dian Dian Contact',
      replyTo: email.trim(),
      subject: `[Dian Dian] Message from ${safeName}`,
      html: `<p><strong>From:</strong> ${safeName} (${safeEmail})</p><hr/><p>${safeMessage}</p>`,
    });
    res.json({ ok: true });
  } catch (err) {
    console.error('Contact form error:', loggableError(err));
    res.status(500).json({ error: 'Failed to send message' });
  }
});

// WebSocket
setupWebSocket(server);

// Landing (root) + legal pages, served before the static assets and the
// SPA catch-all so their routes take priority.
app.use(landingRoutes);
app.use(emailUndoRoutes);
app.use(legalRoutes);

// Static assets for the landing + legal pages (screenshots, icons).
// `.png`/`.jpg` under /shots get a short revalidated cache via Caddy.
app.use(express.static(path.join(__dirname, '../public'), { maxAge: '1d', index: false }));

// AdMob app-ads.txt — verifies our domain authorizes this AdMob publisher.
// The app shows no ads since 2.0.0 (Charles, 2026-12-10); this stays while
// versions up to 1.4.0, which still do, are installed somewhere.
app.get('/app-ads.txt', (_req, res) => {
  res
    .type('text/plain')
    .send('google.com, pub-7932342939488027, DIRECT, f08c47fec0942fa0\n');
});

// Web is intentionally limited to the server-rendered landing + legal pages.
// All app interaction (login, tracker, password reset OTP) lives in the
// iOS/Android app — no Flutter web build is served.
//
// An unknown path is a 404, not the home page: scanners (/wp-login.php,
// /.env) that followed a redirection to `/` would be counted as visits.
app.use('/api', (_req, res) => {
  res.status(404).json({ error: 'Not found' });
});
app.get('*', (req, res) => {
  res.status(404).type('html').send(notFoundPage(detectLang(req)));
});

server.listen(env.PORT, () => {
  console.log(`Server running on http://localhost:${env.PORT}`);
  // The Android restore key (lot 6): said at each start, so that a missing
  // setting is never a silent one. (A fingerprint badly written never gets
  // here: lib/env.ts refuses it when the settings are read, by name.)
  const origins = acceptedOrigins(env.ANDROID_CERT_SHA256);
  console.log(`Restore keys: ${!env.RESTORE_KEYS ? 'off (RESTORE_KEYS)' : origins === 'any' ? 'on, every Android origin accepted (no ANDROID_CERT_SHA256)' : `on, ${origins.length} signing certificate(s) accepted`}`
    + (env.RESTORE_KEYS && !env.RESTORE_KEYS_INVISIBLE ? '; none for an account without an identity (RESTORE_KEYS_INVISIBLE)' : ''));
  // The Premium pop-up (chantier 6): its settings, said at each start.
  const u = env.UPSELL;
  console.log(`Premium pop-up: ${!u.on ? 'off (UPSELL)' : `on — ${u.triggers.join(', ') || 'no trigger'}; after ${u.afterDays} days, every ${u.everyDays}, `
    + `stops after ${u.refusals} refusals${u.refusalsSince ? ` since ${u.refusalsSince.toISOString().slice(0, 10)}` : ''}`}`);
});
