import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/zoom.dart';
import 'package:dian_dian/widgets/zoom_stage.dart';

// Chantier 7, task 7: the zoom's controller (7a) and its stage (7b).

final today = DateTime(2026, 11, 24, 10);

void main() {
  setUp(ZoomController.debugForget);

  group('the controller, alone (7a)', () {
    ZoomController make(ZoomPeriod initial, List<ZoomChange> changes, {String page = 'p'}) =>
        ZoomController(initial, pageId: page, now: () => today)..onChanged = changes.add;

    test('the selector from the year opens today\'s month at once, one change, the shell wide', () {
      final changes = <ZoomChange>[];
      final c = make(ZoomPeriod.year(2026), changes);
      addTearDown(c.dispose);
      expect(c.wideness.value, 0);
      c.zoomTo(ZoomLevel.month);
      expect(c.period, ZoomPeriod.month(2026, 11));
      expect(changes.map((x) => (x.from, x.to, x.cause)), [(ZoomPeriod.year(2026), ZoomPeriod.month(2026, 11), ZoomCause.selector)]);
      expect(c.wideness.value, 1);
      c.zoomTo(ZoomLevel.month);
      expect(changes, hasLength(1), reason: 'the same level: nothing');
      expect(c.busy, isFalse);
      expect(c.tapsBlocked, isFalse);
    });

    test('a letter opens its month; the selector reopens the last month opened in that year; another page has its own', () {
      final changes = <ZoomChange>[];
      final c = make(ZoomPeriod.year(2026), changes);
      addTearDown(c.dispose);
      c.zoomTo(ZoomLevel.month, cause: ZoomCause.letter, month: 2);
      expect([c.period, changes.last.cause], [ZoomPeriod.month(2026, 2), ZoomCause.letter]);
      c.zoomTo(ZoomLevel.year);
      expect(c.wideness.value, 0);
      c.zoomTo(ZoomLevel.month);
      expect(c.period, ZoomPeriod.month(2026, 2));
      c.shift(1);
      c.zoomTo(ZoomLevel.year);
      c.zoomTo(ZoomLevel.month);
      expect(c.period, ZoomPeriod.month(2026, 3), reason: 'a month turned to counts as opened');
      final other = make(ZoomPeriod.year(2026), [], page: 'q');
      addTearDown(other.dispose);
      other.zoomTo(ZoomLevel.month);
      expect(other.period, ZoomPeriod.month(2026, 11));
    });

    test('the year 2024 opens November 2024', () {
      final c = make(ZoomPeriod.year(2024), []);
      addTearDown(c.dispose);
      c.zoomTo(ZoomLevel.month);
      expect(c.period, ZoomPeriod.month(2024, 11));
    });

    test('the week: today\'s from today\'s month, else the one of the 1st, carrying the month it came from', () {
      final changes = <ZoomChange>[];
      final c = make(ZoomPeriod.year(2026), changes);
      addTearDown(c.dispose);
      c.zoomTo(ZoomLevel.week);
      expect(c.period, ZoomPeriod.week(DateTime.utc(2026, 11, 23)));
      expect(changes.map((x) => x.to), [ZoomPeriod.week(DateTime.utc(2026, 11, 23))], reason: 'two levels, one change');
      final d = make(ZoomPeriod.month(2026, 12), []);
      addTearDown(d.dispose);
      d.zoomTo(ZoomLevel.week);
      expect([d.period.monday, d.period.year, d.period.month], [DateTime.utc(2026, 11, 30), 2026, 12]);
      d.zoomTo(ZoomLevel.month);
      expect(d.period, ZoomPeriod.month(2026, 12), reason: 'back to the month it came from');
    });

    test('from January 2027: the week, then the month, is January 2027 again', () {
      final c = make(ZoomPeriod.month(2027, 1), []);
      addTearDown(c.dispose);
      c.zoomTo(ZoomLevel.week);
      expect(c.period.monday, DateTime.utc(2026, 12, 28));
      c.zoomTo(ZoomLevel.month);
      expect(c.period, ZoomPeriod.month(2027, 1));
      c.zoomTo(ZoomLevel.year);
      expect(c.period, ZoomPeriod.year(2027));
    });

    test('the arrows and Aujourd\'hui turn the page at once, the way it went', () {
      final changes = <ZoomChange>[];
      final c = make(ZoomPeriod.month(2026, 11), changes);
      addTearDown(c.dispose);
      c.shift(1);
      expect([c.period, changes.last.cause, c.arrowDirection], [ZoomPeriod.month(2026, 12), ZoomCause.arrows, 1]);
      c.goTo(ZoomPeriod.month(2025, 3));
      expect([c.period, changes.last.cause, c.arrowDirection], [ZoomPeriod.month(2025, 3), ZoomCause.today, -1]);
      c.goTo(ZoomPeriod.month(2025, 3));
      expect(changes, hasLength(2), reason: 'already there: nothing');
      c.shift(-1);
      expect([c.period, c.arrowDirection], [ZoomPeriod.month(2025, 2), -1]);
      expect(c.wideness.value, 1);
    });
  });
}
