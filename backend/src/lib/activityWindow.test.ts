import assert from 'node:assert/strict';
import { test } from 'node:test';
import { activityWindow } from './activityWindow.js';

test('the 90 days end on the UTC date, whatever the database\'s time zone — the phone counts on the same date, so both lock the same trackers (review)', () => {
  assert.deepEqual(activityWindow(new Date('2026-12-10T03:37:00Z')), { from: 20260912, to: 20261210 });
  // 23:30 UTC: already the next day in Beijing, still this one here.
  assert.deepEqual(activityWindow(new Date('2026-12-10T23:30:00Z')), { from: 20260912, to: 20261210 });
});

test('the window crosses months and years by calendar days', () => {
  assert.deepEqual(activityWindow(new Date('2026-03-01T00:30:00Z')), { from: 20251202, to: 20260301 });
  assert.deepEqual(activityWindow(new Date('2028-03-01T12:00:00Z')), { from: 20271203, to: 20280301 }, 'a leap year: 29 February counts');
});
