import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ageBucket, laterKind } from './accountCounts.js';

const day = 24 * 60 * 60 * 1000;
const created = new Date('2026-11-01T10:00:00Z');
const after = (days: number, extraMs = 0) => new Date(created.getTime() + days * day + extraMs);

test('how long the account had lived when it got an identity: 0, 1–2, 3–6, 7–29, 30+ days', () => {
  assert.equal(ageBucket(created, after(0, 23 * 3600 * 1000)), 'd0');
  assert.equal(ageBucket(created, after(1)), 'd1_2');
  assert.equal(ageBucket(created, after(2, day - 1)), 'd1_2');
  assert.equal(ageBucket(created, after(3)), 'd3_6');
  assert.equal(ageBucket(created, after(6, day - 1)), 'd3_6');
  assert.equal(ageBucket(created, after(7)), 'd7_29');
  assert.equal(ageBucket(created, after(29, day - 1)), 'd7_29');
  assert.equal(ageBucket(created, after(30)), 'd30plus');
  assert.equal(ageBucket(created, new Date(created.getTime() - 1000)), 'd0', 'a clock a little behind counts as the first day');
});

test('an invisible account attached or joined later: by its age, and whether it had bought (no id anywhere)', () => {
  assert.equal(laterKind('attached_later', created, after(4), true), 'account.attached_later.d3_6.paid');
  assert.equal(laterKind('joined', created, after(0), false), 'account.joined.d0.free');
});
