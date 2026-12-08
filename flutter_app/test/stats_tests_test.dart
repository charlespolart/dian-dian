import 'package:dian_dian/data/stats_tests.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('fisherTwoSided', () {
    test('the textbook table [[1, 9], [11, 3]] gives 0.0027594', () {
      expect(fisherTwoSided(1, 9, 11, 3), closeTo(0.0027594, 1e-6));
    });
    test('the research\'s example, 13 of 19 against 4 of 17, passes at 0.01', () {
      expect(fisherTwoSided(13, 6, 4, 13), closeTo(0.0096461, 1e-6));
    });
    test('a table without any difference gives 1', () {
      expect(fisherTwoSided(5, 5, 5, 5), closeTo(1.0, 1e-9));
    });
    test('a table with an empty margin gives 1', () {
      expect(fisherTwoSided(0, 0, 4, 6), 1.0);
      expect(fisherTwoSided(3, 0, 4, 0), 1.0);
    });
    test('the table read the other way gives the same p (the sentence\'s direction does not matter)', () {
      expect(fisherTwoSided(13, 4, 6, 13), closeTo(fisherTwoSided(13, 6, 4, 13), 1e-12));
    });
    test('large tables stay finite (a year of days)', () {
      final p = fisherTwoSided(150, 30, 40, 145);
      expect(p, greaterThan(0));
      expect(p, lessThan(1e-20));
    });
  });

  group('benjaminiHochberg', () {
    test('rejects up to the largest p under its rank\'s threshold', () {
      expect(benjaminiHochberg([0.01, 0.02, 0.03, 0.04, 0.2]), {0, 1, 2, 3});
    });
    test('works whatever the order', () {
      expect(benjaminiHochberg([0.01, 0.04, 0.03, 0.005]), {0, 1, 2, 3});
    });
    test('step-up, not step-down: a p over its own threshold is kept when a larger rank passes', () {
      expect(benjaminiHochberg([0.01, 0.03, 0.035, 0.04]), {0, 1, 2, 3}, reason: '0.03 > 0.025, but 0.04 ≤ 0.05');
    });
    test('a p exactly on its threshold is kept, whatever the rounding', () {
      expect(benjaminiHochberg([0.1 * 3, 0.9], q: 0.6), {0}, reason: '0.30000000000000004 against 1 / 2 × 0.6');
    });
    test('a p of 0.04 among two fails (0.04 > 0.025)', () {
      expect(benjaminiHochberg([0.04, 0.5]), <int>{});
    });
    test('nothing to test, nothing rejected', () {
      expect(benjaminiHochberg(const []), <int>{});
    });
    test('a 0.03 alone passes, the same 0.03 among twenty uniform others does not', () {
      expect(benjaminiHochberg([0.03]), {0});
      expect(benjaminiHochberg([0.03, for (var i = 1; i < 20; i++) 0.05 + i * 0.045]), <int>{});
    });
  });

  group('phi', () {
    test('the research\'s example gives 0.449', () {
      expect(phi(13, 6, 4, 13), closeTo(0.449, 0.001));
    });
    test('an empty margin gives 0', () {
      expect(phi(0, 0, 4, 6), 0);
    });
    test('the sign says the direction', () {
      expect(phi(4, 13, 13, 6), lessThan(0));
    });
  });
}
