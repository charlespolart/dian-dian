/**
 * Whether the server accepts test tokens in place of Apple's and Google's
 * (chantier 9, lot 2): only when asked (`OAUTH_TEST_TOKENS`), and never in
 * production, whatever the flag says — a token anyone can write would open
 * every linked account.
 */
export function testTokensAllowed(flag: boolean, nodeEnv: string | undefined): boolean {
  return flag && nodeEnv !== 'production';
}
