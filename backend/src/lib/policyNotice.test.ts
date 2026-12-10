/**
 * The e-mail that tells the accounts the privacy policy changed (release of
 * the single release, Charles 2026-12-09: « fait selon tes recommandations »):
 * who gets it, and what it says.
 */
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { policyChangedEmail } from './emailTexts.js';
import { policyNoticeAddress } from './policyNotice.js';

const LANGS = ['en', 'fr', 'zh-CN', 'zh-TW'] as const;

test('every address of an account gets it, but Apple\'s relays and the test accounts', () => {
  assert.equal(policyNoticeAddress('someone@gmail.com'), true);
  assert.equal(policyNoticeAddress('Someone@Hotmail.FR'), true);
  assert.equal(policyNoticeAddress(null), false);
  assert.equal(policyNoticeAddress(''), false);
  assert.equal(policyNoticeAddress('abc@privaterelay.appleid.com'), false, 'a relay never arrives');
  assert.equal(policyNoticeAddress('smoke-1@example.com'), false);
  assert.equal(policyNoticeAddress('qa@overridedev.com'), false);
  assert.equal(policyNoticeAddress('demo@diandian.app'), false);
  assert.equal(policyNoticeAddress('fable@mydiandian.app'), false);
  assert.equal(policyNoticeAddress('someone@overridedev.com.fr'), true, 'the test domains themselves, not a lookalike');
});

test('the e-mail exists in the four languages and links the policy in its language', () => {
  const subjects = new Set(LANGS.map((lang) => policyChangedEmail(lang).subject));
  assert.equal(subjects.size, 4);
  for (const lang of LANGS) {
    const { html } = policyChangedEmail(lang);
    assert.ok(html.includes(`https://diandian.overridedev.com/privacy?lang=${lang}`), lang);
    assert.equal((html.match(/<li>/g) ?? []).length, 6, `${lang}: the six changes`);
  }
});

test('the e-mail says what changes, in the app\'s words, and is signed by no one', () => {
  const fr = policyChangedEmail('fr').html;
  assert.match(fr, /Un tracker Cycle garde des données de santé\u00A0: l&#39;app vous demande d&#39;abord votre accord/);
  assert.match(fr, /jamais le contenu de vos trackers/);
  assert.match(fr, /vous pouvez nous demander de ne plus le faire/);
  assert.match(fr, /Nous ne vendons pas vos données/);
  assert.match(fr, /Répondez à cet e-mail/);
  for (const lang of LANGS) {
    const { html } = policyChangedEmail(lang);
    assert.doesNotMatch(html, /équipe|team|团队|團隊|Charles/i, `${lang}: no signature`);
    assert.doesNotMatch(html, /您/, `${lang}: 你, as the app`);
  }
});

test('an account whose language is unknown gets the four versions, English first', () => {
  const { subject, html } = policyChangedEmail(null);
  assert.equal(subject, 'Our privacy policy is changing — Dian Dian');
  assert.equal((html.match(/<li>/g) ?? []).length, 24);
  const at = LANGS.map((lang) => html.indexOf(`https://diandian.overridedev.com/privacy?lang=${lang}`));
  assert.ok(at.every((i) => i > 0) && at.every((i, n) => n === 0 || i > at[n - 1]), 'en, fr, zh-CN, zh-TW, in that order');
});
