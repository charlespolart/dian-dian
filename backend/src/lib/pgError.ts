import { DrizzleQueryError } from 'drizzle-orm';

/**
 * Reading a failed database write: was it the row, or the moment?
 *
 * drizzle wraps the driver's error (the cause carries PostgreSQL's SQLSTATE,
 * five characters); an error with no SQLSTATE is not the database's answer
 * at all — a connection that dropped, a value that could not even be sent.
 * Classes: https://www.postgresql.org/docs/16/errcodes-appendix.html
 */
const SQLSTATE = /^[0-9A-Z]{5}$/;

export function sqlState(err: unknown): string | null {
  for (const candidate of [err, (err as { cause?: unknown } | null | undefined)?.cause]) {
    const code = (candidate as { code?: unknown } | null | undefined)?.code;
    if (typeof code === 'string' && SQLSTATE.test(code)) return code;
  }
  return null;
}

/**
 * Failures of the moment, which a second try may not meet: connection (08),
 * transaction rolled back by the database (40: serialization, deadlock),
 * out of resources (53), cancelled or shut down (57), lock not available.
 */
const PASSING = (state: string) => ['08', '40', '53', '57'].includes(state.slice(0, 2)) || state === '55P03';

/**
 * Whether the database refused the write for what it was asked to write, and
 * would again: a character it cannot store, a value too long, a reference to
 * a row deleted since — or a table or a column that is not there, after a
 * rollback of the code but not of the request. False for a failure of the
 * moment and for anything that is not the database's answer.
 */
export function refusesTheRow(err: unknown): boolean {
  const state = sqlState(err);
  return state !== null && !PASSING(state);
}

type PgFields = { code?: unknown; severity?: unknown; table_name?: unknown; column_name?: unknown; constraint_name?: unknown };

/** PostgreSQL's own answer (postgres-js's PostgresError): it has a severity. */
const fromPostgres = (x: unknown): x is PgFields => typeof x === 'object' && x !== null && typeof (x as PgFields).severity === 'string';

/** What names a database failure: its SQLSTATE and the names it concerns — never its message or detail, which may quote a value. */
function databaseFailure(pg: PgFields | null): string {
  const named = (label: string, value: unknown) => (typeof value === 'string' && value !== '' ? [`${label} ${value}`] : []);
  const parts = pg === null ? [] : [...named('SQLSTATE', pg.code), ...named('table', pg.table_name), ...named('column', pg.column_name), ...named('constraint', pg.constraint_name)];
  return `database error (${parts.length > 0 ? parts.join(', ') : 'no SQLSTATE'})`;
}

/**
 * What the server's log may say of an error (final review of the open
 * points, I1). A failed query's own message is the whole statement with
 * every value (drizzle's « params: … »), and PostgreSQL's may quote a value
 * or a row (its `detail`): a tracker's days — a Cycle's among them — would
 * then sit in the journal for months. Of a database error: its SQLSTATE,
 * table, column and constraint, and where it was thrown; of any other
 * error: its message and where; of what is not an error: its type.
 */
export function loggableError(err: unknown): string {
  if (!(err instanceof Error)) return `not an Error (${err === null ? 'null' : typeof err})`;
  const frames = (err.stack ?? '').split('\n').filter((line) => /^\s+at /.test(line)).slice(0, 10);
  const cause = (err as { cause?: unknown }).cause;
  const head = err instanceof DrizzleQueryError ? databaseFailure(fromPostgres(cause) ? cause : null)
    : fromPostgres(err) ? databaseFailure(err)
    : fromPostgres(cause) ? `${err.name}: ${err.message} — ${databaseFailure(cause)}`
    : `${err.name}: ${err.message}`;
  return [head, ...frames].join('\n');
}
