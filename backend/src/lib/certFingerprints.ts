/**
 * The SHA-256 fingerprints of the certificates the Android app is signed
 * with (`ANDROID_CERT_SHA256`), as the Play Console shows them (`AB:CD:…`),
 * comma-separated. One that is not a fingerprint is refused here, when the
 * settings are read, by a message that names the setting (chantier 9, lot
 * 6; final review, M11). No dependency: the settings load before anything.
 */
export function certFingerprints(raw: string | undefined): string[] {
  const entries = (raw ?? '').split(',').map((entry) => entry.trim()).filter(Boolean);
  for (const entry of entries) {
    if (!/^[0-9a-fA-F]{64}$/.test(entry.replace(/:/g, ''))) {
      throw new Error(`ANDROID_CERT_SHA256: "${entry.slice(0, 100)}" is not a SHA-256 fingerprint (32 bytes of hexadecimal, as the Play Console shows it: AB:CD:…)`);
    }
  }
  return entries;
}
