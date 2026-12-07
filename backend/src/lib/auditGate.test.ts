import assert from 'node:assert/strict';
import { test } from 'node:test';
import { auditVerdict } from './auditGate.js';

// The shape of `npm audit --json` (npm 7 and later): a vulnerable package
// lists its own advisories as objects, and the packages it is vulnerable
// through as names.
const report = (vulnerabilities: Record<string, unknown>) => ({ auditReportVersion: 2, vulnerabilities });
const advisory = (id: string, severity: string, name = 'pkg') => ({ source: 1, name, title: `${name} is weak`, url: `https://github.com/advisories/${id}`, severity, range: '<2' });
const TODAY = new Date('2026-12-07T12:00:00Z');

test('a high or critical advisory blocks; a moderate or low one does not', () => {
  const v = auditVerdict(report({
    a: { name: 'a', severity: 'high', via: [advisory('GHSA-aaaa-aaaa-aaaa', 'high', 'a')] },
    b: { name: 'b', severity: 'critical', via: [advisory('GHSA-bbbb-bbbb-bbbb', 'critical', 'b')] },
    c: { name: 'c', severity: 'moderate', via: [advisory('GHSA-cccc-cccc-cccc', 'moderate', 'c')] },
    d: { name: 'd', severity: 'high', via: ['a'] }, // through a: the advisory is a's, counted once
  }), [], TODAY);
  assert.deepEqual(v.blocking.map((x) => x.id).sort(), ['GHSA-aaaa-aaaa-aaaa', 'GHSA-bbbb-bbbb-bbbb']);
});

test('an advisory named in the list with a date still to come waits; past its date it blocks again', () => {
  const r = report({ a: { name: 'a', severity: 'high', via: [advisory('GHSA-aaaa-aaaa-aaaa', 'high', 'a')] } });
  const allowed = [{ id: 'GHSA-aaaa-aaaa-aaaa', reason: 'no fix yet', until: '2026-12-31' }];
  assert.deepEqual([auditVerdict(r, allowed, TODAY).blocking.length, auditVerdict(r, allowed, TODAY).waiting.length], [0, 1]);
  assert.equal(auditVerdict(r, allowed, new Date('2027-01-01T00:00:00Z')).blocking.length, 1, 'the list never forgets for good');
});

test('a list entry without a reason or a date is refused: nobody silences an advisory in passing', () => {
  assert.throws(() => auditVerdict(report({}), [{ id: 'GHSA-aaaa-aaaa-aaaa', reason: '', until: '2026-12-31' }], TODAY));
  assert.throws(() => auditVerdict(report({}), [{ id: 'GHSA-aaaa-aaaa-aaaa', reason: 'x', until: 'soon' }], TODAY));
});

test('a report npm could not make (registry unreachable) is a failure, never a pass', () => {
  assert.throws(() => auditVerdict({ error: { code: 'ENOTFOUND', summary: 'request failed' } }, [], TODAY), /ENOTFOUND/);
  assert.throws(() => auditVerdict({}, [], TODAY));
});
