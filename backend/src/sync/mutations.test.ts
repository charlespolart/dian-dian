import assert from 'node:assert/strict';
import { test } from 'node:test';
import { dayNumber, judge, mergeOrder, parseMutation, type Mutation } from './mutations.js';

const m = (over: Partial<Mutation> = {}): Mutation => ({
  id: '0b7f6c1e-1111-4222-8333-944455556666', kind: 'cell.set', waited: true, base: 4,
  data: { pageId: '1b7f6c1e-1111-4222-8333-944455556666', year: 2026, month: 3, day: 1, color: '#123456', comment: null },
  ...over,
});
const here = (editRev: number) => ({ exists: true, editRev, tombstoned: false, parentGone: false });

test('a change that did not wait is applied whatever changed: the last writer wins (H27)', () => {
  assert.equal(judge(m({ waited: false, base: 1 }), here(9)), 'apply');
});

test('a change that waited is applied when its element is as the phone knew it', () => {
  assert.equal(judge(m({ base: 4 }), here(4)), 'apply');
});

test('a change that waited is set aside when its element changed elsewhere (H17, H22)', () => {
  assert.equal(judge(m({ base: 4 }), here(5)), 'changed');
});

test('a day that did not exist for the phone (base 0) and still does not exist is applied', () => {
  assert.equal(judge(m({ base: 0 }), { exists: false, editRev: 0, tombstoned: false, parentGone: false }), 'apply');
});

test('a day cleared elsewhere since the phone saw it is a change of that day', () => {
  assert.equal(judge(m({ base: 4 }), { exists: false, editRev: 0, tombstoned: true, parentGone: false }), 'changed');
});

test('anything in a tracker deleted elsewhere is set aside as deleted (H20)', () => {
  assert.equal(judge(m({ base: 4 }), { exists: false, editRev: 0, tombstoned: false, parentGone: true }), 'deleted');
  assert.equal(judge(m({ waited: false }), { exists: false, editRev: 0, tombstoned: false, parentGone: true }), 'deleted');
});

test('an edit of an element deleted elsewhere is set aside as deleted', () => {
  const rename = m({ kind: 'page.update', base: 3, data: { id: '1b7f6c1e-1111-4222-8333-944455556666', title: 'X' } });
  assert.equal(judge(rename, { exists: false, editRev: 0, tombstoned: true, parentGone: false }), 'deleted');
});

test('a creation is never in conflict, but never brings back what was deleted since', () => {
  const create = m({ kind: 'page.create', base: null, data: { id: '1b7f6c1e-1111-4222-8333-944455556666', title: 'Sport' } });
  assert.equal(judge(create, { exists: false, editRev: 0, tombstoned: false, parentGone: false }), 'apply');
  assert.equal(judge(create, { exists: false, editRev: 0, tombstoned: true, parentGone: false }), 'deleted');
});

test('a creation sent again after a lost answer finds its element already there, and is applied (idempotent upstream)', () => {
  const create = m({ kind: 'page.create', base: null, data: { id: '1b7f6c1e-1111-4222-8333-944455556666', title: 'Sport' } });
  assert.equal(judge(create, here(7)), 'apply');
});

test('a mutation is read defensively: an unknown kind or a missing id is no mutation', () => {
  assert.equal(parseMutation({ id: 'x', kind: 'cell.set', waited: true, base: 1, data: {} }), null, 'id must be a uuid');
  assert.equal(parseMutation({ ...m(), kind: 'nope' }), null);
  assert.deepEqual(parseMutation(m()), m());
  assert.equal(parseMutation({ ...m(), data: { ...m().data, color: 'red' } }), null, 'a day colour is #RRGGBB');
});

test('an order sent by a phone puts the ids it lists first, then the others in their order (a tracker created elsewhere is kept)', () => {
  assert.deepEqual(mergeOrder(['c', 'a'], ['a', 'b', 'c', 'd']), ['c', 'a', 'b', 'd']);
  assert.deepEqual(mergeOrder(['x', 'b'], ['a', 'b']), ['b', 'a'], 'an id the server does not have is dropped');
  assert.deepEqual(mergeOrder([], ['a', 'b']), ['a', 'b']);
});

// I2: the number a day is judged by, from what the phone knew (its base).
const empty = (editRev: number | null, tombstoned = false) => ({ exists: false, editRev, tombstoned, parentGone: false });

test('a day the phone never saw (no number) and still empty is applied, even cleared elsewhere long ago', () => {
  assert.equal(judge(m({ base: null }), empty(dayNumber(null, null, 7), true)), 'apply');
  assert.equal(judge(m({ base: null }), empty(dayNumber(null, null, null))), 'apply');
});

test('a day the phone never saw but coloured elsewhere meanwhile is set aside (H17)', () => {
  assert.equal(judge(m({ base: null }), here(dayNumber(null, 5, null)!)), 'changed');
});

