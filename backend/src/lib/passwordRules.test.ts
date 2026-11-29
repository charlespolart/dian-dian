import assert from 'node:assert/strict';
import { test } from 'node:test';
import { passwordProblems } from './passwordRules.js';

test('a new password: at least 8 characters and three kinds among upper, lower, digit and other (CNIL 2022-100)', () => {
  assert.deepEqual(passwordProblems('Abcdef1!'), []);
  assert.deepEqual(passwordProblems('abcdefgh'), ['kinds']);
  assert.deepEqual(passwordProblems('Ab1!'), ['length']);
  assert.deepEqual(passwordProblems('abcdefg1!'), [], 'lower, digit, other');
});

test('kinds are Unicode classes: Chinese characters count as "other", length in code points', () => {
  assert.deepEqual(passwordProblems('abc1点点点点'), [], 'lower, digit, other (CJK), 8 code points');
  assert.deepEqual(passwordProblems('Éléphant'), ['kinds'], 'upper and lower only');
  assert.deepEqual(passwordProblems('😀😀😀😀Aa1'), ['length'], '7 code points, though more UTF-16 units');
});

test('at most 128 characters', () => {
  assert.deepEqual(passwordProblems(`Aa1!${'x'.repeat(125)}`), ['length']);
});

test('a common password is refused, whatever its capitals (CNIL 2022-100, §37)', () => {
  assert.deepEqual(passwordProblems('Password1'), ['common']);
  assert.deepEqual(passwordProblems('1Qaz2wsx'), ['common'], 'three kinds, still common');
  assert.deepEqual(passwordProblems('Tigre-du-Bengale-7'), []);
});
