import assert from 'node:assert/strict';
import { test } from 'node:test';
import { isRelayAddress, proofsFor } from './addressChange.js';

test('the proof an address change asks, by what the account is (case 77)', () => {
  assert.deepEqual(proofsFor({ email: 'a@b.fr', emailVerified: true, passwordHash: 'h' }, ['apple']), ['code'], 'a proved address: a code to it');
  assert.deepEqual(proofsFor({ email: 'a@b.fr', emailVerified: false, passwordHash: 'h' }, []), ['password'], 'never proved: the password');
  assert.deepEqual(proofsFor({ email: 'x@privaterelay.appleid.com', emailVerified: true, passwordHash: null }, ['apple']), ['provider'], 'a relay: Apple');
  assert.deepEqual(proofsFor({ email: null, emailVerified: false, passwordHash: null }, ['google']), ['provider'], 'no address: the provider');
  assert.deepEqual(proofsFor({ email: null, emailVerified: false, passwordHash: null }, []), [], 'invisible: nothing (attach first)');
});

test('Apple\'s relay addresses, old and new', () => {
  assert.equal(isRelayAddress('abc@privaterelay.appleid.com'), true);
  assert.equal(isRelayAddress('abc@private.icloud.com'), true);
  assert.equal(isRelayAddress('abc@icloud.com'), false);
});
