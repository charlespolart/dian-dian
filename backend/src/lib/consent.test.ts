import { test } from 'node:test';
import assert from 'node:assert/strict';
import { consentDate } from './consent.js';

// The consent of a Cycle tracker (open points, 2026-12-08): the date the server keeps.
const now = new Date('2026-12-08T12:00:00Z');

test('no consent: no date, whatever date is sent', () => {
  assert.equal(consentDate(undefined, undefined, now), null);
  assert.equal(consentDate(undefined, '2026-12-01T00:00:00Z', now), null);
});

test('a fresh consent: the server\'s clock', () => {
  assert.deepEqual(consentDate(true, undefined, now), now);
  assert.deepEqual(consentDate(true, null, now), now);
});

test('a consent the phone already holds (a copy, a rejoin): its date, never in the future', () => {
  assert.deepEqual(consentDate(true, '2026-12-02T08:15:00.000Z', now), new Date('2026-12-02T08:15:00.000Z'));
  assert.deepEqual(consentDate(true, '2026-12-01T00:00:00Z', now), new Date('2026-12-01T00:00:00Z'), 'from the day the consent exists');
  assert.deepEqual(consentDate(true, '2026-11-30T23:59:59Z', now), now, 'before the consent existed (final review, M3): the server\'s');
  assert.deepEqual(consentDate(true, '2021-06-01T00:00:00Z', now), now, 'a clock years behind: the server\'s');
  assert.deepEqual(consentDate(true, '2027-01-01T00:00:00Z', now), now, 'a date ahead of the server: the server\'s');
  assert.deepEqual(consentDate(true, 'yesterday', now), now, 'not a date: the server\'s');
  assert.deepEqual(consentDate(true, '1969-12-31T00:00:00Z', now), now, 'before any app existed: the server\'s');
});
