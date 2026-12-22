import { env } from './env.js';
import { APP_HOST } from './siteHosts.js';

/**
 * The site's origin for links sent by e-mail (chantier 9, lot 2): the app's
 * address (lib/siteHosts.ts), fixed in production and never taken from a
 * request; the local server elsewhere.
 */
export function siteOrigin(): string {
  return process.env.NODE_ENV === 'production' ? `https://${APP_HOST}` : `http://localhost:${env.PORT}`;
}
