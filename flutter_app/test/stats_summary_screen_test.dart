import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/network_gate.dart';
import 'package:dian_dian/data/stats_cards.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/models/year_cells.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/screens/stats_screen.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/purchase_service.dart';
import 'package:dian_dian/widgets/paywall_dialog.dart';
import 'package:dian_dian/screens/stats_summary_screen.dart';
import 'package:dian_dian/widgets/top_bar.dart';
import 'package:dian_dian/widgets/dotted_background.dart';

import 'fake_rc_sdk.dart';
import 'helpers.dart';

// « Mes stats » (Charles, 2026-12-10), in place of the global stats: each
// tracker, one sentence of its own Stats page, a tap opens that page.

Iterable<(DateTime, String)> run(DateTime from, int n, String color) sync* {
  for (var i = 0; i < n; i++) {
    yield (DateTime(from.year, from.month, from.day + i), color);
  }
}

const long = 'Un nom de tracker bien trop long pour tenir sur une seule ligne du sommaire';

class SummaryHarness {
  late final Widget widget;
  late final PremiumProvider premium;
  late final LanguageProvider lang;
  (PageModel, GridHighlight)? opened;

  /// Énergie (five levels, every day) holds [days]; Lecture, first in the
  /// list, holds none; [more] trackers follow, created later.
  SummaryHarness({List<(DateTime, String)> days = const [], int more = 0, String energy = 'Énergie', Map<String, dynamic> energyPage = const {}}) {
    final pages = PagesProvider(audio: AudioService.silent())
      ..applyBootstrap([
        {...pageJson('p0', title: energy, position: 1, createdAt: '2025-01-01T09:00:00Z'), 'cadence': 'daily', 'scale': true, ...energyPage},
        {...pageJson('p1', title: 'Lecture', position: 0, createdAt: '2025-01-02T09:00:00Z'), 'cadence': 'daily', 'scale': true},
        for (var i = 0; i < more; i++) {...pageJson('m$i', title: 'Plus $i', position: 2 + i, createdAt: '2025-02-0${i + 1}T09:00:00Z'), 'cadence': 'daily', 'scale': true},
      ]);
    final legends = LegendsProvider()
      ..applyBootstrap({
        'p0': [for (var i = 0; i < 5; i++) {...legendJson('l$i', 'p0', '#A${i + 1}', i, label: 'L${i + 1}'), 'inScale': true}],
      });
    final cells = CellsProvider(audio: AudioService.silent())
      ..applyCopy({
        'p0': {
          for (final y in {for (final (d, _) in days) d.year})
            y: YearCells.fromList('p0', y, [for (final (d, c) in days) if (d.year == y) CellModel(pageId: 'p0', year: y, month: d.month, day: d.day, color: c, updatedAt: '')]),
        },
      });
    premium = PremiumProvider(purchases: PurchaseService.custom(sdk: FakeSdk(), apiKeyAvailable: true), verify: (_) async => const {}, retryEvery: null);
    lang = LanguageProvider();
    widget = MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: lang),
        ChangeNotifierProvider.value(value: pages),
        ChangeNotifierProvider.value(value: cells),
        ChangeNotifierProvider.value(value: legends),
        ChangeNotifierProvider.value(value: premium),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => StatsSummaryScreen.open(context, year: 2026, now: () => DateTime(2026, 3, 20, 12), onOpenTracker: (page, h) => opened = (page, h)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
  }
}

