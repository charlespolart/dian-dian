import assert from 'node:assert/strict';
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
