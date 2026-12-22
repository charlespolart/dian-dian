import assert from 'node:assert/strict';
import { test } from 'node:test';
import { APP_HOST, LANDING_HOST, LANDING_ORIGIN, movedLanding } from './siteHosts.js';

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
