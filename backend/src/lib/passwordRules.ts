/**
 * What a new password lacks (chantier 9, lot 2, case 75), after the CNIL's
 * recommendation of 2022 (deliberation 2022-100, its second case): 8 to 128
 * characters, counted in code points, and three kinds among upper case,
 * lower case, digits and the rest (Chinese characters count as "the rest"),
 * and not one of the common ones (§37).
 * A password of today keeps working whatever it is (case 78): this rule only
 * applies to one set or changed.
 */
import { commonPasswords } from './commonPasswords.js';

export type PasswordProblem = 'length' | 'kinds' | 'common';

export function passwordProblems(password: string): PasswordProblem[] {
  const chars = [...password];
  const problems: PasswordProblem[] = [];
  if (chars.length < 8 || chars.length > 128) problems.push('length');
  const kinds = [/\p{Lu}/u, /\p{Ll}/u, /\p{Nd}/u].filter((kind) => chars.some((c) => kind.test(c))).length
    + (chars.some((c) => !/[\p{Lu}\p{Ll}\p{Nd}]/u.test(c)) ? 1 : 0);
  if (kinds < 3) problems.push('kinds');
  if (problems.length === 0 && commonPasswords.has(password.toLowerCase())) problems.push('common');
  return problems;
}

/** The rule in a sentence, for app 1.4.0, which shows the server's text as it is. */
export const passwordRuleSentence =
  'Choose a password of at least 8 characters with three of these: uppercase letters, lowercase letters, digits, other characters.';
