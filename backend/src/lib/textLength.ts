/**
 * A string whose length limits count UTF-16 code units: what zod 3's
 * `.min()` and `.max()` counted, what the app counts (Dart's
 * `String.length`, `flutter_app/lib/widgets/utf16_length_limit.dart`), and
 * what app 1.4.0 was built against. zod 4 counts code points instead, past
 * the limit — 18 emoji would pass a 35 limit as 18, not 36 (review of
 * 2026-12-07, I2). Every limit on a text a person writes goes through here.
 */
import { z } from 'zod';

export function text({ min, max }: { min?: number; max: number }) {
  return z.string().check((ctx) => {
    const units = ctx.value.length;
    if (min !== undefined && units < min) {
      ctx.issues.push({ code: 'too_small', origin: 'string', minimum: min, inclusive: true, input: ctx.value, message: `String must contain at least ${min} character(s)` });
    } else if (units > max) {
      ctx.issues.push({ code: 'too_big', origin: 'string', maximum: max, inclusive: true, input: ctx.value, message: `String must contain at most ${max} character(s)` });
    }
  });
}
