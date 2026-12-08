import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/data/zoom.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/theme/motion.dart';

// Chantier 7, task 1: the zoom's rules and words (spec
// 2026-11-25-tracker-zoom-design.md).

void main() {
  test('periods: a week is its Monday, its year and month are its Thursday\'s', () {
    final w = ZoomPeriod.week(DateTime.utc(2027, 1, 1));
    expect([w.monday, w.year, w.month], [DateTime.utc(2026, 12, 28), 2026, 12]);
    expect(ZoomPeriod.week(DateTime.utc(2026, 12, 31)).shifted(1), ZoomPeriod.week(DateTime.utc(2027, 1, 4)));
    expect(ZoomPeriod.week(DateTime.utc(2027, 1, 4)).year, 2027);
    expect(ZoomPeriod.month(2026, 12).shifted(1), ZoomPeriod.month(2027, 1));
    expect(ZoomPeriod.month(2027, 1).shifted(-1), ZoomPeriod.month(2026, 12));
    expect(ZoomPeriod.year(2026).shifted(-1), ZoomPeriod.year(2025));
    expect(ZoomPeriod.month(2027, 2).days.length, 28);
    expect(ZoomPeriod.month(2028, 2).days.length, 29);
    expect(ZoomPeriod.week(DateTime.utc(2026, 11, 30)).days.last, DateTime.utc(2026, 12, 6));
    expect(ZoomPeriod.year(2026).days, isEmpty);
  });

  test('a week opened from a month keeps that month; turned, it takes its Thursday\'s; equal by its Monday', () {
    final fromJanuary = ZoomPeriod.week(DateTime.utc(2026, 12, 28), year: 2027, month: 1);
    expect([fromJanuary.year, fromJanuary.month], [2027, 1]);
    expect(fromJanuary, ZoomPeriod.week(DateTime.utc(2026, 12, 30)));
    final next = fromJanuary.shifted(1);
    expect([next.monday, next.year, next.month], [DateTime.utc(2027, 1, 4), 2027, 1]);
    final back = fromJanuary.shifted(-1);
    expect([back.year, back.month], [2026, 12]);
  });

  test('a period\'s start, its days, what it holds, and the way from one to another', () {
    expect(ZoomPeriod.year(2026).start, DateTime.utc(2026, 1, 1));
    expect(ZoomPeriod.month(2026, 11).start, DateTime.utc(2026, 11, 1));
    expect(ZoomPeriod.week(DateTime.utc(2026, 11, 25)).start, DateTime.utc(2026, 11, 23));
    expect(ZoomPeriod.month(2026, 11).contains(DateTime.utc(2026, 11, 30)), isTrue);
    expect(ZoomPeriod.month(2026, 11).contains(DateTime.utc(2026, 12, 1)), isFalse);
    expect(ZoomPeriod.week(DateTime.utc(2026, 11, 30)).contains(DateTime.utc(2026, 12, 6)), isTrue);
    expect(ZoomPeriod.year(2026).contains(DateTime.utc(2026, 12, 31)), isTrue);
    expect(pageDirection(ZoomPeriod.month(2026, 11), ZoomPeriod.month(2025, 3)), -1);
    expect(pageDirection(ZoomPeriod.year(2026), ZoomPeriod.year(2027)), 1);
    expect(pageDirection(ZoomPeriod.month(2026, 11), ZoomPeriod.month(2026, 11)), 0);
    expect(ZoomLevel.values.map((l) => l.depth), [0, 1, 2]);
    expect(mondayOf(DateTime.utc(2026, 11, 29)), DateTime.utc(2026, 11, 23));
    expect(dayOf(2026, 3, 29), DateTime.utc(2026, 3, 29));
  });

  test('the week the selector opens: today\'s in today\'s month, else the one of the 1st', () {
    final today = DateTime.utc(2026, 11, 24);
    expect(defaultWeek(2026, 11, today), DateTime.utc(2026, 11, 23));
    expect(defaultWeek(2026, 12, today), DateTime.utc(2026, 11, 30));
    expect(defaultWeek(2024, 11, today), DateTime.utc(2024, 10, 28));
    expect(todayPeriod(ZoomLevel.week, today), ZoomPeriod.week(DateTime.utc(2026, 11, 23)));
    expect(todayPeriod(ZoomLevel.month, today), ZoomPeriod.month(2026, 11));
    expect(todayPeriod(ZoomLevel.year, DateTime(2026, 11, 24, 23, 59)), ZoomPeriod.year(2026));
  });

  test('the pinch: nothing inside 5 %, done when the spread doubles or halves, never beyond', () {
    expect(pinchDirection(1.04), isNull);
    expect(pinchDirection(1 / 1.04), isNull);
    expect([pinchDirection(1.06), pinchDirection(0.9)], [1, -1]);
    expect(pinchProgress(1.05), 0);
    expect(pinchProgress(1.0), 0);
    expect(pinchProgress(2), closeTo(1, 1e-9));
    expect(pinchProgress(0.5), closeTo(1, 1e-9));
    expect(pinchProgress(3), 1);
    expect(pinchProgress(1.6), closeTo(0.6537, 1e-3));
    expect(pinchProgress(1.2), closeTo(0.2072, 1e-3));
  });

  test('a page turns past 30 % of the width, or past 30 px with momentum the same way', () {
    expect(pageTurns(offset: -121, width: 400, velocity: 0), isTrue);
    expect(pageTurns(offset: -119, width: 400, velocity: 0), isFalse);
    expect(pageTurns(offset: 31, width: 400, velocity: 0.36), isTrue);
    expect(pageTurns(offset: 31, width: 400, velocity: -0.5), isFalse);
    expect(pageTurns(offset: 29, width: 400, velocity: 2), isFalse);
    expect(pageTurns(offset: -31, width: 400, velocity: -0.36), isTrue);
  });

  test('the bar finishes folding past half its travel, or past 15 % of it with momentum', () {
    expect(foldCommits(moved: 0.5, velocity: 0), isTrue);
    expect(foldCommits(moved: 0.2, velocity: 0.4), isTrue);
    expect(foldCommits(moved: 0.2, velocity: 0.3), isFalse);
    expect(foldCommits(moved: 0.1, velocity: 3), isFalse);
  });

  test('the path\'s easings: smoothstep and positions ahead of the fades', () {
    expect([smoothstep(0, 0.5, -1), smoothstep(0, 0.5, 0.25), smoothstep(0, 0.5, 2)], [0, 0.5, 1]);
    expect(along(0.5), 0.75);
    expect([along(0), along(1)], [0, 1]);
  });

  test('the period in words, in the four languages', () {
    final periods = [
      ZoomPeriod.year(2026),
      ZoomPeriod.month(2026, 11),
      ZoomPeriod.week(DateTime.utc(2026, 11, 23)),
      ZoomPeriod.week(DateTime.utc(2026, 11, 30)),
      ZoomPeriod.week(DateTime.utc(2026, 12, 28)),
    ];
    for (final (lang, labels) in [
      (Language.fr, ['2026', 'NOVEMBRE 2026', '23 – 29 NOV. 2026', '30 NOV. – 6 DÉC. 2026', '28 DÉC. 2026 – 3 JANV. 2027']),
      (Language.en, ['2026', 'NOVEMBER 2026', '23 – 29 NOV 2026', '30 NOV – 6 DEC 2026', '28 DEC 2026 – 3 JAN 2027']),
      (Language.zhCN, ['2026', '2026年11月', '2026年11月23日–29日', '2026年11月30日–12月6日', '2026年12月28日–2027年1月3日']),
      (Language.zhTW, ['2026', '2026年11月', '2026年11月23日–29日', '2026年11月30日–12月6日', '2026年12月28日–2027年1月3日']),
    ]) {
      expect([for (final p in periods) periodLabel(lang, p)], labels, reason: '$lang');
    }
    expect(weekOfLabel(Language.fr, DateTime.utc(2026, 11, 23)), '23 nov.');
    expect(weekOfLabel(Language.en, DateTime.utc(2026, 11, 23)), '23 Nov');
    expect(weekOfLabel(Language.zhCN, DateTime.utc(2026, 11, 23)), '11月23日');
    expect([monthName(Language.fr, 11), monthShort(Language.fr, 12), weekdayShort(Language.fr, 1), weekdayLetter(Language.fr, 4)],
        ['novembre', 'déc.', 'lun.', 'J']);
    expect([weekdayShort(Language.en, 7), weekdayLetter(Language.en, 2), weekdayShort(Language.zhTW, 7)], ['Sun', 'T', '週日']);
  });

  test('the period in the bar: up to three lines, the label cut at its seams (amendment 12)', () {
    final periods = [
      ZoomPeriod.year(2026),
      ZoomPeriod.month(2026, 11),
      ZoomPeriod.week(DateTime.utc(2026, 11, 23)),
      ZoomPeriod.week(DateTime.utc(2026, 11, 30)),
      ZoomPeriod.week(DateTime.utc(2026, 12, 28)),
    ];
    expect([for (final p in periods) periodLines(Language.fr, p)], [
      ['2026'],
      ['NOVEMBRE', '2026'],
      ['23 – 29', 'NOV.', '2026'],
      ['30 NOV.', '– 6 DÉC.', '2026'],
      ['28 DÉC. 2026', '– 3 JANV. 2027'],
    ]);
    expect([for (final p in periods) periodLines(Language.zhCN, p)], [
      ['2026'],
      ['2026年', '11月'],
      ['2026年', '11月', '23日–29日'],
      ['2026年', '11月30日', '–12月6日'],
      ['2026年12月28日', '–2027年1月3日'],
    ]);
    for (final lang in Language.values) {
      for (final p in periods) {
        final lines = periodLines(lang, p);
        expect(lines.length, lessThanOrEqualTo(3));
        final zh = lang == Language.zhCN || lang == Language.zhTW;
        expect(lines.join(zh ? '' : ' '), periodLabel(lang, p), reason: '$lang $p: the same words');
      }
    }
  });

  test('every zoom word in the four languages, French colons unbreakable, no 您', () {
    final keys = [
      for (final k in LanguageProvider.keysOf(Language.fr))
        if (k.startsWith('zoom.') || k.startsWith('date.monthShort.') || k.startsWith('date.weekdayShort.') || k.startsWith('date.weekdayLetter.')) k
    ];
    expect(keys, hasLength(22 + 12 + 7 + 7));
    for (final lang in Language.values) {
      for (final k in keys) {
        expect(LanguageProvider.textOf(lang, k), isNotNull, reason: '$lang $k');
        expect(LanguageProvider.textOf(lang, k), isNot(contains('您')), reason: '$lang $k');
      }
    }
    for (final k in keys) {
      expect(LanguageProvider.textOf(Language.fr, k), isNot(contains(' :')), reason: k);
    }
    expect(LanguageProvider.textOf(Language.fr, 'zoom.hint.into'), 'Écartez encore : {target}');
    expect(LanguageProvider.textOf(Language.fr, 'zoom.hint.backMonthRelease'), 'Lâchez : retour au mois');
  });

  test('the usage names the tips will read, and the zoom\'s durations', () {
    expect([Usage.zoomPinch, Usage.zoomSelector, Usage.zoomLetter, Usage.pageSwipe, Usage.pageArrows, Usage.sidebarSwipe, Usage.sidebarChevron, Usage.viewZoomed],
        ['zoom.pinch', 'zoom.selector', 'zoom.letter', 'page.swipe', 'page.arrows', 'sidebar.swipe', 'sidebar.chevron', 'view.zoomed']);
    expect([AppMotion.zoomPath, AppMotion.zoomStep, AppMotion.zoomRelease(1), AppMotion.zoomRelease(0), AppMotion.pageSettle(0.5), AppMotion.pageBack, AppMotion.hintLinger], [
      const Duration(milliseconds: 440),
      const Duration(milliseconds: 320),
      const Duration(milliseconds: 400),
      const Duration(milliseconds: 120),
      const Duration(milliseconds: 230),
      const Duration(milliseconds: 200),
      const Duration(milliseconds: 1300),
    ]);
  });
}
