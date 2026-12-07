/**
 * A restore key in software, for the test suites (chantier 9, lot 6): what
 * Google Play services do on an Android phone. It makes a P-256 key pair
 * bound to an app (its package name and the SHA-256 of its signing
 * certificate, said in the `origin`), answers a creation with an
 * attestation object of format `none`, and a reading with an assertion —
 * the JSON an app gets from `CreateRestoreCredentialResponse.responseJson`
 * and `RestoreCredential.authenticationResponseJson`. Its state is a
 * string: copying it is the transfer to the next phone. Never used by the
 * server itself.
 */
import crypto from 'crypto';

const b64u = (bytes: Uint8Array) => Buffer.from(bytes).toString('base64url');
const sha256 = (bytes: Uint8Array | string) => crypto.createHash('sha256').update(bytes).digest();

/** The origin of an app signed by a certificate that exists nowhere. */
export const TEST_ORIGIN = `android:apk-key-hash:${b64u(sha256('a test signing certificate'))}`;

type Held = { credId: string; privateKey: string; rpId: string; userHandle: string };

export type SoftwareRestoreKey = {
  /** `CreateRestoreCredentialRequest(requestJson)`: a new key replaces the one held. */
  create(optionsJson: string): string;
  /** `GetRestoreCredentialOption(requestJson)`: null when the phone holds no key (NoCredentialException). */
  get(optionsJson: string): string | null;
  /** `ClearCredentialStateRequest(TYPE_CLEAR_RESTORE_CREDENTIAL)`. */
  clear(): void;
  /** What the phone holds: given to another [softwareRestoreKey], the key has followed. */
  state(): string;
};

/**
 * [keeps]: a creation hands back the key the phone already holds instead of
 * making a new pair — what the server must stand, should Android do so on a
 * phone that was restored.
 */
export function softwareRestoreKey(opts: { origin?: string; packageName?: string | null; state?: string; counter?: number; keeps?: boolean } = {}): SoftwareRestoreKey {
  let held: Held | null = opts.state ? (JSON.parse(opts.state) as Held | null) : null;
  const origin = opts.origin ?? TEST_ORIGIN;
  const packageName = opts.packageName === undefined ? 'app.mydiandian' : opts.packageName;

  const clientData = (type: 'webauthn.create' | 'webauthn.get', challenge: string) =>
    Buffer.from(JSON.stringify({ type, challenge, origin, ...(packageName ? { androidPackageName: packageName } : {}) }));

  return {
    create(optionsJson) {
      const options = JSON.parse(optionsJson) as { challenge: string; rp: { id: string }; user: { id: string } };
      if (!(opts.keeps && held)) {
        const { privateKey } = crypto.generateKeyPairSync('ec', { namedCurve: 'P-256' });
        held = {
          credId: b64u(crypto.randomBytes(32)),
          privateKey: b64u(privateKey.export({ format: 'der', type: 'pkcs8' })),
          rpId: options.rp.id,
          userHandle: options.user.id,
        };
      }
      const credId = Buffer.from(held.credId, 'base64url');
      const jwk = crypto.createPublicKey(crypto.createPrivateKey({ key: Buffer.from(held.privateKey, 'base64url'), format: 'der', type: 'pkcs8' })).export({ format: 'jwk' });
      // COSE_Key, EC2 / ES256 / P-256: {1: 2, 3: -7, -1: 1, -2: x, -3: y}.
      const coseKey = Buffer.concat([
        Buffer.from([0xa5, 0x01, 0x02, 0x03, 0x26, 0x20, 0x01, 0x21, 0x58, 0x20]), Buffer.from(jwk.x!, 'base64url'),
        Buffer.from([0x22, 0x58, 0x20]), Buffer.from(jwk.y!, 'base64url'),
      ]);
      // rpIdHash, flags (user present + attested credential data), counter 0,
      // then the attested credential data: aaguid, the id's length, the id, the key.
      const authData = Buffer.concat([
        sha256(options.rp.id), Buffer.from([0x41]), Buffer.alloc(4),
        Buffer.alloc(16), Buffer.from([0x00, credId.length]), credId, coseKey,
      ]);
      // {"fmt": "none", "attStmt": {}, "authData": bytes}.
      const attestationObject = Buffer.concat([
        Buffer.from([0xa3, 0x63]), Buffer.from('fmt'), Buffer.from([0x64]), Buffer.from('none'),
        Buffer.from([0x67]), Buffer.from('attStmt'), Buffer.from([0xa0]),
        Buffer.from([0x68]), Buffer.from('authData'), Buffer.from([0x58, authData.length]), authData,
      ]);
      return JSON.stringify({
        id: held.credId,
        rawId: held.credId,
        type: 'public-key',
        authenticatorAttachment: 'platform',
        response: {
          clientDataJSON: b64u(clientData('webauthn.create', options.challenge)),
          attestationObject: b64u(attestationObject),
          transports: ['internal'],
        },
        clientExtensionResults: {},
      });
    },

    get(optionsJson) {
      if (!held) return null;
      const options = JSON.parse(optionsJson) as { challenge: string; rpId: string };
      const clientDataJSON = clientData('webauthn.get', options.challenge);
      // rpIdHash, flags (user present, not verified: what Android sends), the
      // counter: restoring copies the same key, so two phones say the same one.
      const counter = Buffer.alloc(4);
      counter.writeUInt32BE(opts.counter ?? 0);
      const authenticatorData = Buffer.concat([sha256(options.rpId), Buffer.from([0x01]), counter]);
      const key = crypto.createPrivateKey({ key: Buffer.from(held.privateKey, 'base64url'), format: 'der', type: 'pkcs8' });
      const signature = crypto.sign('sha256', Buffer.concat([authenticatorData, sha256(clientDataJSON)]), key);
      return JSON.stringify({
        id: held.credId,
        rawId: held.credId,
        type: 'public-key',
        authenticatorAttachment: 'platform',
        response: {
          clientDataJSON: b64u(clientDataJSON),
          authenticatorData: b64u(authenticatorData),
          signature: b64u(signature),
          userHandle: held.userHandle,
        },
        clientExtensionResults: {},
      });
    },

    clear() {
      held = null;
    },

    state() {
      return JSON.stringify(held);
    },
  };
}
