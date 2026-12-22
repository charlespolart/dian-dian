/**
 * The scripts run by hand against the production database
 * (backend/scripts/prod-*.sql) only read it, and say so to the database
 * itself: a statement that writes, added by mistake, is refused there
 * instead of being run.
 */
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { test } from 'node:test';

const dir = new URL('../../scripts/', import.meta.url);
const scripts = readdirSync(dir).filter((name) => /^prod-.*\.sql$/.test(name)).sort();

/** The SQL statements of a psql script: no comment line, no `\` command. */
function statements(script: string): string[] {
  return script.split('\n')
    .filter((line) => !/^\s*(--|\\)/.test(line))
    .join('\n')
    .split(';')
    .map((statement) => statement.trim())
    .filter((statement) => statement !== '');
}

/** What is wrong with a production script; empty when nothing is. */
function problems(script: string): string[] {
  const found: string[] = [];
  const all = statements(script);
  const guard = all.indexOf('SET default_transaction_read_only = on');
  if (guard === -1) return ['no "SET default_transaction_read_only = on;"'];
  // A read-only session refuses CREATE TEMP TABLE, so that alone may come
  // first: it reads, and what it makes is private to the session. And the
  // session's time zone pinned to UTC, which writes nothing.
  for (const before of all.slice(0, guard)) {
    if (!/^CREATE TEMP TABLE /.test(before) && before !== "SET TIME ZONE 'UTC'") found.push(`before the guard: ${before.slice(0, 60)}`);
  }
  for (const after of all.slice(guard + 1)) {
    if (!/^(SELECT|WITH)\s/.test(after)) found.push(`after the guard, not a read: ${after.slice(0, 60)}`);
    // A SELECT can turn the guard off (set_config), and so can a second SET.
    if (/set_config|default_transaction_read_only/i.test(after)) found.push(`after the guard, touches the guard: ${after.slice(0, 60)}`);
  }
  // psql's own commands are not SQL and the guard does not see them: a new
  // connection (\c) starts a session without it, \i runs another file, \!
  // a shell. Only the ones that print and format, and "stop on error".
  for (const line of script.split('\n')) {
    if (/^\s*\\/.test(line) && !/^\s*\\(echo\b|pset\b|set ON_ERROR_STOP on\s*$)/.test(line)) found.push(`psql command: ${line.trim().slice(0, 60)}`);
  }
  return found;
}

test('the production scripts are found', () => {
  assert.ok(scripts.includes('prod-stats.sql') && scripts.includes('prod-purchases.sql'), `found: ${scripts.join(', ')}`);
});

const GUARD = 'SET default_transaction_read_only = on;';
const ok = `\\pset format aligned\n${GUARD}\n\\echo === Titre ===\nSELECT 1;\n`;

test('a script that sets the guard and then reads has no problem', () => {
  assert.deepEqual(problems(ok), []);
  assert.deepEqual(problems(`\\set ON_ERROR_STOP on\nCREATE TEMP TABLE u AS\nSELECT 1;\n${GUARD}\nWITH a AS (SELECT 1) SELECT * FROM a;\n`), [], 'a temporary table may come first');
  assert.deepEqual(problems(`SET TIME ZONE 'UTC';\n${ok}`), [], 'the session\'s time zone pinned to UTC may come first');
});

test('what gets a script refused', () => {
  const refused = (script: string, what: string) => assert.notDeepEqual(problems(script), [], what);
  refused('SELECT 1;\n', 'no guard');
  refused(`SELECT 1;\n${GUARD}\nSELECT 2;\n`, 'a read before the guard');
  refused(`${ok}UPDATE users SET vip = true;\n`, 'a statement that writes');
  refused(`${ok}\\c other_database\nSELECT 1;\n`, 'a new connection: the guard is gone with the session');
  refused(`${ok}\\i other.sql\n`, 'another file, unchecked');
  refused(`${ok}\\! rm -rf /tmp/x\n`, 'a shell command');
  refused(`${ok}SELECT set_config('default_transaction_read_only', 'off', false);\n`, 'the guard turned off by a SELECT');
  refused(`${ok}SET default_transaction_read_only = off;\n`, 'the guard turned off');
  refused(`SET TIME ZONE 'Europe/Paris';\n${ok}`, 'another time zone: UTC only');
  refused(`SET search_path = other;\n${ok}`, 'another setting before the guard');
  refused(`${ok}WITH x AS (SELECT set_config('default_transaction_read_only', 'off', false)) SELECT * FROM x;\n`, 'the same, inside a WITH');
});

