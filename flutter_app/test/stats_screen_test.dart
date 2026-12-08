import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/network_gate.dart';
import 'package:dian_dian/models/cell_model.dart';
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

import 'fake_rc_sdk.dart';
import 'helpers.dart';

// Chantier 5, lot 2, task 6a: the Stats page — its order, free or Premium,
// its event, and it closes itself.

/// Providers around a starter screen whose « open » button opens the Stats
/// page of tracker p0 (every day, five levels L1…L5) on 20 March 2026.
class StatsHarness {
  late final Widget widget;
  late final PagesProvider pages;
  late final CellsProvider cells;
  late final PremiumProvider premium;
  late final LanguageProvider lang;

  StatsHarness({Map<String, dynamic> page = const {}, List<(DateTime, String)> days = const [], List<Map<String, dynamic>> morePages = const []}) {
    pages = PagesProvider()..applyBootstrap([{...pageJson('p0', title: 'Énergie', createdAt: '2025-01-01T09:00:00Z'), 'cadence': 'daily', 'scale': true, ...page}, ...morePages]);
    final legends = LegendsProvider()
      ..applyBootstrap({
        'p0': [for (var i = 0; i < 5; i++) {...legendJson('l$i', 'p0', '#A${i + 1}', i, label: 'L${i + 1}'), 'inScale': true}],
      });
    cells = CellsProvider(audio: AudioService.silent());
    final byYear = <int, List<CellModel>>{};
    for (final (d, color) in days) {
      (byYear[d.year] ??= []).add(CellModel(pageId: 'p0', year: d.year, month: d.month, day: d.day, color: color, updatedAt: ''));
    }
    cells.applyCopy({'p0': {for (final e in byYear.entries) e.key: YearCells.fromList('p0', e.key, e.value)}});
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
              onPressed: () => StatsScreen.open(context, pageId: 'p0', year: 2026, now: () => DateTime(2026, 3, 20, 12)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
  }
}

Iterable<(DateTime, String)> run(DateTime from, int n, String color) sync* {
  for (var i = 0; i < n; i++) {
    yield (DateTime(from.year, from.month, from.day + i), color);
  }
}

void main() {
  late List<String> events;
  setUp(() {
    SharedPreferences.setMockInitialValues({'app_language': 'fr'});
    NetworkGate.deviceOffline = () async => true;
    events = [];
    StatsScreen.track = (e) async => events.add(e);
    PaywallDialog.track = (e) async => events.add(e);
  });
  tearDown(() {
    StatsScreen.track = StatsScreen.defaultTrack;
    PaywallDialog.track = PaywallDialog.defaultTrack;
  });

  Future<StatsHarness> open(WidgetTester tester, StatsHarness h, {bool premium = false}) async {
    tester.view.physicalSize = const Size(390, 3000) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => h.lang.setLang(Language.fr));
    if (premium) await tester.runAsync(() => h.premium.applyServerPremium(true));
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return h;
  }

  double top(WidgetTester tester, String card) => tester.getTopLeft(find.byKey(Key('stats.card.$card'))).dy;

  final history = [...run(DateTime(2026, 1, 1), 10, '#A4'), ...run(DateTime(2026, 3, 1), 10, '#A2')];

  testWidgets('Premium: under the title its badge, then the cards in the stories\' order; stats.opened.premium', (tester) async {
    await open(tester, StatsHarness(days: history), premium: true);
    expect(events, ['stats.opened.premium']);
    expect(find.text('Énergie'), findsOneWidget);
    expect(find.text('Tracker perso · phrases avec ses libellés'), findsOneWidget);
    final order = ['figures', 'monthLevel', 'trend', 'monthByMonth', 'weekday', 'sinceLast', 'monthVsLast', 'lastYear'];
    for (var i = 1; i < order.length; i++) {
      expect(top(tester, order[i]), greaterThan(top(tester, order[i - 1])), reason: '${order[i]} after ${order[i - 1]}');
    }
    expect(find.text('Mars : L2 · sur 10 jours'), findsOneWidget);
    expect(find.text('De janvier à mars : de L4 à L2'), findsOneWidget);
    expect(find.byKey(const Key('stats.premiumList')), findsNothing);
  });

  testWidgets('a Premium card under its threshold says where it stands', (tester) async {
    await open(tester, StatsHarness(days: [...run(DateTime(2026, 3, 1), 4, '#A2')]), premium: true);
    expect(find.descendant(of: find.byKey(const Key('stats.card.monthLevel')), matching: find.text('4 / 7 jours')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('stats.card.trend')), matching: find.text('0 / 2 mois')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('stats.card.monthVsLast')), matching: find.text('4 / 7 jours')), findsOneWidget);
  });

  testWidgets('free: the free cards, what Premium adds named with its progress, never a Premium value; the button opens the stats wall', (tester) async {
    await open(tester, StatsHarness(days: [...run(DateTime(2026, 3, 1), 10, '#A2')]));
    expect(events, ['stats.opened.free']);
    for (final c in ['figures', 'sinceLast', 'monthVsLast', 'lastYear']) {
      expect(find.byKey(Key('stats.card.$c')), findsOneWidget, reason: c);
    }
    for (final c in ['monthLevel', 'trend', 'monthByMonth', 'weekday']) {
      expect(find.byKey(Key('stats.card.$c')), findsNothing, reason: c);
    }
    expect(find.text('Mars : L2 · sur 10 jours'), findsNothing);
    expect(find.text('Avec Premium, sur vos propres données :'), findsOneWidget);
    expect(find.text('· Niveau du mois'), findsOneWidget);
    expect(find.text('· Tendance — 1 / 2 mois'), findsOneWidget);
    expect(find.text('· Mois par mois'), findsOneWidget);
    await tester.tap(find.byKey(const Key('stats.seeAll')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PaywallDialog), findsOneWidget);
    expect(tester.widget<PaywallDialog>(find.byType(PaywallDialog)).wall, Wall.stats);
    expect(events, ['stats.opened.free', 'paywall.stats']);
  });

  testWidgets('a purchase from the page shows every card at once', (tester) async {
    final h = await open(tester, StatsHarness(days: history));
    expect(find.byKey(const Key('stats.card.monthLevel')), findsNothing);
    await tester.runAsync(() => h.premium.applyServerPremium(true));
    await tester.pump();
    expect(find.byKey(const Key('stats.card.monthLevel')), findsOneWidget);
    expect(find.byKey(const Key('stats.premiumList')), findsNothing);
  });

  testWidgets('it closes itself when its tracker goes', (tester) async {
    final h = await open(tester, StatsHarness(days: history), premium: true);
    expect(find.byType(StatsScreen), findsOneWidget);
    h.pages.applyBootstrap([pageJson('p1')]);
    await tester.pumpAndSettle();
    expect(find.byType(StatsScreen), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('… when its tracker gets locked (Premium ends with four trackers), even under a window', (tester) async {
    final others = [
      for (var i = 1; i <= 3; i++) {...pageJson('p$i', position: i, createdAt: '2024-01-0${i}T09:00:00Z', recentCells: 20, lastCellAt: '2026-03-19')},
    ];
    final h = await open(tester, StatsHarness(days: history, morePages: others), premium: true);
    showDialog<void>(context: tester.element(find.byKey(const Key('stats.card.figures'))), builder: (_) => const Text('a window'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => h.premium.applyServerPremium(false));
    await tester.pumpAndSettle();
    expect(find.byType(StatsScreen), findsNothing);
    expect(find.text('a window'), findsOneWidget, reason: 'only the page leaves');
  });
}
