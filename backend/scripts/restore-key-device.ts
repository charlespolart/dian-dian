/**
 * A phone's restore key for the app's end-to-end suite (chantier 9, lot 6):
 * `flutter_app/integration/backend_e2e_test.dart` runs this in place of the
 * native channel, so that the real app code talks to the real server with
 * answers a server can verify. One process per call; the phone's key is the
 * state file — copying it is the transfer to the next phone.
 *
 *   npx tsx scripts/restore-key-device.ts create <state file>   (the request JSON on stdin → the answer)
 *   npx tsx scripts/restore-key-device.ts get <state file>      (the request JSON on stdin → the answer, or nothing: no key)
 *   npx tsx scripts/restore-key-device.ts clear <state file>
 */
import { existsSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { softwareRestoreKey } from '../src/lib/softwareRestoreKey.js';

const [verb, file] = process.argv.slice(2);
if (!file || !['create', 'get', 'clear'].includes(verb)) {
  console.error('usage: restore-key-device.ts create|get|clear <state file>');
  process.exit(2);
}
if (verb === 'clear') {
  rmSync(file, { force: true });
  process.exit(0);
}
const request = readFileSync(0, 'utf8');
const phone = softwareRestoreKey({ state: existsSync(file) ? readFileSync(file, 'utf8') : undefined });
if (verb === 'create') {
  process.stdout.write(phone.create(request));
  writeFileSync(file, phone.state());
} else {
  process.stdout.write(phone.get(request) ?? '');
}
