import { Router, Request } from 'express';
import { objection } from '../audience/index.js';
import { LANGS, type Lang } from '../lib/landingCopy.js';
import { REFERRER_POLICY, landingPage } from '../lib/landingPage.js';
import { siteAudience } from '../lib/siteAudience.js';
import { movedLanding } from '../lib/siteHosts.js';
import { campaignQuery, storeLinks } from '../lib/storeLinks.js';
import { storePlatform } from '../lib/storePlatform.js';

const router = Router();

function detectLang(req: Request): Lang {
  // Only a plain string: `?lang[toString]=x` gives an object that cannot be converted to text.
  const q = typeof req.query.lang === 'string' ? req.query.lang : '';
  if (LANGS.includes(q as Lang)) return q as Lang;
  const accept = req.headers['accept-language'] || '';
  for (const part of accept.split(',')) {
    const tag = part.split(';')[0].trim();
    if (tag.startsWith('zh-Hans') || tag === 'zh-CN') return 'zh-CN';
    if (tag.startsWith('zh-Hant') || tag === 'zh-TW') return 'zh-TW';
    if (tag.startsWith('fr')) return 'fr';
    if (tag.startsWith('en')) return 'en';
  }
  return 'en';
}

// Campaign attribution (lib/storeLinks.ts). The store buttons point at this
// site's own /go/apple and /go/play, which count the tap and redirect to the
// store with the campaign the visitor arrived with. The App Store's provider
// token is per developer account; until APPLE_CAMPAIGN_PT is set, its link
// stays plain.
const APPLE_CAMPAIGN_PT = process.env.APPLE_CAMPAIGN_PT || '';

// The page itself: lib/landingPage.ts (its words: lib/landingCopy.ts).
router.get('/', (req, res) => {
  // The page has an address of its own (lib/siteHosts.ts): asked at the
  // app's, it has moved — unless the visitor's choice not to be counted
  // lives here.
  const moved = movedLanding(req.hostname ?? '', req.originalUrl, objection(req) === 'cookie');
  if (moved !== null) {
    // Asked again each time: the answer depends on a choice the visitor can make later.
    res.set('Cache-Control', 'no-store');
    // A browser applies this answer's policy to the request it sends on: under
    // the site's `no-referrer` the visit would arrive with no origin at all.
    // The site the visitor comes from is passed on, as a bare origin.
    res.set('Referrer-Policy', REFERRER_POLICY);
    res.redirect(301, moved);
    return; // not a visit: it is counted where the page is served
  }
  const lang = detectLang(req);
  // The buttons depend on the User-Agent: no cache may serve one device's
  // page to another.
  res.vary('User-Agent');
  res.type('html').send(landingPage(lang, { campaign: campaignQuery(req.query), platform: storePlatform(req.get('user-agent')) }));
  // Counted once the page is on its way: no I/O, and it cannot fail the response.
  siteAudience.visit(req, lang);
});

// The store buttons. Counted, then redirected: the redirection stays on this
// domain, so that Apple sees the site as where the visitor comes from.
for (const store of ['apple', 'play'] as const) {
  router.get(`/go/${store}`, (req, res) => {
    res.set('Referrer-Policy', REFERRER_POLICY);
    // Every tap must reach the server: a cached redirection would not be counted.
    res.set('Cache-Control', 'no-store');
    res.redirect(302, storeLinks(req.query, APPLE_CAMPAIGN_PT)[store]);
    siteAudience.storeTap(req, store, detectLang(req));
  });
}

export default router;
