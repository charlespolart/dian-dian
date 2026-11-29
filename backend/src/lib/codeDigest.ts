import { createHmac } from 'node:crypto';
import { env } from './env.js';

/**
 * What the server keeps of an e-mail code (chantier 9, lot 2): an HMAC of
 * the address and the code under the server's secret, so that a backup of
 * the table does not give six digits back in an instant.
 */
export function codeDigest(address: string, code: string): string {
  return createHmac('sha256', env.JWT_SECRET).update(`email-code\0${address}\0${code}`).digest('hex');
}