test('a day the phone saw with number 0 (written before the numbers), cleared elsewhere since, is set aside (I2)', () => {
  assert.equal(judge(m({ base: 0 }), empty(dayNumber(0, null, 5), true)), 'changed');
  assert.equal(judge(m({ base: 0 }), empty(dayNumber(0, null, null))), 'apply', 'empty then, empty now');
});

// --- chantier 5, lot 1: the settings of a tracker and of its colours ----------
const ID2 = '1b7f6c1e-1111-4222-8333-944455556666';
const LEGEND = '2c8f7d2f-2222-4333-8444-a55566667777';
const raw = (kind: string, data: Record<string, unknown>) => ({ id: '0b7f6c1e-1111-4222-8333-944455556666', kind, waited: false, base: null, data });

test('a creation carries its settings, and its colours theirs', () => {
  const m = parseMutation(raw('page.create', {
    id: ID2, title: 'Cycle', cadence: 'occasional', scale: true, reminder: 'none', template: 'cycle', templateForm: 'new', estimate: true,
    legends: [{ id: '2b7f6c1e-1111-4222-8333-944455556666', color: '#A61E4D', label: 'Abondantes', inScale: true, nothing: false, templateSlot: 0 }],
  }));
  assert.notEqual(m, null);
  assert.notEqual(parseMutation(raw('page.create', { id: ID2, title: 'Pilule' })), null, 'without settings, as before');
});

test('a creation\'s settings are what the app knows: values', () => {
  assert.equal(parseMutation(raw('page.create', { id: ID2, title: 'X', cadence: 'weekly' })), null);
  assert.equal(parseMutation(raw('page.create', { id: ID2, title: 'X', reminder: 'noon' })), null);
});

test('a template this server does not know (a later app\'s) is left out: the tracker and its settings are kept (final review, M6)', () => {
  for (const data of [
    { template: 'astrology', templateForm: 'new' },
    { template: 'cycle', templateForm: 'old' },
    { template: 'cycle' },
  ]) {
    const m = parseMutation(raw('page.create', { id: ID2, title: 'X', cadence: 'occasional', ...data }));
    assert.notEqual(m, null, JSON.stringify(data));
    assert.deepEqual([m!.data.template, m!.data.templateForm, m!.data.cadence, m!.data.title], [undefined, undefined, 'occasional', 'X'], JSON.stringify(data));
  }
  assert.deepEqual(parseMutation(raw('page.create', { id: ID2, title: 'X', template: 'cycle', templateForm: 'new' }))!.data.template, 'cycle');
});

test('a later change of settings: what it may change, never the template, never back to « never asked »', () => {
  assert.notEqual(parseMutation(raw('page.settings', { id: ID2, cadence: 'daily', reminder: 'morning', fillConfirmed: true })), null);
  assert.notEqual(parseMutation(raw('page.settings', { id: ID2, scale: false, estimate: true })), null);
  assert.equal(parseMutation(raw('page.settings', { id: ID2, cadence: null })), null, 'once asked, an answer stays an answer');
  assert.equal(parseMutation(raw('page.settings', { id: ID2, scale: null })), null);
  assert.equal(parseMutation(raw('page.settings', { id: ID2, template: 'mood' })), null, 'the template is set at creation only');
  assert.equal(parseMutation(raw('page.settings', { id: ID2, fillConfirmed: false })), null);
  // The rhythm's subject (chantier 5, lot 2): a legend of the tracker, or the default again.
  assert.notEqual(parseMutation(raw('page.settings', { id: ID2, rhythmLegendId: LEGEND })), null);
  assert.notEqual(parseMutation(raw('page.settings', { id: ID2, rhythmLegendId: null })), null);
  assert.equal(parseMutation(raw('page.settings', { id: ID2, rhythmLegendId: 'red' })), null);
  assert.notEqual(parseMutation(raw('page.create', { id: ID2, title: 'X', rhythmLegendId: LEGEND })), null);
  // The consent of a Cycle tracker (open points, 2026-12-08): a flag, and the date a phone already holds.
  assert.notEqual(parseMutation(raw('page.create', { id: ID2, title: 'Cycle', template: 'cycle', templateForm: 'new', healthConsent: true })), null);
  assert.notEqual(parseMutation(raw('page.create', { id: ID2, title: 'Cycle', healthConsent: true, healthConsentAt: '2026-11-30T08:15:00.000Z' })), null);
  assert.equal(parseMutation(raw('page.create', { id: ID2, title: 'Cycle', healthConsent: false })), null);
  assert.equal(parseMutation(raw('page.create', { id: ID2, title: 'Cycle', healthConsent: true, healthConsentAt: 'hier' })), null);
  assert.equal(parseMutation(raw('page.settings', { id: ID2, healthConsent: true })), null, 'only at its creation');
  assert.notEqual(parseMutation(raw('legend.settings', { id: ID2, inScale: false })), null);
  assert.equal(parseMutation(raw('legend.settings', { id: ID2, templateSlot: 2 })), null, 'a colour\'s place is set at creation only');
});
