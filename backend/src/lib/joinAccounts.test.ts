import assert from 'node:assert/strict';
import { test } from 'node:test';
import { hasNoPoint, replaceable, sameTracker, toTakeBack, type TrackerContent } from './joinAccounts.js';

const tracker = (over: Partial<TrackerContent> = {}): TrackerContent => ({
  title: 'Humeur',
  palette: 'pastel',
  legends: [{ color: '#AAAAAA', label: 'Bien', position: 0 }, { color: '#BBBBBB', label: 'Bof', position: 1 }],
  cells: [{ year: 2026, month: 1, day: 1, color: '#AAAAAA', comment: null }, { year: 2026, month: 1, day: 2, color: '#BBBBBB', comment: 'fatigué' }],
  ...over,
});

test('identical: same name, palette, legends in order, and points (case 18)', () => {
  assert.equal(sameTracker(tracker(), tracker()), true);
  assert.equal(sameTracker(tracker(), tracker({ cells: [...tracker().cells].reverse() })), true, 'the order the points come in does not matter');
  assert.equal(sameTracker(tracker({ cells: [{ year: 2026, month: 1, day: 1, color: '#AAAAAA', comment: '' }] }), tracker({ cells: [{ year: 2026, month: 1, day: 1, color: '#AAAAAA', comment: null }] })), true, 'an empty comment is no comment');
});

test('anything else is two trackers: they are both kept', () => {
  assert.equal(sameTracker(tracker(), tracker({ title: 'Humeur 2' })), false);
  assert.equal(sameTracker(tracker(), tracker({ palette: 'vif' })), false, 'a palette chosen is a customisation');
  assert.equal(sameTracker(tracker(), tracker({ legends: [...tracker().legends].reverse().map((l, i) => ({ ...l, position: i })) })), false, 'legends in another order');
  assert.equal(sameTracker(tracker(), tracker({ legends: [tracker().legends[0], { color: '#BBBBBB', label: 'Moyen', position: 1 }] })), false);
  assert.equal(sameTracker(tracker(), tracker({ cells: [tracker().cells[0]] })), false, 'a point more on one side');
  assert.equal(sameTracker(tracker(), tracker({ cells: [tracker().cells[0], { ...tracker().cells[1], comment: 'reposé' }] })), false);
});

test('a phone without any point: no coloured day in any tracker', () => {
  assert.equal(hasNoPoint([tracker({ cells: [] }), tracker({ cells: [] })]), true);
  assert.equal(hasNoPoint([]), true);
  assert.equal(hasNoPoint([tracker({ cells: [] }), tracker()]), false);
});

test('case 77: only an account with nothing to lose is replaced — no point, no purchase', () => {
  assert.equal(replaceable({ hasPoint: false, hasPurchase: false }), true);
  assert.equal(replaceable({ hasPoint: true, hasPurchase: false }), false);
  assert.equal(replaceable({ hasPoint: false, hasPurchase: true }), false);
});

// Taking back by the purchase (cases 37, 38): the same rule of doubles as a join.
test('take back: only what the account does not have, two identical among the origins once, an origin without a point brings nothing', () => {
  const mine = [tracker()];
  const otherPhone = [tracker(), tracker({ title: 'Lecture' }), tracker({ title: 'Humeur', cells: [tracker().cells[0]] })];
  const sameAgain = [tracker({ title: 'Lecture' })];
  const empty = [tracker({ title: 'Vide', cells: [] })];
  const { trackers, sameName } = toTakeBack([otherPhone, sameAgain, empty], mine);
  assert.deepEqual(trackers.map((t) => t.title), ['Lecture', 'Humeur'], 'the identical one left out, Lecture once, the empty phone nothing');
  assert.equal(sameName, 1, 'Humeur bears the name of a tracker the account has: both kept, and said');
});

test('take back: nothing to take when everything is here already', () => {
  assert.deepEqual(toTakeBack([[tracker()]], [tracker()]).trackers, []);
  assert.deepEqual(toTakeBack([], [tracker()]).trackers, []);
});
