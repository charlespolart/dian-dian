import assert from 'node:assert/strict';
import { test } from 'node:test';
import { isTrigger, refusalsCounted, triggerOn, upsellBlock, upsellJoined, upsellSettings, type UpsellUser } from './upsell.js';

// The Premium pop-up (chantier 6): its settings, the block the profile
// carries, the triggers the server accepts.

const defaults = upsellSettings({});
const day = 24 * 60 * 60 * 1000;
const now = new Date('2026-12-08T12:00:00Z');
const fresh: UpsellUser = {
  createdAt: new Date(now.getTime() - day),
  upsellShown: [],
  upsellLastAt: null,
  upsellRefusals: 0,
  upsellRefusedAt: null,
  upsellOff: false,
};

test('the settings by default: on, every trigger, 3 days, 14 days, 2 refusals, 5 of 14, 30 a year, from 2027', () => {
  assert.deepEqual(defaults, {
    on: true,
    triggers: ['trackers', 'stats_ready', 'link_found', 'year_end'],
    afterDays: 3,
    everyDays: 14,
    refusals: 2,
    refusalsSince: null,
    trackersDays: 5,
    trackersWindow: 14,
    yearEndDays: 30,
    yearEndFrom: 2027,
  });
  assert.equal(upsellSettings({ UPSELL: 'off' }).on, false);
  assert.deepEqual(upsellSettings({ UPSELL_TRIGGERS: 'link_found, trackers' }).triggers, ['link_found', 'trackers']);
  assert.deepEqual(upsellSettings({ UPSELL_TRIGGERS: '' }).triggers, [], 'set but empty: none on');
  assert.equal(upsellSettings({ UPSELL_EVERY_DAYS: '21' }).everyDays, 21);
  assert.deepEqual(upsellSettings({ UPSELL_REFUSALS_SINCE: '2027-02-01' }).refusalsSince, new Date('2027-02-01T00:00:00Z'));
});

test('a malformed setting or an unknown trigger stops the server, naming it', () => {
  assert.throws(() => upsellSettings({ UPSELL_TRIGGERS: 'trackers,stats' }), /UPSELL_TRIGGERS/);
  assert.throws(() => upsellSettings({ UPSELL_EVERY_DAYS: 'two weeks' }), /UPSELL_EVERY_DAYS/);
  assert.throws(() => upsellSettings({ UPSELL_AFTER_DAYS: '-1' }), /UPSELL_AFTER_DAYS/);
  assert.throws(() => upsellSettings({ UPSELL_REFUSALS: '0' }), /UPSELL_REFUSALS/);
  assert.throws(() => upsellSettings({ UPSELL_REFUSALS_SINCE: 'soon' }), /UPSELL_REFUSALS_SINCE/);
});

test('the block of a new account: on, from its creation plus 3 days', () => {
  const b = upsellBlock(fresh, defaults, false);
  assert.equal(b.on, true);
  assert.equal(b.from, new Date(fresh.createdAt.getTime() + 3 * day).toISOString());
  assert.deepEqual(b.shown, []);
  assert.deepEqual(b.triggers, defaults.triggers);
  assert.deepEqual(b.trackers, { days: 5, window: 14 });
  assert.deepEqual(b.yearEnd, { days: 30, from: 2027 });
});

test('from: the later of the creation plus the delay and the last pop-up plus the interval', () => {
  const old = { ...fresh, createdAt: new Date('2024-01-01T00:00:00Z') };
  assert.equal(upsellBlock(old, defaults, false).from, '2024-01-04T00:00:00.000Z');
  const shown = { ...old, upsellShown: ['trackers'], upsellLastAt: new Date('2026-12-01T10:00:00Z') };
  assert.equal(upsellBlock(shown, defaults, false).from, '2026-12-15T10:00:00.000Z');
  const young = { ...fresh, createdAt: new Date('2026-12-07T00:00:00Z'), upsellLastAt: new Date('2026-11-01T00:00:00Z') };
  assert.equal(upsellBlock(young, defaults, false).from, '2026-12-10T00:00:00.000Z');
});

