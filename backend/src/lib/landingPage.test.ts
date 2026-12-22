import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { Script } from 'node:vm';
import { LANGS, copy } from './landingCopy.js';
import { landingPage, newYearOf } from './landingPage.js';

const PUBLIC = fileURLToPath(new URL('../../public', import.meta.url));
const JUNE = new Date('2026-06-10T12:00:00Z');
const LISTINGS = fileURLToPath(new URL('../../../flutter_app/docs/store-listing', import.meta.url));
const LISTING: Record<string, string> = { en: 'en-US', fr: 'fr-FR', 'zh-CN': 'zh-Hans', 'zh-TW': 'zh-Hant' };
/** The page's words: no tags, no script, no style (as routes/legalTypography.test.ts reads a page). */
const words = (html: string) => html.replace(/<script[\s\S]*?<\/script>|<style[\s\S]*?<\/style>/g, ' ').replace(/<[^>]*>/g, ' ');
const scripts = (html: string) => [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1]);
const files = (html: string) => [...html.matchAll(/(?:src|poster|href|content)="(?:https:\/\/diandiantracker\.com)?(\/(?:shots|fonts)\/[^"?]+|\/[a-z-]+\.png)"/g)].map((m) => m[1]);

test('every language has its page, in its language', () => {
  for (const lang of LANGS) {
    const html = landingPage(lang, { now: JUNE });
    assert.match(html, new RegExp(`<html lang="${lang}">`));
    assert.ok(html.includes(`<title>${copy[lang].title}</title>`), lang);
    assert.ok(html.includes(copy[lang].h1), lang);
    assert.doesNotMatch(html, /undefined|\$\{|\[object/, `${lang}: something was not written out`);
  }
});

test('the app\'s icon stands by its name at the top, and above the last store buttons', () => {
  // Charles, 2026-12-14: the cat of the icon was nowhere on the page; it is what one looks for in the store.
  for (const lang of LANGS) {
    const html = landingPage(lang, { now: JUNE });
    assert.ok(html.includes('<a class="brand" href="/"><img class="app-icon" src="/shots/2/icon.webp" alt="" width="40" height="40">'), `${lang}: top`);
    const last = html.slice(html.indexOf('<section class="wrap final">'), html.indexOf('id="cta-end"'));
    assert.ok(last.includes(`<img class="app-icon" src="/shots/2/icon.webp" alt="${copy[lang].iconAlt}" width="88" height="88" loading="lazy">`), `${lang}: last section`);
    assert.equal(html.split('/shots/2/icon.webp').length - 1, 2, lang);
    // On a phone it also stands by the store button that follows the page: one cat in sight wherever one is.
    const phone = landingPage(lang, { platform: 'ios', now: JUNE });
    assert.ok(phone.includes('<div class="stick" id="stick"><img class="app-icon" src="/shots/2/icon.webp" alt="" width="36" height="36">'), `${lang}: the following bar`);
    assert.equal(phone.split('/shots/2/icon.webp').length - 1, 3, lang);
  }
  assert.equal(new Set(LANGS.map((lang) => copy[lang].iconAlt)).size, LANGS.length, 'one description per language');
});

test('every image, recording and font a page names is served', () => {
  for (const lang of LANGS) {
    const named = files(landingPage(lang, { now: JUNE }));
    assert.ok(named.length >= 20, `${lang}: ${named.length} files named`);
    for (const file of named) assert.ok(existsSync(PUBLIC + file), `${lang}: ${file} is missing from backend/public`);
    assert.ok(named.every((file) => !/^\/shots\/\d\.jpg$/.test(file)), `${lang}: a screenshot of the old site`);
  }
});

test('a page shows its own language\'s screens', () => {
  for (const lang of LANGS) {
    const shared = ['/shots/2/og.jpg', '/shots/2/icon.webp'];
    const shots = files(landingPage(lang, { now: JUNE })).filter((file) => file.startsWith('/shots/2/') && !shared.includes(file));
    assert.ok(shots.every((file) => file.startsWith(`/shots/2/${lang}/`)), `${lang}: ${shots.find((file) => !file.startsWith(`/shots/2/${lang}/`))}`);
  }
});

test('the phone plays a recording where there is one, and shows a still elsewhere', () => {
  for (const lang of ['en', 'fr'] as const) {
    const html = landingPage(lang, { now: JUNE });
    assert.match(html, new RegExp(`<video[^>]* muted playsinline loop[^>]* poster="/shots/2/${lang}/hero\\.webp"`));
    assert.doesNotMatch(html, /<video[^>]* autoplay/, 'the script starts it, unless the visitor asked for less motion');
    // It loops: a button stops it. Hidden until the script, which is what makes it work, shows it.
    assert.ok(html.includes(`id="clip-toggle" hidden aria-label="${copy[lang].heroPlay}" data-pause="${copy[lang].heroPause}" data-play="${copy[lang].heroPlay}"`), lang);
  }
  for (const lang of ['zh-CN', 'zh-TW'] as const) {
    const html = landingPage(lang, { now: JUNE });
    assert.doesNotMatch(html, /<video|clip-toggle" hidden/);
    assert.ok(html.includes(`<img src="/shots/2/${lang}/year.webp" alt="${copy[lang].heroAlt}"`), lang);
  }
  // Asked for at once, before the browser reaches the phone.
  assert.ok(landingPage('fr', { now: JUNE }).includes('<link rel="preload" as="image" href="/shots/2/fr/hero.webp"'));
  assert.ok(landingPage('zh-TW', { now: JUNE }).includes('<link rel="preload" as="image" href="/shots/2/zh-TW/year.webp"'));
});

test('the store buttons are those of the visitor\'s device', () => {
  const count = (html: string, store: string) => html.split(`href="/go/${store}?`).length - 1;
  const ios = landingPage('en', { platform: 'ios', now: JUNE });
  assert.deepEqual([count(ios, 'apple'), count(ios, 'play')], [3, 0], 'top, bottom and the bar that follows the page');
  const android = landingPage('en', { platform: 'android', now: JUNE });
  assert.deepEqual([count(android, 'apple'), count(android, 'play')], [0, 3]);
  const other = landingPage('en', { now: JUNE });
  assert.deepEqual([count(other, 'apple'), count(other, 'play')], [2, 2], 'both stores, and no bar: it would hold two buttons');
  assert.doesNotMatch(other, /id="stick"/);
});

test('a store button carries the page\'s language and the visitor\'s campaign', () => {
  const html = landingPage('fr', { campaign: '?utm_source=tiktok&utm_campaign=videos-en', platform: 'ios', now: JUNE });
  assert.ok(html.includes('href="/go/apple?lang=fr&amp;utm_source=tiktok&amp;utm_campaign=videos-en"'));
  assert.ok(landingPage('fr', { platform: 'ios', now: JUNE }).includes('href="/go/apple?lang=fr"'));
});

// The page has an address of its own (lib/siteHosts.ts), and gives it
// wherever it is asked: the app's address serves the same page to a visitor
// whose choice not to be counted lives there.
test('the page gives its own address to search engines and to whoever shares it', () => {
  for (const lang of LANGS) {
    const html = landingPage(lang, { now: JUNE });
    assert.ok(html.includes('<link rel="canonical" href="https://diandiantracker.com/" />'), lang);
    assert.ok(html.includes('<meta property="og:url" content="https://diandiantracker.com/" />'), lang);
    assert.match(html, /<meta property="og:image" content="https:\/\/diandiantracker\.com\/shots\/[^"]+" \/>/, lang);
    assert.doesNotMatch(html, /overridedev\.com\/(?:"|\?|shots)/, `${lang}: nothing of the page is addressed at the app's host`);
  }
});

test('changing language keeps the visitor\'s campaign', () => {
  const html = landingPage('fr', { campaign: '?utm_source=tiktok&utm_campaign=videos-en', now: JUNE });
  for (const lang of LANGS) assert.ok(html.includes(`<a href="?lang=${lang}&amp;utm_source=tiktok&amp;utm_campaign=videos-en" hreflang="${lang}"`), lang);
  assert.ok(landingPage('fr', { now: JUNE }).includes('<a href="?lang=en" hreflang="en"'));
  // The addresses given to search engines stay plain.
  assert.ok(html.includes('<link rel="alternate" hreflang="en" href="https://diandiantracker.com/?lang=en" />'));
});

test('the mood colors of the « today » game are the app\'s, with the app\'s names', () => {
  const moods = JSON.parse(readFileSync(new URL('./trackerTemplates.json', import.meta.url), 'utf8')).templates[0].forms.new;
  assert.equal(moods.length, 5);
  for (const lang of LANGS) {
    const html = landingPage(lang, { now: JUNE });
    for (const mood of moods) assert.ok(html.includes(`data-color="${mood.color}"`) && html.includes(`<span>${mood.labels[lang]}</span>`), `${lang}: ${mood.labels[lang]}`);
    assert.equal(html.split('role="radio"').length - 1, 5);
    assert.equal(html.split('role="radio" aria-checked="true" tabindex="0"').length - 1, 1, 'one color is chosen when the page opens, and Tab stops on it');
    assert.equal(html.split('aria-checked="false" tabindex="-1"').length - 1, 4);
  }
});

test('around the New Year the last heading names the year that starts', () => {
  assert.equal(newYearOf(new Date('2026-12-14T23:59:59Z')), null);
  assert.equal(newYearOf(new Date('2026-12-15T00:00:00Z')), 2027);
  assert.equal(newYearOf(new Date('2026-12-31T23:00:00Z')), 2027);
  assert.equal(newYearOf(new Date('2027-01-01T00:00:00Z')), 2027);
  assert.equal(newYearOf(new Date('2027-01-31T23:59:59Z')), 2027);
  assert.equal(newYearOf(new Date('2027-02-01T00:00:00Z')), null);
  assert.ok(landingPage('en', { now: new Date('2026-12-22T10:00:00Z') }).includes('<h2>2027 starts with one dot.</h2>'));
  assert.ok(landingPage('zh-TW', { now: new Date('2027-01-05T10:00:00Z') }).includes('<h2>2027，從一個點開始。</h2>'));
  const june = landingPage('en', { now: JUNE });
  assert.ok(june.includes(`<h2>${copy.en.final}</h2>`));
  assert.doesNotMatch(june, /starts with one dot/);
});

test('the page says what the listings say about ads, accounts and Premium', () => {
  for (const lang of LANGS) {
    // The French page's non-breaking spaces read as spaces here.
    const html = landingPage(lang, { now: JUNE }).replace(/\u00A0/g, ' ');
    for (const line of [...copy[lang].way.items, ...copy[lang].premium.items, copy[lang].stats.premium]) assert.ok(html.includes(line), `${lang}: ${line}`);
  }
  // The App Store's listing names Apple among the ways to sign in, Google
  // Play's does not: the site, read on both, names none.
  for (const lang of LANGS) assert.doesNotMatch(copy[lang].way.items.join(' '), /Apple|Google/);
});

test('those lines are the store listings\' own, word for word', () => {
  // Apostrophes apart (the listings are typed straight), and the ways to sign in, left out above.
  const plain = (text: string) => text.replace(/’/g, "'").replace(/ ?[(（][^)）]*(Apple|Google)[^)）]*[)）]/g, '');
  for (const lang of LANGS) {
    const listing = plain(readFileSync(`${LISTINGS}/${LISTING[lang]}.md`, 'utf8'));
    const lines = [...copy[lang].way.items, ...copy[lang].premium.items, copy[lang].premium.h, copy[lang].way.h];
    assert.equal(lines.length, 13);
    for (const line of lines) assert.ok(listing.includes(plain(line)), `${lang}: « ${line} » is not in ${LISTING[lang]}.md`);
  }
});

test('the French page keeps French typography', () => {
  // As the site's other French pages (routes/legalTypography.test.ts): no plain space before : ; ? ! % » nor after «.
  const wrong = (text: string) => text.match(/.{0,30}(?:[^\s] [:;?!%»]|« [^\s]).{0,10}/g) ?? [];
  const html = landingPage('fr', { now: JUNE });
  assert.deepEqual(wrong(words(html)), []);
  assert.ok(html.includes('Comment était votre journée\u00A0?</h2>'));
  assert.ok(html.includes('Trackers illimités (gratuit\u00A0: 3)'));
  // The words the script writes into the page come from attributes, which the rule leaves alone.
  assert.deepEqual(wrong([copy.fr.today.done, copy.fr.today.now, ...copy.fr.today.weekdays].join('\n')), []);
  // Only French: an English question keeps its plain space-less mark, and code is code.
  assert.ok(html.includes("var same = dot.getAttribute('data-color') === color;"));
  assert.doesNotMatch(landingPage('en', { now: JUNE }), /\u00A0/);
});

test('the page\'s script is sound, keeps nothing and asks nothing', () => {
  for (const lang of LANGS) {
    for (const platform of ['ios', 'unknown'] as const) {
      const html = landingPage(lang, { platform, campaign: '?utm_source=x', now: JUNE });
      const code = scripts(html);
      assert.equal(code.length, 2, `${lang}: the class set in the head, and the page's script`);
      // Compiled, not run: a slip of the template (a stray quote, a `${`) fails here.
      for (const body of code) assert.doesNotThrow(() => new Script(body), lang);
      assert.doesNotMatch(code.join('\n'), /\bfetch\b|XMLHttpRequest|sendBeacon|WebSocket|EventSource|localStorage|sessionStorage|indexedDB|\.cookie\b|new Image|\.src\s*=/, `${lang}: no storage, no request`);
    }
  }
});

test('nothing on the page comes from another site', () => {
  for (const lang of LANGS) {
    const html = landingPage(lang, { now: JUNE });
    const loaded = [...html.matchAll(/<(?:img|video|source|script|link|iframe|audio|object|embed)\b[^>]*?\b(?:src|href|poster)="([^"]+)"/g)].map((m) => m[1]);
    assert.ok(loaded.length > 20, lang);
    for (const url of loaded) assert.ok(url.startsWith('/') || url.startsWith('https://diandiantracker.com/'), `${lang}: ${url}`);
    assert.doesNotMatch(html, /url\(|@import/, `${lang}: the style loads nothing`);
    // The one link that leaves the site, besides the stores (reached through /go/*): the credit its licence asks for.
    const links = [...html.matchAll(/<a [^>]*href="(https?:[^"]+)"/g)].map((m) => m[1]);
    assert.deepEqual(links, ['https://db-ip.com'], lang);
  }
});

test('every image says what it shows, and gives its size', () => {
  for (const lang of LANGS) {
    const html = landingPage(lang, { now: JUNE });
    const images = [...html.matchAll(/<img [^>]*>/g)].map((m) => m[0]);
    assert.ok(images.length >= 18, `${lang}: ${images.length} images`);
    for (const image of images) assert.match(image, / width="\d+" height="\d+"/, image);
    // The six cards and the four widgets are described once, as a group, and the icon
    // at the top stands by the app's name; every other image is described by itself.
    const silent = images.filter((image) => image.includes(' alt=""'));
    assert.equal(silent.length, 11, lang);
    assert.equal(silent.filter((image) => /\/(card|widget)-\d\.webp"/.test(image)).length, 10, lang);
    assert.equal(silent.filter((image) => image.includes('class="app-icon"')).length, 1, lang);
    for (const image of images.filter((image) => !silent.includes(image))) assert.match(image, / alt="[^"]{4,}"/, image);
    assert.ok(html.includes(`<div class="row cards" role="img" aria-label="${copy[lang].trackers.alt}">`), lang);
    assert.ok(html.includes(`<div class="widgets" role="img" aria-label="${copy[lang].widgets.alt}">`), lang);
  }
});
