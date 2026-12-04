/**
 * What a phone says it is, in the `X-Device` header of its requests
 * (chantier 9, lot 5): kept on its session for « Mes appareils » (case 79).
 * One of five kinds, never the text as sent; an app that names nothing
 * (1.4.0) is unknown.
 */
export const DEVICES = ['iphone', 'ipad', 'android', 'web', 'other'] as const;
export type Device = (typeof DEVICES)[number];

export function deviceFrom(header: unknown): Device | null {
  if (typeof header !== 'string') return null;
  const value = header.trim().toLowerCase();
  if (value === '') return null;
  return (DEVICES as readonly string[]).includes(value) ? (value as Device) : 'other';
}

export const deviceOf = (req: { headers: Record<string, unknown> }): Device | null => deviceFrom(req.headers['x-device']);