test('off: two refusals in a row, Premium, the switch, an objection', () => {
  const refused = { ...fresh, upsellRefusals: 2, upsellRefusedAt: new Date('2026-12-01T00:00:00Z') };
  assert.equal(upsellBlock(refused, defaults, false).on, false);
  assert.equal(upsellBlock({ ...refused, upsellRefusals: 1 }, defaults, false).on, true);
  assert.equal(upsellBlock(fresh, defaults, true).on, false);
  assert.equal(upsellBlock(fresh, { ...defaults, on: false }, false).on, false);
  assert.equal(upsellBlock({ ...fresh, upsellOff: true }, defaults, false).on, false);
  assert.equal(upsellBlock({ ...fresh, upsellOff: true }, { ...defaults, refusalsSince: new Date('2030-01-01') }, false).on, false, 'never reset');
});

test('the remote reset: refusals before UPSELL_REFUSALS_SINCE no longer count', () => {
  const refused = { ...fresh, upsellRefusals: 2, upsellRefusedAt: new Date('2026-12-01T00:00:00Z') };
  const reset = { ...defaults, refusalsSince: new Date('2026-12-05T00:00:00Z') };
  assert.equal(refusalsCounted(refused, reset), 0);
  assert.equal(upsellBlock(refused, reset, false).on, true);
  assert.equal(refusalsCounted({ ...refused, upsellRefusedAt: new Date('2026-12-06T00:00:00Z') }, reset), 2);
  assert.equal(refusalsCounted(refused, defaults), 2);
});

test('the triggers the server accepts: the four reasons; the year end from 25 December to 9 January, UTC, from 2027', () => {
  for (const t of ['trackers', 'stats_ready', 'link_found']) assert.equal(isTrigger(t, now, defaults), true, t);
  assert.equal(isTrigger('other', now, defaults), false);
  assert.equal(isTrigger('year_end', now, defaults), false);
  assert.equal(isTrigger('year_end_2027', new Date('2027-12-25T00:00:00Z'), defaults), true);
  assert.equal(isTrigger('year_end_2027', new Date('2028-01-09T23:59:59Z'), defaults), true);
  assert.equal(isTrigger('year_end_2027', new Date('2027-12-24T23:59:59Z'), defaults), false);
  assert.equal(isTrigger('year_end_2027', new Date('2028-01-10T00:00:00Z'), defaults), false);
  assert.equal(isTrigger('year_end_2026', new Date('2026-12-26T00:00:00Z'), defaults), false, 'before the floor');
  assert.equal(isTrigger('year_end_2028', new Date('2027-12-26T00:00:00Z'), defaults), false, 'not that year yet');
});

test('a trigger is on when its reason is in UPSELL_TRIGGERS', () => {
  assert.equal(triggerOn('year_end_2027', defaults), true);
  assert.equal(triggerOn('link_found', { ...defaults, triggers: ['trackers'] }), false);
  assert.equal(triggerOn('year_end_2027', { ...defaults, triggers: ['trackers'] }), false);
});

test('a join keeps both memories: every pop-up shown, the latest, the longest run of refusals, an objection', () => {
  const at = (d: string) => new Date(`${d}T00:00:00Z`);
  const staying = { ...fresh, upsellShown: ['link_found'], upsellLastAt: at('2026-11-20'), upsellRefusals: 0, upsellRefusedAt: null };
  const absorbed = { ...fresh, upsellShown: ['trackers', 'link_found'], upsellLastAt: at('2026-12-01'), upsellRefusals: 1, upsellRefusedAt: at('2026-12-01'), upsellOff: true };
  assert.deepEqual(upsellJoined(staying, absorbed), {
    upsellShown: ['trackers', 'link_found'],
    upsellLastAt: at('2026-12-01'),
    upsellRefusals: 1,
    upsellRefusedAt: at('2026-12-01'),
    upsellOff: true,
  });
  // The last one shown stays last: an answer to it still counts.
  assert.deepEqual(upsellJoined(absorbed, { ...staying, upsellShown: ['stats_ready'], upsellLastAt: at('2026-12-05') }).upsellShown,
    ['trackers', 'link_found', 'stats_ready']);
  assert.deepEqual(upsellJoined(fresh, fresh), { upsellShown: [], upsellLastAt: null, upsellRefusals: 0, upsellRefusedAt: null, upsellOff: false });
  const twice = { ...fresh, upsellRefusals: 2, upsellRefusedAt: at('2026-10-01') };
  const onceLater = { ...fresh, upsellRefusals: 1, upsellRefusedAt: at('2026-12-01') };
  assert.deepEqual([upsellJoined(onceLater, twice).upsellRefusals, upsellJoined(onceLater, twice).upsellRefusedAt], [2, at('2026-10-01')]);
});
