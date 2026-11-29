import assert from 'node:assert/strict';
import { test } from 'node:test';
import { testTokensAllowed } from './identityGuard.js';

test('the test tokens of Apple and Google: only when asked, and never in production', () => {
  assert.equal(testTokensAllowed(true, 'test'), true);
  assert.equal(testTokensAllowed(true, undefined), true, 'local development');
  assert.equal(testTokensAllowed(false, 'test'), false, 'off unless asked');
  assert.equal(testTokensAllowed(true, 'production'), false, 'a flag left on in production opens nothing');
});
