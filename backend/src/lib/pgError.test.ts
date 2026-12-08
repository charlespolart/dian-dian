import assert from 'node:assert/strict';
import { test } from 'node:test';
import { readdirSync, readFileSync } from 'node:fs';
import { DrizzleQueryError } from 'drizzle-orm';
import postgres from 'postgres';
import { loggableError, refusesTheRow, sqlState } from './pgError.js';

// The shapes seen in the logs: drizzle wraps the driver's error in `cause`.
const wrapped = (code: string) => Object.assign(new Error('Failed query'), { cause: Object.assign(new Error('db'), { code }) });

test('sqlState reads the code of a database error, through drizzle\'s wrapper', () => {
  assert.equal(sqlState(wrapped('22021')), '22021');
  assert.equal(sqlState(Object.assign(new Error('db'), { code: '23505' })), '23505');
});

test('sqlState is null for what is not the database\'s answer', () => {
  assert.equal(sqlState(wrapped('CONNECTION_CLOSED')), null, 'the driver lost its connection');
  assert.equal(sqlState(wrapped('ECONNRESET')), null);
  assert.equal(sqlState(new RangeError('Invalid time value')), null);
  assert.equal(sqlState(wrapped('2202')), null);
  assert.equal(sqlState('boom'), null);
  assert.equal(sqlState(null), null);
  assert.equal(sqlState(undefined), null);
});

test('a row the database refuses for what it holds would be refused again', () => {
  assert.equal(refusesTheRow(wrapped('22021')), true, 'a character the encoding refuses');
  assert.equal(refusesTheRow(wrapped('22P05')), true, 'a character jsonb refuses');
  assert.equal(refusesTheRow(wrapped('22001')), true, 'a value too long');
  assert.equal(refusesTheRow(wrapped('23503')), true, 'the account deleted a moment ago');
  assert.equal(refusesTheRow(wrapped('42P01')), true, 'the table missing after a rollback: the purchase still counts');
  assert.equal(refusesTheRow(wrapped('42703')), true, 'a column missing after a rollback');
});

test('a failure that may not happen again is not about the row', () => {
  assert.equal(refusesTheRow(wrapped('08006')), false, 'connection failure');
  assert.equal(refusesTheRow(wrapped('40001')), false, 'serialization failure');
  assert.equal(refusesTheRow(wrapped('40P01')), false, 'deadlock');
  assert.equal(refusesTheRow(wrapped('53300')), false, 'too many connections');
  assert.equal(refusesTheRow(wrapped('57014')), false, 'query cancelled');
  assert.equal(refusesTheRow(wrapped('57P01')), false, 'the database is shutting down');
  assert.equal(refusesTheRow(wrapped('55P03')), false, 'lock not available');
  assert.equal(refusesTheRow(wrapped('CONNECTION_CLOSED')), false, 'no answer from the database at all');
  assert.equal(refusesTheRow(new Error('boom')), false);
});

// Final review of the open points, I1: a failed query's own message is the whole statement with
// every value (drizzle: « params: … »), and PostgreSQL's may quote a value or a row (`detail`) —
// a Cycle tracker's days among them, in the journal for months. The log gets what names the
// failure, and where; never a value.
/** postgres-js's PostgresError, as the driver makes it: from PostgreSQL's fields (its types say a message only). */
const pgError = (fields: Record<string, string>) => new (postgres.PostgresError as unknown as new (x: Record<string, string>) => Error)(fields);

test('of a database error the log gets its SQLSTATE, table, column, constraint and where — never a value', () => {
  const pg = pgError({
    message: 'invalid input syntax for type date: "2026-03-14"', severity: 'ERROR', code: '22007', table_name: 'cells', column_name: 'date',
    detail: 'Key (page_id, date)=(p1, 2026-03-14) already exists.',
  });
  const failed = new DrizzleQueryError('insert into "cells" ("page_id", "date", "comment") values ($1, $2, $3)', ['p1', '2026-03-14', 'règles abondantes'], pg);
  const unique = pgError({ message: 'duplicate key value violates unique constraint "cells_pkey"', severity: 'ERROR', code: '23505', table_name: 'cells', constraint_name: 'cells_pkey' });
  for (const [err, head] of [
    [failed, 'database error (SQLSTATE 22007, table cells, column date)'],
    [pg, 'database error (SQLSTATE 22007, table cells, column date)'],
    [new DrizzleQueryError('select 1 where $1', ['secret'], unique), 'database error (SQLSTATE 23505, table cells, constraint cells_pkey)'],
    [new DrizzleQueryError('select 1 where $1', ['secret'], new Error('write CONNECTION_CLOSED localhost:5432')), 'database error (no SQLSTATE)'],
  ] as const) {
    const said = loggableError(err);
    assert.equal(said.split('\n')[0], head);
    assert.ok(!/2026-03-14|règles|secret|p1|Key \(|params|CONNECTION/.test(said), said);
    assert.match(said, /\n\s+at /, 'where it was thrown');
  }
});

test('of any other error, its message and where; of what is not an error, its type', () => {
  assert.match(loggableError(new Error('E-mail not sent: rate_limit')), /^Error: E-mail not sent: rate_limit\n\s+at /);
  assert.match(loggableError(new RangeError('Invalid time value')), /^RangeError: Invalid time value\n/);
  const wrapped = new Error('The copy was not taken', { cause: pgError({ message: 'value "x" out of range', severity: 'ERROR', code: '22003', table_name: 'cells' }) });
  assert.equal(loggableError(wrapped).split('\n')[0], 'Error: The copy was not taken — database error (SQLSTATE 22003, table cells)');
  assert.deepEqual([loggableError('boom'), loggableError(null), loggableError(undefined), loggableError({ message: 'x' })],
    ['not an Error (string)', 'not an Error (null)', 'not an Error (undefined)', 'not an Error (object)']);
});

// Every log line the server writes from an error goes through loggableError: an error printed
// whole, or its message, may carry what a query wrote.
test('no log line of the server prints an error but through loggableError', () => {
  const found: string[] = [];
  const walk = (dir: URL) => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      if (entry.isDirectory()) { walk(new URL(`${entry.name}/`, dir)); continue; }
      if (!entry.name.endsWith('.ts') || entry.name.endsWith('.test.ts')) continue;
      readFileSync(new URL(entry.name, dir), 'utf8').split('\n').forEach((line, i) => {
        if (!/console\.(error|warn|log)\(/.test(line)) return;
        // The words of the line's own text are not values: a string says nothing, a template only its ${…}.
        const rest = line.slice(line.search(/console\.(error|warn|log)\(/)).replace(/console\.(error|warn|log)\(/g, '')
          .replace(/'(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*"/g, "''")
          .replace(/`[^`]*`/g, (text) => (text.match(/\$\{[^}]*\}/g) ?? []).join(' '))
          .replace(/loggableError\((?:[^()]|\([^()]*\))*\)/g, '');
        if (/\b(err|error|cause)\b|\.cause\b|\.message\b/.test(rest)) found.push(`${entry.name}:${i + 1}: ${line.trim().slice(0, 100)}`);
      });
    }
  };
  walk(new URL('../', import.meta.url));
  assert.deepEqual(found, []);
});