void main() {
  late List<String> events;
  setUp(() {
    SharedPreferences.setMockInitialValues({'app_language': 'fr'});
    NetworkGate.deviceOffline = () async => true;
    events = [];
    StatsScreen.track = (e) async => events.add(e);
    StatsSummaryScreen.track = (e) async => events.add(e);
    PaywallDialog.track = (e) async => events.add(e);
  });

  final history = [...run(DateTime(2026, 1, 1), 10, '#A4'), ...run(DateTime(2026, 3, 1), 10, '#A2')];

  Future<SummaryHarness> open(WidgetTester tester, SummaryHarness h, {bool premium = false, double width = 390}) async {
    tester.view.physicalSize = Size(width, 900) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => h.lang.setLang(Language.fr));
    if (premium) await tester.runAsync(() => h.premium.applyServerPremium(true));
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return h;
  }

  Finder row(String id) => find.byKey(Key('statsSummary.row.$id'));

  testWidgets('free: every tracker in the list\'s order, its figures — the first card of its page —, an empty one says so; « Voir toutes mes stats » opens the global_stats wall', (tester) async {
    await open(tester, SummaryHarness(days: history));
    expect(find.text('Mes stats'), findsOneWidget);
    expect(tester.getTopLeft(row('p1')).dy, lessThan(tester.getTopLeft(row('p0')).dy), reason: 'Lecture comes first in the list');
    expect(find.descendant(of: row('p0'), matching: find.text('20 jours notés · série 0 · record 10 · 5 % de l\'année')), findsOneWidget);
    expect(find.descendant(of: row('p1'), matching: find.text('Rien de noté pour l\'instant')), findsOneWidget);
    await tester.tap(find.byKey(const Key('statsSummary.seeAll')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<PaywallDialog>(find.byType(PaywallDialog)).wall, Wall.globalStats);
    expect(events, ['stats_summary.opened.free', 'paywall.global_stats']);
  });

  testWidgets('each card shows the tracker\'s last seven days in their colours, today last; an empty day, an empty dot', (tester) async {
    await open(tester, SummaryHarness(days: [(DateTime(2026, 3, 13), '#AA0000'), (DateTime(2026, 3, 14), '#aa0000'), (DateTime(2026, 3, 20), '#00BB00')]));
    final dots = tester.widget<WeekDots>(find.descendant(of: row('p0'), matching: find.byType(WeekDots)));
    expect(dots.colors, [const Color(0xFFAA0000), null, null, null, null, null, const Color(0xFF00BB00)], reason: 'the 14th to the 20th; the 13th is out');
    expect(dots.letters, ['S', 'D', 'L', 'M', 'M', 'J', 'V'], reason: 'Saturday 14 to Friday 20 March 2026');
    expect(dots.endsToday, isTrue);
    expect(find.descendant(of: row('p0'), matching: find.byKey(const Key('statsSummary.today'))), findsOneWidget, reason: 'today ringed, as in the grid');
    expect(tester.widget<WeekDots>(find.descendant(of: row('p1'), matching: find.byType(WeekDots))).colors, List.filled(7, null));
  });

  testWidgets('a past year: its last seven days, 25 to 31 December, none of them today', (tester) async {
    final h = SummaryHarness(days: [(DateTime(2025, 12, 31), '#00BB00')]);
    tester.view.physicalSize = const Size(390, 900) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => h.lang.setLang(Language.fr));
    await tester.pumpWidget(h.widget);
    final context = tester.element(find.text('open'));
    unawaited(StatsSummaryScreen.open(context, year: 2025, now: () => DateTime(2026, 3, 20, 12), onOpenTracker: (_, _) {}));
    await tester.pumpAndSettle();
    final dots = tester.widget<WeekDots>(find.descendant(of: row('p0'), matching: find.byType(WeekDots)));
    expect(dots.colors.last, const Color(0xFF00BB00));
    expect(dots.letters, ['J', 'V', 'S', 'D', 'L', 'M', 'M'], reason: 'Thursday 25 to Wednesday 31 December 2025');
    expect(dots.endsToday, isFalse);
    expect(find.byKey(const Key('statsSummary.today')), findsNothing);
  });

  testWidgets('Premium: the first Premium card ready that speaks; no « Voir toutes mes stats »', (tester) async {
    await open(tester, SummaryHarness(days: history), premium: true);
    expect(find.descendant(of: row('p0'), matching: find.text('Mars : L2 · sur 10 jours')), findsOneWidget);
    expect(find.byKey(const Key('statsSummary.seeAll')), findsNothing);
    expect(events, ['stats_summary.opened.premium']);
  });

  testWidgets('a tracker tapped opens its Stats page; back, the summary is still there', (tester) async {
    await open(tester, SummaryHarness(days: history), premium: true);
    // 2.0.0: the app's back, as on every screen — not Material's bar (device test).
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(BackChevron), findsOneWidget);
    expect(find.descendant(of: find.byType(StatsSummaryScreen), matching: find.byType(DottedBackground)), findsOneWidget, reason: 'the dotted paper, as every screen');
    await tester.tap(row('p0'));
    await tester.pumpAndSettle();
    expect(tester.widget<StatsScreen>(find.byType(StatsScreen)).pageId, 'p0');
    await tester.tap(find.byType(BackChevron).last);
    await tester.pumpAndSettle();
    expect(find.byType(StatsScreen), findsNothing);
    expect(row('p0'), findsOneWidget);
  });

  testWidgets('« Voir ces jours dans la grille › » from a page opened here: the summary closes, the tracker opens with those days', (tester) async {
    final h = await open(tester, SummaryHarness(days: history), premium: true);
    await tester.tap(row('p0'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('stats.seeDays.monthLevel')));
    await tester.tap(find.byKey(const Key('stats.seeDays.monthLevel')));
    await tester.pumpAndSettle();
    expect(find.byType(StatsScreen), findsNothing);
    expect(row('p0'), findsNothing, reason: 'the summary closed');
    expect(h.opened?.$1.id, 'p0');
    expect(h.opened?.$2.days, hasLength(10));
  });

  // Every five weeks or so, the gap of 2025-11-29 apart (review, 2026-12-10).
  final episodes = [
    for (final s in [DateTime(2025, 6, 26), DateTime(2025, 7, 24), DateTime(2025, 8, 22), DateTime(2025, 9, 21), DateTime(2025, 11, 29), DateTime(2025, 12, 26), DateTime(2026, 1, 23), DateTime(2026, 2, 20)]) ...run(s, 5, '#A1'),
  ];
  const onlyWhen = {'cadence': 'occasional', 'estimate': true};
  /// A card's words, the week's initials left out.
  String rowText(WidgetTester tester, String id) {
    final initials = find.descendant(of: find.descendant(of: row(id), matching: find.byType(WeekDots)), matching: find.byType(Text)).evaluate().map((e) => e.widget).toSet();
    return tester.widgetList<Text>(find.descendant(of: row(id), matching: find.byType(Text))).where((t) => !initials.contains(t)).map((t) => t.data).join(' | ');
  }

  testWidgets('the estimate says what it is — its card\'s title — and keeps its mention, as on the page', (tester) async {
    await open(tester, SummaryHarness(days: episodes, energyPage: onlyWhen), premium: true);
    expect(rowText(tester, 'p0'), 'Énergie | Prochaine fois, probablement · Entre le 19 mars et le 22 mars | Calculé à partir de vos cases. Ni avis médical, ni méthode de contraception.');
  });

  testWidgets('« Le compter » on a page opened from here: back, the row follows', (tester) async {
    await open(tester, SummaryHarness(days: episodes, energyPage: onlyWhen), premium: true);
    await tester.tap(row('p0'));
    await tester.pumpAndSettle();
    final count = find.byKey(const Key('stats.count.2025-11-29'));
    await tester.ensureVisible(count);
    await tester.pumpAndSettle();
    await tester.tap(count);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackChevron).last);
    await tester.pumpAndSettle();
    expect(rowText(tester, 'p0'), isNot(contains('Entre le 19 mars')));
    expect(rowText(tester, 'p0'), contains('irrégulier'));
  });

  testWidgets('free, beyond three trackers: a locked one shows its lock and no sentence, and opens its wall', (tester) async {
    await open(tester, SummaryHarness(days: history, more: 2));
    expect(find.descendant(of: row('m1'), matching: find.byIcon(Icons.lock_outline)), findsOneWidget);
    expect(find.descendant(of: row('m1'), matching: find.text('Rien de noté pour l\'instant')), findsNothing);
    expect(find.descendant(of: row('m0'), matching: find.byIcon(Icons.lock_outline)), findsNothing);
    await tester.tap(row('m1'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<PaywallDialog>(find.byType(PaywallDialog)).wall, Wall.lockedTracker);
    expect(find.byType(StatsScreen), findsNothing);
  });

  testWidgets('a long name ends in « … » on one line, from its start (the old screen cut its start)', (tester) async {
    await open(tester, SummaryHarness(days: history, energy: long), width: 320);
    final name = tester.widget<Text>(find.text(long));
    expect(name.maxLines, 1);
    expect(name.overflow, TextOverflow.ellipsis);
    expect(tester.getTopLeft(find.text(long)).dx, tester.getTopLeft(find.descendant(of: row('p0'), matching: find.textContaining('jours notés'))).dx);
  });

  testWidgets('for a screen reader, a tracker is one button: its name and its sentence', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, SummaryHarness(days: history));
    expect(tester.getSemantics(row('p1')), matchesSemantics(label: 'Lecture\nRien de noté pour l\'instant', isButton: true, hasTapAction: true));
    handle.dispose();
  });
}