for (const name of scripts) {
  test(`${name} makes its session read-only, then only reads`, () => {
    assert.deepEqual(problems(readFileSync(new URL(name, dir), 'utf8')), []);
  });
}

// Accounts without an address (chantier 9: the invisible account) have a
// NULL e-mail: `NOT (vip OR email ILIKE '%@example.com' …)` is then unknown,
// and such an account would vanish from every count without a word.
test('the test-account filter compares e-mails through coalesce, so an account without one is counted', () => {
  for (const name of scripts) {
    const text = readFileSync(new URL(name, dir), 'utf8').split('\n').filter((line) => !/^\s*--/.test(line)).join('\n');
    const bare = text.match(/(?<!coalesce\()\b(?:u\.)?email\s+(?:ILIKE|=)\s+'/gi) ?? [];
    assert.deepEqual(bare, [], `${name}: an e-mail compared without coalesce`);
  }
});

// Open points, 2026-12-08: a Cycle tracker's days are health data, kept on the
// person's consent for that person alone — no statement that reads the
// trackers or their days counts one.
test('every statement that reads the trackers or their days leaves Cycle out', () => {
  let seen = 0;
  for (const name of scripts) {
    for (const statement of statements(readFileSync(new URL(name, dir), 'utf8'))) {
      if (!/\b(?:FROM|JOIN)\s+(?:pages|cells)\b/i.test(statement)) continue;
      seen += 1;
      assert.match(statement, /\bp\.template IS DISTINCT FROM 'cycle'/, `${name}: ${statement.slice(0, 80)}`);
    }
  }
  assert.ok(seen >= 5, `the statements that read trackers were found (${seen})`);
});

// Chantier 6: the Premium pop-up read by trigger — shown, tapped, put off, the
// purchases on its own walls — and whether the accounts that saw it coloured a
// day in the 7 days after, against the 7 days before (Cycle left out, above).
test('prod-events.sql follows the Premium pop-up by trigger, and the colouring around it', () => {
  const read = statements(readFileSync(new URL('prod-events.sql', dir), 'utf8'));
  const journey = read.filter((s) => s.includes("'^upsell\\.") && s.includes("'^purchase\\.upsell_"));
  assert.equal(journey.length, 1, 'one statement: the pop-up and its walls');
  const around = read.filter((s) => s.includes("'^upsell\\.") && /\bFROM\s+cells\b/i.test(s));
  assert.equal(around.length, 1, 'one statement: the days coloured around it');
  // The pop-up comes seconds after a cell of today: the day it showed is in
  // neither window, or « before » is all but 100% and « after » counts that session.
  assert.match(around[0], /date_trunc\('day', s\.at\) - interval '7 days'/, 'before: the 7 days before the day shown');
  assert.match(around[0], /date_trunc\('day', s\.at\) \+ interval '1 day'/, 'after: from the next day');
  assert.match(around[0], /date_trunc\('day', s\.at\) \+ interval '8 days'/, 'after: 7 days long');
  assert.match(around[0], /s\.at < now\(\) - interval '8 days'/, 'only pop-ups whose 7 days after are over');
  // Charles, 2026-12-09: with the VIP accounts, as every section of the stats scripts.
  for (const s of [...journey, ...around]) assert.match(s, /\bu\.vip OR\b/, 'the VIP accounts are left out with the test accounts');
});

// Charles, 2026-12-09: the stats scripts leave out the VIP accounts wherever
// they leave out the test accounts, so their sections count the same people
// (the scripts only read; no product logic reads the flag).
for (const name of scripts) {
  test(`${name} leaves out the VIP accounts with the test accounts`, () => {
    const lines = readFileSync(new URL(name, dir), 'utf8').split('\n').filter((line) => !/^\s*--/.test(line));
    const without = lines.filter((line) => line.includes("ILIKE '%@example.com'") && !/\bvip\b/.test(line));
    assert.deepEqual(without, []);
  });
}

// The review accounts given to the stores (premium@, free@, review-android@)
// live at the landing page's domain since 2026-12-22: the app's first domain,
// where they were, was given up that day (Charles: no trace of it must
// remain). No one else can have an address at a domain that is ours.
for (const name of scripts) {
  test(`${name} leaves out the review accounts where they are now, and names no domain given up`, () => {
    const script = readFileSync(new URL(name, dir), 'utf8');
    const filters = script.split('\n').filter((line) => !/^\s*--/.test(line) && line.includes("ILIKE '%@example.com'"));
    assert.deepEqual(filters.filter((line) => !line.includes("ILIKE '%@diandiantracker.com'")), []);
    assert.doesNotMatch(script, /mydiandian/i);
  });
}
