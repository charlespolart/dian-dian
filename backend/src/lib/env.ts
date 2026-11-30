import 'dotenv/config';
import { envFlag } from './envFlag.js';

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
};
