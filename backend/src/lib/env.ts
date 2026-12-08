import 'dotenv/config';
import { certFingerprints } from './certFingerprints.js';
import { envFlag } from './envFlag.js';
import { upsellSettings } from './upsell.js';

function required(key: string): string {
  const value = process.env[key];
  if (!value) throw new Error(`Missing environment variable: ${key}`);
  return value;
}

function commaList(key: string): string[] {
  return (process.env[key] || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);
}

export const env = {
  DATABASE_URL: required('DATABASE_URL'),
  JWT_SECRET: required('JWT_SECRET'),
  RESEND_API_KEY: required('RESEND_API_KEY'),
  PORT: parseInt(process.env.PORT || '3000', 10),
  CORS_ORIGIN: process.env.CORS_ORIGIN || 'http://localhost:8081',
  APP_URL: process.env.APP_URL || 'http://localhost:8081',
  // E-mails leave only in production (chantier 9, lot 2): elsewhere they are
  // written to the log, so that the test suites never mail anyone.
  EMAIL_SEND: envFlag(process.env.EMAIL_SEND, process.env.NODE_ENV === 'production'),
  // Test tokens in place of Apple's and Google's, for the test suites
  // (lib/identity.ts): off unless asked, refused in production whatever it says.
  OAUTH_TEST_TOKENS: envFlag(process.env.OAUTH_TEST_TOKENS, false),
  // Bundle ids accepted as Apple identity-token `aud`. Must include each iOS
  // app id that uses Sign in with Apple (e.g. app.mydiandian).
  APPLE_BUNDLE_IDS: commaList('APPLE_BUNDLE_IDS'),
  // Google OAuth 2.0 client ids accepted as ID-token `aud` (iOS + Android +
  // Web each have their own client id in Google Cloud Console).
  GOOGLE_CLIENT_IDS: commaList('GOOGLE_CLIENT_IDS'),
  // The site's audience counter (src/audience). Without a Referer, a
  // `utm_source` of a closed list is read as the site of origin; `off`
  // turns that fallback off.
  AUDIENCE_TAG_FALLBACK: envFlag(process.env.AUDIENCE_TAG_FALLBACK, true),
  // Whether the counter downloads the robots' IP ranges and the country
  // database (DB-IP, 4 MB) at start. In production only, unless set to `on`
  // or `off`: a dev server restarts at every save.
  AUDIENCE_DOWNLOADS: envFlag(process.env.AUDIENCE_DOWNLOADS, process.env.NODE_ENV === 'production'),
  // RevenueCat's secret API key (v2, « Customer information: Read & write »)
  // and project (chantier 9, lot 4): the server asks RevenueCat who holds
  // which purchase. Without a key it keeps to the webhook alone.
  REVENUECAT_API_KEY: process.env.REVENUECAT_API_KEY || '',
  REVENUECAT_PROJECT_ID: process.env.REVENUECAT_PROJECT_ID || 'projf19b75b4',
  // A RevenueCat in memory for the test suites (lib/revenuecatStub.ts), set
  // through POST /api/test/revenuecat. The server refuses to start with it
  // in production.
  REVENUECAT_STUB: envFlag(process.env.REVENUECAT_STUB, false),
  // The Android restore key (chantier 9, lot 6). `off`: the server makes
  // none, opens nothing by one, and no longer tells an Android to make one
  // — the lot leaves without a new version of the app.
  RESTORE_KEYS: envFlag(process.env.RESTORE_KEYS, true),
  // An account without an identity gets a restore key too (open points,
  // 2026-12-08: RestoreKey.forInvisible on in the app). `off`: such an
  // account is told nothing and makes no new key; the keys it made before
  // stay with their session but open nothing while it is off — a change of
  // Android then makes a provisional account of the copy (case 85), without
  // a new version of the app.
  RESTORE_KEYS_INVISIBLE: envFlag(process.env.RESTORE_KEYS_INVISIBLE, true),
  // The name the keys are made under. Fixed for good: a key made under one
  // name is refused under another, whatever the site's domain becomes.
  RESTORE_KEY_RP_ID: process.env.RESTORE_KEY_RP_ID || 'diandian.overridedev.com',
  // SHA-256 fingerprints of the certificates the Android app is signed
  // with, as the Play Console shows them (`AB:CD:…`), comma-separated.
  // Empty: every Android app's origin is accepted (the origin is no
  // security boundary here — only Google Play services sign with a key,
  // and only for the app that made it); set: only these.
  // One badly written stops the server here, naming this setting.
  ANDROID_CERT_SHA256: certFingerprints(process.env.ANDROID_CERT_SHA256),
  ANDROID_PACKAGE: process.env.ANDROID_PACKAGE || 'app.mydiandian',
  // The occasional Premium pop-up (chantier 6, lib/upsell.ts): UPSELL (on),
  // UPSELL_TRIGGERS (trackers,stats_ready,link_found,year_end),
  // UPSELL_AFTER_DAYS (3), UPSELL_EVERY_DAYS (14), UPSELL_REFUSALS (2),
  // UPSELL_REFUSALS_SINCE (a date: refusals before it no longer count),
  // UPSELL_TRACKERS_DAYS (5) of UPSELL_TRACKERS_WINDOW (14),
  // UPSELL_YEAR_END_DAYS (30). Changed by a restart, never by a new version
  // of the app; one badly written stops the server here, naming it.
  UPSELL: upsellSettings(process.env),
};
