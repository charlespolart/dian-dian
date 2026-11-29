/** An address half-hidden for a screen or an e-mail: `m•••@exemple.fr` (cases 24 and 77). */
export function maskEmail(email: string): string {
  const at = email.lastIndexOf('@');
  const first = [...email.slice(0, at)][0] ?? '';
  return `${first}•••${email.slice(at)}`;
}
