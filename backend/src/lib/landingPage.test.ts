import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { LANGS, copy } from './landingCopy.js';
import { landingPage, newYearOf } from './landingPage.js';

const PUBLIC = fileURLToPath(new URL('../../public', import.meta.url));
const JUNE = new Date('2026-06-10T12:00:00Z');
const files = (html: string) => [...html.matchAll(/(?:src|poster|href|content)="(?:https:\/\/diandian\.overridedev\.com)?(\/(?:shots|fonts)\/[^"?]+|\/[a-z-]+\.png)"/g)].map((m) => m[1]);

test('every language has its page, in its language', () => {
  for (const lang of LANGS) {
    const html = landingPage(lang, { now: JUNE });
    assert.match(html, new RegExp(`<html lang="${lang}">`));
    assert.ok(html.includes(`<title>${copy[lang].title}</title>`), lang);
    assert.ok(html.includes(copy[lang].h1), lang);
    assert.doesNotMatch(html, /undefined|\$\{|\[object/, `${lang}: something was not written out`);
  }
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
    const shots = files(landingPage(lang, { now: JUNE })).filter((file) => file.startsWith('/shots/2/') && file !== '/shots/2/og.jpg');
    assert.ok(shots.every((file) => file.startsWith(`/shots/2/${lang}/`)), `${lang}: ${shots.find((file) => !file.startsWith(`/shots/2/${lang}/`))}`);
  }
});

test('the phone plays a recording where there is one, and shows a still elsewhere', () => {
  for (const lang of ['en', 'fr'] as const) {
    const html = landingPage(lang, { now: JUNE });
    assert.match(html, new RegExp(`<video[^>]* muted playsinline loop[^>]* poster="/shots/2/${lang}/hero\\.webp"`));
    assert.doesNotMatch(html, /<video[^>]* autoplay/, 'the script starts it, unless the visitor asked for less motion');
  }
  for (const lang of ['zh-CN', 'zh-TW'] as const) {
    const html = landingPage(lang, { now: JUNE });
    assert.doesNotMatch(html, /<video/);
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
    const html = landingPage(lang, { now: JUNE });
    for (const line of [...copy[lang].way.items, ...copy[lang].premium.items, copy[lang].stats.premium]) assert.ok(html.includes(line), `${lang}: ${line}`);
  }
  // The App Store's listing names Apple among the ways to sign in, Google
  // Play's does not: the site, read on both, names none.
  for (const lang of LANGS) assert.doesNotMatch(copy[lang].way.items.join(' '), /Apple|Google/);
});

test('every image says what it shows, and gives its size', () => {
  for (const lang of LANGS) {
    const html = landingPage(lang, { now: JUNE });
    const images = [...html.matchAll(/<img [^>]*>/g)].map((m) => m[0]);
    assert.ok(images.length >= 18, `${lang}: ${images.length} images`);
    for (const image of images) {
      assert.match(image, / alt="[^"]*"/, image);
      assert.match(image, / width="\d+" height="\d+"/, image);
    }
  }
});
