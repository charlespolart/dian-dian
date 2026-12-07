import assert from 'node:assert/strict';
import { test } from 'node:test';
import { deliver, type Sender } from './email.js';

const mail = { from: 'Dian Dian <contact@example.com>', to: 'someone@example.com', subject: 'Code', html: '<p>123456</p>' };

test('an e-mail the provider refused is a failure, not a silent success (send_failed)', async () => {
  const refusing: Sender = { send: async () => ({ data: null, error: { name: 'validation_error', statusCode: 422, message: 'someone@example.com is invalid' } }) };
  await assert.rejects(deliver(refusing, mail), (err: Error) => {
    assert.match(err.message, /validation_error/);
    assert.doesNotMatch(err.message, /someone@example\.com/, 'never the address in the log');
    return true;
  });
});

test('an e-mail sent is a success', async () => {
  const sending: Sender = { send: async () => ({ data: { id: 'x' }, error: null }) };
  await deliver(sending, mail);
});

test('a provider that does not answer gives up after the delay: no route waits on it, no account row stays held', async () => {
  let seen: AbortSignal | undefined;
  const hung: Sender = {
    // A real request keeps the process alive by its socket; this one by a
    // timer of its own — `AbortSignal.timeout`'s keeps nothing alive, and
    // Node 22 (the server's, the CI's) would end the file with it pending.
    send: (_payload, options) => new Promise((_resolve, reject) => {
      seen = options?.signal;
      const alive = setInterval(() => {}, 1000);
      options?.signal?.addEventListener('abort', () => {
        clearInterval(alive);
        reject(options.signal!.reason);
      });
    }),
  };
  const started = Date.now();
  await assert.rejects(deliver(hung, mail, 50));
  assert.ok(Date.now() - started < 2000);
  assert.equal(seen?.aborted, true, 'the request itself is cancelled');
});
