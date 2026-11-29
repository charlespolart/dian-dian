import { env } from './env.js';

/**
 * The site's public origin, for links sent by e-mail (chantier 9, lot 2):
 * fixed in production, never taken from a request; the local server
 * elsewhere.
 */
export function siteOrigin(): string {
  return process.env.NODE_ENV === 'production' ? 'https://diandian.overridedev.com' : `http://localhost:${env.PORT}`;
}
