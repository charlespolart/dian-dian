import assert from 'node:assert/strict';
import { test } from 'node:test';
import { maskEmail } from './maskEmail.js';

test('an address shown half-hidden: its first letter, then its domain (cases 24 and 77)', () => {
  assert.equal(maskEmail('moi@exemple.fr'), 'm•••@exemple.fr');
  assert.equal(maskEmail('N.Dupont+x@mail.example.com'), 'N•••@mail.example.com');
  assert.equal(maskEmail('点点@例子.中国'), '点•••@例子.中国', 'by code point');
});
