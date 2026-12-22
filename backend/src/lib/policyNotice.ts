import { isRelayAddress } from './addressChange.js';

/**
 * Who gets the e-mail that says the privacy policy changed (its section
 * « Modifications » promises one for an important change): every address of
 * an account, proved or not — the accounts made with a password before the
 * codes never proved theirs —, but Apple's relays, where nothing from us
 * arrives, and the test accounts the stats leave out too — the stores' review
 * accounts among them, at the landing page's domain, where no one else can
 * have an address.
 */
export function policyNoticeAddress(email: string | null): boolean {
  if (!email) return false;
  const address = email.trim();
  if (isRelayAddress(address)) return false;
  return !/@(example\.com|overridedev\.com|diandiantracker\.com)$/i.test(address) && address.toLowerCase() !== 'demo@diandian.app';
}
