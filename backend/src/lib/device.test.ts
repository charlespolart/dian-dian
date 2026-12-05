import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { deviceFrom, deviceOf } from './device.js';

test('the device a request names: one of the five kinds, whatever its case', () => {
  assert.deepEqual(['iphone', 'ipad', 'android', 'web', 'other', ' iPad ', 'ANDROID'].map(deviceFrom), ['iphone', 'ipad', 'android', 'web', 'other', 'ipad', 'android']);
});

test('a value the server does not know is « other », never kept as sent', () => {
  assert.deepEqual(['toaster', 'iphone; drop table', 'x'.repeat(500)].map(deviceFrom), ['other', 'other', 'other']);
});

test('no header (an app 1.4.0), or an empty one: unknown, never « other »', () => {
  assert.deepEqual([undefined, null, '', '   ', 42, ['iphone']].map(deviceFrom), [null, null, null, null, null, null]);
  assert.equal(deviceOf({ headers: {} }), null);
  assert.equal(deviceOf({ headers: { 'x-device': 'ipad' } }), 'ipad');
});

// Review of lot 5, M15: the sessions that exist at the deploy must not all read « opened today » in
// « Mes appareils ». Their creation date is the last time their device renewed (migration 0026).
test('migration 0040: the sessions that existed take their last contact from their creation, not from the deploy', () => {
  const sql = readFileSync(new URL('../../drizzle/0040_sessions_device.sql', import.meta.url), 'utf8');
  assert.match(sql, /UPDATE "sessions" SET "last_seen_at" = "created_at"/);
});
