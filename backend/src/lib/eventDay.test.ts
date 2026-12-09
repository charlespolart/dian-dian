/**
 * The day an event is about, when it is not the day it arrives (chantier 12,
 * lot 2: `widget.colored`, sent when the app opens, for the days coloured
 * from a widget meanwhile).
 */
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { eventDay } from './eventDay.js';

const now = new Date('2026-12-09T12:00:00Z');

test('a day within the last 31 days is kept', () => {
  assert.equal(eventDay('2026-12-09', now), '2026-12-09');
  assert.equal(eventDay('2026-11-08', now), '2026-11-08');
});

test('a day too old or in the future is dropped', () => {
  assert.equal(eventDay('2026-11-07', now), null);
  assert.equal(eventDay('2026-12-11', now), null);
  // A phone ahead of UTC is already on the next day.
  assert.equal(eventDay('2026-12-10', now), '2026-12-10');
});

test('a malformed day is dropped', () => {
  assert.equal(eventDay('2026-02-30', now), null);
  assert.equal(eventDay('2026-12-9', now), null);
  assert.equal(eventDay('x', now), null);
  assert.equal(eventDay(undefined, now), null);
});
