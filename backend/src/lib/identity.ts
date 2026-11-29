import { env } from './env.js';
import { testTokensAllowed } from './identityGuard.js';
import { verifyAppleIdentityToken, verifyGoogleIdToken, type OAuthClaims } from './oauth.js';

/** The provider's token ran out: the app opens the provider's window again. */
export class ProviderTokenExpired extends Error {}

export type Provider = 'apple' | 'google';

/**
 * Who Apple or Google says the person is. Outside production, with
 * `OAUTH_TEST_TOKENS` on, a token `test:<provider>:<subject>:<email>:<verified>`
 * stands for one: the test suites cannot get real ones.
 */
export async function verifyIdentity(provider: Provider, token: string): Promise<OAuthClaims> {
  if (token.startsWith('test:') && testTokensAllowed(env.OAUTH_TEST_TOKENS, process.env.NODE_ENV)) {
    const [, named, subject, email, verified] = token.split(':');
    if (named !== provider || !subject) throw new Error('Malformed test token');
    return { subject, email: email || undefined, emailVerified: verified === 'true', issuedAt: Math.floor(Date.now() / 1000) };
  }
  try {
    if (provider === 'apple') {
      if (env.APPLE_BUNDLE_IDS.length === 0) throw new Error('APPLE_BUNDLE_IDS not configured');
      return await verifyAppleIdentityToken(token, env.APPLE_BUNDLE_IDS);
    }
    if (env.GOOGLE_CLIENT_IDS.length === 0) throw new Error('GOOGLE_CLIENT_IDS not configured');
    return await verifyGoogleIdToken(token, env.GOOGLE_CLIENT_IDS);
  } catch (err) {
    if ((err as { code?: string }).code === 'ERR_JWT_EXPIRED') throw new ProviderTokenExpired();
    throw err;
  }
}
