import 'dart:math' as math;

/// The statistics behind the links and the weekday sentence (chantier 5,
/// lot 3; spec « Les liens »): an exact test on the two-by-two table a
/// sentence states, the correction for the number of tests, and the size of
/// the effect. Pure, no state.

/// log(n!) — summed once up to what a year of days needs, then extended.
final List<double> _logFactorials = [0];
double _logFactorial(int n) {
  while (_logFactorials.length <= n) {
    _logFactorials.add(_logFactorials.last + math.log(_logFactorials.length));
  }
  return _logFactorials[n];
}

/// Fisher's exact test, two-sided, on the table [[a, b], [c, d]]: the sum of
/// the probabilities, at fixed margins, of every table no more likely than
/// the one observed (a relative tolerance of 1e-7 keeps the ties). A table
/// with an empty margin says nothing: 1.
double fisherTwoSided(int a, int b, int c, int d) {
  final r1 = a + b, r2 = c + d, c1 = a + c, c2 = b + d;
  if (r1 == 0 || r2 == 0 || c1 == 0 || c2 == 0) return 1;
  final n = r1 + r2;
  final fixed = _logFactorial(r1) + _logFactorial(r2) + _logFactorial(c1) + _logFactorial(c2) - _logFactorial(n);
  double logP(int x) => fixed - _logFactorial(x) - _logFactorial(r1 - x) - _logFactorial(c1 - x) - _logFactorial(r2 - c1 + x);
  final observed = logP(a);
  var p = 0.0;
  for (var x = math.max(0, c1 - r2); x <= math.min(r1, c1); x++) {
    final lp = logP(x);
    if (lp <= observed + 1e-7) p += math.exp(lp);
  }
  return math.min(1, p);
}

/// Benjamini-Hochberg at [q]: the indices of [p] whose tests are kept — every
/// p up to the largest one under its rank's threshold (rank / m × q).
Set<int> benjaminiHochberg(List<double> p, {double q = 0.05}) {
  final order = [for (var i = 0; i < p.length; i++) i]..sort((x, y) => p[x].compareTo(p[y]));
  var last = -1;
  for (var k = 0; k < order.length; k++) {
    // A relative tolerance: a p on its threshold stays kept whatever the rounding.
    if (p[order[k]] <= (k + 1) / p.length * q * (1 + 1e-9)) last = k;
  }
  return {for (var k = 0; k <= last; k++) order[k]};
}

/// The phi coefficient of [[a, b], [c, d]]: the effect's size and direction,
/// the same whichever way the table is read; 0 with an empty margin.
double phi(int a, int b, int c, int d) {
  final m = (a + b).toDouble() * (c + d) * (a + c) * (b + d);
  if (m == 0) return 0;
  return (a * d - b * c) / math.sqrt(m);
}
