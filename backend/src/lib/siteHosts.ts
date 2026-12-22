/**
 * The site's two addresses. Both reach this server (ops/Caddyfile).
 *
 * APP_HOST is where the published apps look for it: the API, the legal pages
 * their screens and the store listings link to, the links sent by e-mail,
 * the name restore keys are made under. It does not change.
 *
 * LANDING_HOST is the landing page's own address (Charles, 2026-12-22: « un
 * site qui sert juste de landing pour télécharger l'app »; a .com that reads
 * well as a link and in an e-mail address, and « tracker définit mieux
 * l'app »): the one the page gives to search engines and to whoever shares
 * it, and the one its visits are counted under.
 *
 * No setting is read here: the page and its tests import this module.
 */
export const APP_HOST = 'diandian.overridedev.com';
export const LANDING_HOST = 'diandiantracker.com';
export const LANDING_ORIGIN = `https://${LANDING_HOST}`;

/**
 * What the site's counter is started with (lib/siteAudience.ts): visits are
 * counted under the landing page's address, and a link from the app's pages
 * is not an origin.
 */
export const AUDIENCE_HOSTS = { domain: LANDING_HOST, otherHosts: [APP_HOST] };

/**
 * Where the landing page has moved to when it is asked at the app's address,
 * with the campaign the visitor came with; null when it is served where it
 * was asked (its own address, a developer's machine).
 *
 * `choiceKeptHere`: the visitor asked at this address not to be counted.
 * That choice is a cookie of this address, and cannot follow them to the
 * other one: they keep the page here, where it is honoured.
 */
export function movedLanding(host: string, originalUrl: string, choiceKeptHere: boolean): string | null {
  if (host.toLowerCase() !== APP_HOST || choiceKeptHere) return null;
  // Only the query is carried: the page has one path, and nothing of the request can name another site.
  const query = originalUrl.indexOf('?');
  return `${LANDING_ORIGIN}/${query === -1 ? '' : originalUrl.slice(query)}`;
}

/**
 * Where the opt-out page has moved to when it is asked at the app's address;
 * null when it is served where it was asked. The choice is a cookie of one
 * address, and visits are counted at the landing page's: made at the app's
 * (where the privacy policy the app and the stores link to is read), it would
 * say « not counted » to someone whose visits still are.
 * `lang` is one of the site's languages, never a visitor's own text.
 */
export function movedChoice(host: string, lang: string): string | null {
  return host.toLowerCase() === APP_HOST ? `${LANDING_ORIGIN}/privacy/audience?lang=${lang}` : null;
}
