import assert from 'node:assert/strict';
import { test } from 'node:test';
import { parseCopy } from './copies.js';
import { parseMutation } from '../sync/mutations.js';
import { text } from './textLength.js';

// A limit counts UTF-16 code units — what zod 3 counted, what the app counts
// (`flutter_app/lib/widgets/utf16_length_limit.dart`), and what app 1.4.0
// was built against. zod 4 counts code points past the limit (review I2).
const EMOJI = '😀'; // two UTF-16 units, one code point

test('a limit counts UTF-16 units: 18 emoji are 36 units, past 35', () => {
  assert.equal(text({ max: 35 }).safeParse(EMOJI.repeat(18)).success, false);
  assert.equal(text({ max: 35 }).safeParse(EMOJI.repeat(17) + 'a').success, true, '35 units');
});

test('a minimum counts UTF-16 units too: one emoji is two units', () => {
  assert.equal(text({ min: 2, max: 10 }).safeParse(EMOJI).success, true);
  assert.equal(text({ min: 2, max: 10 }).safeParse('a').success, false);
});

test('a refusal says which limit, as zod 3 said it', () => {
  const tooBig = text({ max: 3 }).safeParse('abcd');
  assert.ok(!tooBig.success);
  assert.deepEqual([tooBig.error.issues[0].code, tooBig.error.issues[0].message], ['too_big', 'String must contain at most 3 character(s)']);
  const tooSmall = text({ min: 1, max: 3 }).safeParse('');
  assert.ok(!tooSmall.success);
  assert.deepEqual([tooSmall.error.issues[0].code, tooSmall.error.issues[0].message], ['too_small', 'String must contain at least 1 character(s)']);
  assert.equal('input' in tooBig.error.issues[0], false, 'never the text sent');
});

const ID = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const mutation = (kind: string, data: Record<string, unknown>) => ({ id: ID(900), kind, waited: false, base: null, data });

test('a change a phone sends keeps the limits of before: title, label, comment', () => {
  const create = (title: string) => parseMutation(mutation('page.create', { id: ID(1), title }));
  assert.equal(create(EMOJI.repeat(18)), null, 'a title of 36 units');
  assert.notEqual(create(EMOJI.repeat(17) + 'a'), null, 'a title of 35 units');
  assert.equal(parseMutation(mutation('legend.create', { id: ID(2), pageId: ID(1), color: '#123456', label: EMOJI.repeat(16) })), null, 'a label of 32 units');
  assert.notEqual(parseMutation(mutation('legend.create', { id: ID(2), pageId: ID(1), color: '#123456', label: EMOJI.repeat(15) })), null, 'a label of 30 units');
  const cell = (comment: string) => parseMutation(mutation('cell.set', { pageId: ID(1), year: 2026, month: 3, day: 1, color: '#123456', comment }));
  assert.equal(cell(EMOJI.repeat(101)), null, 'a comment of 202 units');
  assert.notEqual(cell(EMOJI.repeat(100)), null, 'a comment of 200 units');
});

test('a copy a phone sends keeps them too', () => {
  const copy = (title: string) => parseCopy({ id: ID(1), key: 'A'.repeat(43), origin: ID(2), pages: [{ id: ID(10), title, legends: [], cells: [] }] });
  assert.equal(copy(EMOJI.repeat(18)).ok, false);
  assert.equal(copy(EMOJI.repeat(17) + 'a').ok, true);
});
