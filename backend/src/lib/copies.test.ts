import assert from 'node:assert/strict';
import { test } from 'node:test';
import { parseCopy } from './copies.js';

const ID = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const KEY = 'A'.repeat(43);
const page = (n: number, more: Record<string, unknown> = {}) => ({
  id: ID(n), title: `Tracker ${n}`, legends: [{ id: ID(100 + n), color: '#8CE99A', label: 'Oui' }], cells: [[2026, 3, 1, '#8CE99A', null]], ...more,
});
const body = (more: Record<string, unknown> = {}) => ({ id: ID(1), key: KEY, origin: ID(2), pages: [page(10)], ...more });

test('a copy is read as sent: its account, where it comes from, its trackers in their order with legends and days', () => {
  const read = parseCopy(body({ asked: true, pages: [page(10, { origin: ID(50), palette: null, keepFree: true }), page(11)], settings: { theme: 'ocean', language: null, cursor: { id: 'cat', enabled: true } } }));
  assert.ok(read.ok);
  assert.deepEqual([read.copy.id, read.copy.origin, read.copy.asked], [ID(1), ID(2), true]);
  assert.deepEqual(read.copy.pages.map((p) => [p.id, p.origin ?? null, p.keepFree ?? false, p.cells.length]), [[ID(10), ID(50), true, 1], [ID(11), null, false, 1]]);
  assert.deepEqual(read.copy.settings, { theme: 'ocean', language: null, cursor: { id: 'cat', enabled: true } });
  assert.ok(parseCopy(body({ pages: [] })).ok, 'an empty copy is a copy');
});

// Review of lot 5, I7: the sync takes a « 30 February » (any day up to 31), so an account may hold one —
// invisible on the grid. Refusing the whole copy for it would leave that phone without an account for ever.
test('a day that does not exist is left out, and the copy is taken', () => {
  const read = parseCopy(body({ pages: [page(10, { cells: [[2026, 2, 30, '#8CE99A', null], [2026, 2, 28, '#8CE99A', 'kept'], [2025, 2, 29, '#8CE99A', null], [2024, 2, 29, '#8CE99A', null]] })] }));
  assert.ok(read.ok);
  assert.deepEqual(read.copy.pages[0].cells.map((c) => c.slice(0, 3)), [[2026, 2, 28], [2024, 2, 29]]);
});

test('refused: a day twice, an id twice, a field the server does not know', () => {
  const bad = [
    body({ pages: [page(10, { cells: [[2026, 3, 1, '#8CE99A', null], [2026, 3, 1, '#FFEC99', 'again']] })] }),
    body({ pages: [page(10), page(10)] }),
    body({ pages: [page(10, { legends: [{ id: ID(7), color: '#8CE99A', label: 'Oui' }] }), page(11, { legends: [{ id: ID(7), color: '#8CE99A', label: 'Oui' }] })] }),
    body({ pages: [page(10, { cells: [[2026, 3, 1, 'green', null]] })] }),
    body({ pages: [page(10, { title: '' })] }),
    body({ key: 'short' }),
    body({ premium: true }),
    body({ pages: [page(10, { userId: ID(3) })] }),
    { ...body(), origin: undefined },
    null, 'copy', [],
  ];
  assert.deepEqual(bad.map((b) => parseCopy(b).ok), bad.map(() => false));
});

test('refused: more than 500 trackers, 12 legends, 37 000 days in a tracker', () => {
  assert.equal(parseCopy(body({ pages: Array.from({ length: 501 }, (_, i) => page(1000 + i, { legends: [] })) })).ok, false);
  assert.equal(parseCopy(body({ pages: [page(10, { legends: Array.from({ length: 13 }, (_, i) => ({ id: ID(200 + i), color: '#8CE99A', label: 'L' })) })] })).ok, false);
  const days = Array.from({ length: 37_001 }, (_, i) => [2000 + Math.floor(i / 372), 1 + Math.floor((i % 372) / 31), 1 + (i % 31), '#8CE99A', null]);
  assert.equal(parseCopy(body({ pages: [page(10, { cells: days })] })).ok, false);
});

test('the free choice is kept for three trackers at most, the first that asked', () => {
  const read = parseCopy(body({ pages: [1, 2, 3, 4, 5].map((n) => page(10 + n, { keepFree: n !== 2 })) }));
  assert.ok(read.ok);
  assert.deepEqual(read.copy.pages.map((p) => p.keepFree), [true, false, true, true, false]);
});

test('a copy carries its trackers\' settings and their colours\' (chantier 5)', () => {
  const read = parseCopy(body({ pages: [page(10, {
    cadence: 'occasional', scale: true, reminder: 'none', template: 'cycle', templateForm: 'new', estimate: true, fillConfirmed: true,
    legends: [{ id: ID(110), color: '#A61E4D', label: 'Abondantes', inScale: true, nothing: false, templateSlot: 0 }],
  })] }));
  assert.ok(read.ok);
  const later = parseCopy(body({ pages: [page(10, { template: 'astrology', templateForm: 'new', cadence: 'occasional' })] }));
  assert.ok(later.ok, 'a template a later app knows: the copy is kept (final review, M6)');
  assert.deepEqual(later.ok && [later.copy.pages[0].template, later.copy.pages[0].templateForm, later.copy.pages[0].cadence], [undefined, undefined, 'occasional']);
  assert.ok(!parseCopy(body({ pages: [page(10, { cadence: 'weekly' })] })).ok);
});

test('a copy carries a Cycle tracker\'s consent and its date (open points, 2026-12-08)', () => {
  const read = parseCopy(body({ pages: [page(10, { template: 'cycle', templateForm: 'new', healthConsent: true, healthConsentAt: '2026-11-30T08:15:00.000Z' })] }));
  assert.ok(read.ok);
  assert.deepEqual(read.ok && [read.copy.pages[0].healthConsent, read.copy.pages[0].healthConsentAt], [true, '2026-11-30T08:15:00.000Z']);
  assert.ok(!parseCopy(body({ pages: [page(10, { healthConsent: true, healthConsentAt: 'hier' })] })).ok);
});

