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
    send: (_payload, options) => new Promise((_resolve, reject) => {
      seen = options?.signal;
      options?.signal?.addEventListener('abort', () => reject(options.signal!.reason));
    }),
  };
  const started = Date.now();
  await assert.rejects(deliver(hung, mail, 50));
  assert.ok(Date.now() - started < 2000);
  assert.equal(seen?.aborted, true, 'the request itself is cancelled');
});
