import { test } from 'node:test';
import assert from 'node:assert/strict';
import { legendAtSamePlace, ownSubject } from './rhythmLegend.js';

// Chantier 5, lot 2: the rhythm's subject follows its legend into a copy.

test('a copy whose legends got new ids: the subject is the legend at the same place', () => {
  const from = [{ id: 'a', position: 0 }, { id: 'b', position: 1 }, { id: 'c', position: 2 }];
  const to = [{ id: 'x', position: 0 }, { id: 'y', position: 1 }, { id: 'z', position: 2 }];
  assert.equal(legendAtSamePlace('b', from, to), 'y');
  assert.equal(legendAtSamePlace(null, from, to), null);
  assert.equal(legendAtSamePlace('gone', from, to), null, 'a legend no longer there: the default subject');
  assert.equal(legendAtSamePlace('c', from, to.slice(0, 2)), null, 'no legend at that place');
});

test('only one of the tracker\'s own legends is a subject', () => {
  assert.equal(ownSubject('b', ['a', 'b']), 'b');
  assert.equal(ownSubject('q', ['a', 'b']), null);
  assert.equal(ownSubject(null, ['a']), null);
  assert.equal(ownSubject(undefined, ['a']), null);
});
