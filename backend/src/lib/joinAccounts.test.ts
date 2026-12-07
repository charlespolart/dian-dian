import assert from 'node:assert/strict';
import { test } from 'node:test';
import { decide, hasNoPoint, replaceable, sameTracker, toTakeBack, type TrackerContent } from './joinAccounts.js';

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

// A copy returning to its original (chantier 9, lot 5): what the join leaves to the phone's replay.
const noSettings = { cadence: null, scale: null, reminder: 'evening', template: null, templateForm: null, estimate: false, fillConfirmedAt: null };
const held = (id: string, originId: string | null, over: Partial<TrackerContent> = {}) => ({ ...tracker(over), ...noSettings, id, position: 0, originId });

test('a join with `copy`: every tracker that has an origin is left to the replay, changed or not, its original there or not', () => {
  const account = [held('a1', null)];
  const phone = [held('p1', 'a1', { title: 'Renamed since' }), held('p2', 'gone-on-the-original'), held('p3', null, { title: 'New on the copy' })];
  const d = decide(phone, account, { copy: true });
  assert.deepEqual([d.added.map((t) => t.id), d.twins, d.replayed.map((t) => t.id)], [['p3'], [], ['p1', 'p2']]);
});

test('without `copy` an origin changes nothing: the rule of doubles alone', () => {
  const account = [held('a1', null)];
  const d = decide([held('p1', 'a1'), held('p2', 'a1', { title: 'Renamed since' })], account);
  assert.deepEqual([d.added.map((t) => t.id), d.twins, d.replayed], [['p2'], ['a1'], []]);
});

test('a copy without a single point brings no tracker of its own, and still leaves its replay to the phone', () => {
  const empty = { cells: [] };
  const d = decide([held('p1', 'a1', empty), held('p3', null, empty)], [held('a1', null)], { copy: true });
  assert.deepEqual([d.added, d.twins, d.replayed.map((t) => t.id)], [[], [], ['p1']]);
});

test('a twin never asked takes the settings of the phone\'s identical tracker; one already asked keeps its own (chantier 5)', () => {
  const asked = { cadence: 'occasional', scale: true, reminder: 'none', template: 'cycle', templateForm: 'new', estimate: true, fillConfirmedAt: null };
  const phoneLegends = [{ color: '#AAAAAA', label: 'Bien', position: 0, inScale: true, nothing: false, templateSlot: 0 },
    { color: '#BBBBBB', label: 'Bof', position: 1, inScale: false, nothing: false, templateSlot: null }];
  const phone = [{ ...held('p1', null, { legends: phoneLegends }), ...asked }, { ...held('p2', null, { title: 'Lecture' }), ...asked, cadence: 'daily' }];
  const account = [held('a1', null), { ...held('a2', null, { title: 'Lecture' }), cadence: 'occasional' }];
  const d = decide(phone, account);
  assert.deepEqual(d.twins, ['a1', 'a2']);
  assert.deepEqual(d.settle.map((s) => [s.twin.id, s.from.id]), [['a1', 'p1']], 'a2 was asked already: its answer stays');
  assert.deepEqual(decide([held('p1', null)], account).settle, [], 'nothing to give');
});
