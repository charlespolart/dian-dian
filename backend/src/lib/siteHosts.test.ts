import assert from 'node:assert/strict';
import { test } from 'node:test';
import { APP_HOST, AUDIENCE_HOSTS, CONTACT_EMAIL, LANDING_HOST, LANDING_ORIGIN, MAIL_SENDER, movedChoice, movedLanding } from './siteHosts.js';

// Charles, 2026-12-22: the landing page gets an address of its own, « un
// site qui sert juste de landing pour télécharger l'app » —
// diandiantracker.com. The app, its legal pages and the links sent by e-mail
// stay where the published apps look for them.
test('the landing page has its own address; the app keeps its own', () => {
  assert.equal(LANDING_HOST, 'diandiantracker.com');
  assert.equal(LANDING_ORIGIN, 'https://diandiantracker.com');
  assert.equal(APP_HOST, 'diandian.overridedev.com');
});

test('the landing page asked at the app\'s address has moved, with what the visitor came with', () => {
  assert.equal(movedLanding('diandian.overridedev.com', '/', false), 'https://diandiantracker.com/');
  assert.equal(
    movedLanding('diandian.overridedev.com', '/?utm_source=pinterest&utm_medium=social&utm_campaign=videos-en', false),
    'https://diandiantracker.com/?utm_source=pinterest&utm_medium=social&utm_campaign=videos-en',
  );
  assert.equal(movedLanding('DianDian.OverrideDev.com', '/?lang=fr', false), 'https://diandiantracker.com/?lang=fr');
});

test('asked at its own address, or on a developer\'s machine, the landing page is served where it is', () => {
  assert.equal(movedLanding('diandiantracker.com', '/', false), null);
  assert.equal(movedLanding('localhost', '/?lang=fr', false), null);
  assert.equal(movedLanding('127.0.0.1', '/', false), null);
  assert.equal(movedLanding('', '/', false), null);
});

// The choice not to be counted is a cookie of the address it was made at:
// it cannot follow the visitor to another address.
test('a visitor who asked at the app\'s address not to be counted keeps the page there', () => {
  assert.equal(movedLanding('diandian.overridedev.com', '/?utm_source=pinterest', true), null);
  assert.equal(movedLanding('diandiantracker.com', '/', true), null);
});

test('only the question mark and what follows it is carried: never a path, never another site', () => {
  assert.equal(movedLanding('diandian.overridedev.com', '//evil.example/?a=1', false), 'https://diandiantracker.com/?a=1');
  assert.equal(movedLanding('diandian.overridedev.com', '/\\\\evil.example', false), 'https://diandiantracker.com/');
});

// The choice not to be counted is made where visits are counted: its cookie
// belongs to one address. Made at the app's (the privacy policy the app and
// the stores link to is read there), it would say « not counted » to someone
// whose visits to the landing page still are (review of 2026-12-22).
test('the opt-out page asked at the app\'s address has moved to the landing page\'s, in the visitor\'s language', () => {
  assert.equal(movedChoice('diandian.overridedev.com', 'fr'), 'https://diandiantracker.com/privacy/audience?lang=fr');
  assert.equal(movedChoice('DianDian.OverrideDev.com', 'zh-TW'), 'https://diandiantracker.com/privacy/audience?lang=zh-TW');
  assert.equal(movedChoice('diandiantracker.com', 'fr'), null);
  assert.equal(movedChoice('localhost', 'en'), null);
});

// What the site's counter is started with (lib/siteAudience.ts).
test('visits are counted under the landing page\'s address, and the app\'s is never an origin', () => {
  assert.deepEqual(AUDIENCE_HOSTS, { domain: 'diandiantracker.com', otherHosts: ['diandian.overridedev.com'] });
});

// Charles, 2026-12-22: the contact address is the landing page's,
// contact@diandiantracker.com — what the pages show and where the contact
// form delivers.
test('people are told to write to the contact address of the landing page\'s domain', () => {
  assert.equal(CONTACT_EMAIL, 'contact@diandiantracker.com');
});

// E-mails are still sent from the address of the app's domain, and name it:
// a domain registered less than four weeks ago is scored as one by spam
// filters (SpamAssassin's FROM_FMBLA_NEWDOM*, Rspamd's SEM_URIBL_FRESH15,
// which also reads the addresses written in a message), and the sign-in codes
// travel by these e-mails. The new domain was registered on 2026-12-22.
test('e-mails still leave from the address of the app\'s domain, the one Resend and Apple know', () => {
  assert.equal(MAIL_SENDER, 'contact@diandian.overridedev.com');
});
