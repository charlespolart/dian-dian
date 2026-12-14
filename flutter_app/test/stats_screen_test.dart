import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/change_sink.dart';
import 'package:dian_dian/data/network_gate.dart';
import 'package:dian_dian/data/stats_cards.dart';
import 'package:dian_dian/widgets/stats_card.dart';
import 'package:dian_dian/widgets/stats_parts.dart';
import 'package:dian_dian/data/stats_phrases.dart';
import 'package:dian_dian/models/legend_model.dart';
import 'package:dian_dian/data/stats.dart';
import 'package:dian_dian/data/tracker_catalogue.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/models/year_cells.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/screens/stats_screen.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/purchase_service.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/legend_editor_dialog.dart';
import 'package:dian_dian/widgets/paywall_dialog.dart';
import 'package:dian_dian/widgets/tracker_settings_sheet.dart';
import 'package:dian_dian/widgets/press_scale.dart';
import 'package:dian_dian/widgets/top_bar.dart';
import 'package:dian_dian/widgets/dotted_background.dart';

import 'fake_rc_sdk.dart';
import 'helpers.dart';
import 'stats_test.dart' as engine;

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

  /// What the page handed back when it closed (« Voir ces jours »).
  GridHighlight? highlight;

  StatsHarness({
    Map<String, dynamic> page = const {},
    List<(DateTime, String)> days = const [],
    List<Map<String, dynamic>> morePages = const [],
    List<Map<String, dynamic>>? legendRows,
    Map<String, List<(DateTime, String)>> otherDays = const {},
    Map<String, List<Map<String, dynamic>>> moreLegends = const {},
    ChangeSink? sink,
    FakeSdk? sdk,
    DateTime? now,
  }) {
    pages = PagesProvider(sink: sink)..applyBootstrap([{...pageJson('p0', title: 'Énergie', createdAt: '2025-01-01T09:00:00Z'), 'cadence': 'daily', 'scale': true, ...page}, ...morePages]);
    final legends = LegendsProvider()
      ..applyBootstrap({
        'p0': legendRows ?? [for (var i = 0; i < 5; i++) {...legendJson('l$i', 'p0', '#A${i + 1}', i, label: 'L${i + 1}'), 'inScale': true}],
        ...moreLegends,
      });
    cells = CellsProvider(audio: AudioService.silent());
    Map<int, YearCells> yearsOf(String id, List<(DateTime, String)> days) {
      final byYear = <int, List<CellModel>>{};
      for (final (d, color) in days) {
        (byYear[d.year] ??= []).add(CellModel(pageId: id, year: d.year, month: d.month, day: d.day, color: color, updatedAt: ''));
      }
      return {for (final e in byYear.entries) e.key: YearCells.fromList(id, e.key, e.value)};
    }
    cells.applyCopy({'p0': yearsOf('p0', days), for (final e in otherDays.entries) e.key: yearsOf(e.key, e.value)});
    premium = PremiumProvider(purchases: PurchaseService.custom(sdk: sdk ?? FakeSdk(), apiKeyAvailable: true), verify: (_) async => const {}, retryEvery: null);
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
              onPressed: () async => highlight = await StatsScreen.open(context, pageId: 'p0', year: 2026, now: () => now ?? DateTime(2026, 3, 20, 12)),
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
    StatsScreen.trialLookup = (_) async => null;
    PaywallDialog.track = (e) async => events.add(e);
  });
  tearDown(() {
    StatsScreen.track = StatsScreen.defaultTrack;
    StatsScreen.trialLookup = PaywallDialog.trialOffered;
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
    expect(find.text('Stats · Énergie'), findsOneWidget);
    expect(find.text('Tracker perso · phrases avec ses libellés'), findsOneWidget);
    final order = ['figures', 'monthLevel', 'sentences', 'monthByMonth', 'weekday', 'sinceLast', 'monthVsLast'];
    for (var i = 1; i < order.length; i++) {
      expect(top(tester, order[i]), greaterThan(top(tester, order[i - 1])), reason: '${order[i]} after ${order[i - 1]}');
    }
    expect(find.text('MARS, EN MOYENNE'), findsOneWidget, reason: 'the hero');
    expect(find.text('Énergie, depuis janvier\u00A0: plutôt L4, puis plutôt L2.'), findsOneWidget);
    expect(find.text('Janvier\u00A0: 10 jours notés. Mars\u00A0: 10.'), findsOneWidget);
    expect(find.byKey(const Key('stats.premiumList')), findsNothing);
    expect(find.byKey(const Key('stats.card.lastYear')), findsNothing, reason: 'gone (Charles, 2026-12-14)');
    expect(find.textContaining('an dernier'), findsNothing);
  });

  testWidgets('a Premium card under its threshold says where it stands', (tester) async {
    await open(tester, StatsHarness(days: [...run(DateTime(2026, 3, 1), 4, '#A2')]), premium: true);
    expect(find.descendant(of: find.byKey(const Key('stats.card.monthLevel')), matching: find.text('4 / 7 jours')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('stats.card.trend')), matching: find.text('0 / 2 mois récents')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('stats.card.monthVsLast')), matching: find.text('4 / 7 jours')), findsOneWidget);
  });

  testWidgets('free: the free cards, what Premium adds named with its progress, never a Premium value; the button opens the stats wall', (tester) async {
    await open(tester, StatsHarness(days: [...run(DateTime(2026, 3, 1), 10, '#A2')]));
    expect(events, ['stats.opened.free']);
    for (final c in ['figures', 'sinceLast', 'monthVsLast']) {
      expect(find.byKey(Key('stats.card.$c')), findsOneWidget, reason: c);
    }
    for (final c in ['monthLevel', 'trend', 'monthByMonth', 'weekday', 'lastYear']) {
      expect(find.byKey(Key('stats.card.$c')), findsNothing, reason: c);
    }
    expect(find.text('Mars\u00A0: L2 · sur 10 jours'), findsNothing);
    // As the mockups draw it: a lock per stat, its title, a muted line.
    final list = find.byKey(const Key('stats.premiumList'));
    expect(find.descendant(of: list, matching: find.text('AVEC PREMIUM, SUR VOS PROPRES JOURS')), findsOneWidget);
    expect(find.descendant(of: list, matching: find.byType(StatsLockItem)), findsWidgets);
    expect(find.descendant(of: list, matching: find.text('Niveau du mois')), findsOneWidget);
    expect(find.descendant(of: list, matching: find.text('Tendance')), findsOneWidget);
    expect(find.descendant(of: list, matching: find.text('1 / 2 mois récents')), findsOneWidget);
    expect(find.descendant(of: list, matching: find.textContaining('depuis le ')), findsWidgets, reason: 'on one\'s own days, since when');
    await tester.tap(find.byKey(const Key('stats.seeAll')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PaywallDialog), findsOneWidget);
    expect(tester.widget<PaywallDialog>(find.byType(PaywallDialog)).wall, Wall.stats);
    expect(events, ['stats.opened.free', 'paywall.stats']);
  });

  // Charles, 2026-12-11 (« pk moi j'ai pas les 3 blocs en haut ? »): the
  // figures are the validated mockup's tiles — a big number, its words under
  // it — not a card with one line.
  Finder inFigures(Finder f) => find.descendant(of: find.byKey(const Key('stats.card.figures')), matching: f);

  testWidgets('every day: the figures are three tiles — days noted, in a row (and the record when it is longer), share of the year', (tester) async {
    await open(tester, StatsHarness(days: [...run(DateTime(2026, 1, 1), 12, '#A4'), ...run(DateTime(2026, 3, 11), 10, '#A2')]));
    expect(inFigures(find.text('EN CHIFFRES')), findsNothing, reason: 'tiles, no card title');
    final tiles = [('22', 'jours notés'), ('10', "d'affilée"), ('6\u00A0%', "de l'année")];
    for (final (n, words) in tiles) {
      expect(inFigures(find.text(n)), findsOneWidget, reason: n);
      expect(inFigures(find.text(words)), findsOneWidget, reason: words);
      expect(tester.getTopLeft(inFigures(find.text(words))).dy, greaterThan(tester.getTopLeft(inFigures(find.text(n))).dy), reason: '$words under $n');
    }
    expect(inFigures(find.text('record\u00A0: 12')), findsOneWidget, reason: 'the best streak, under the streak');
    final lefts = [for (final (n, _) in tiles) tester.getCenter(inFigures(find.text(n))).dx];
    expect(lefts, orderedEquals([...lefts]..sort()), reason: 'side by side, in the mockup\'s order');
    expect(tester.getSemantics(inFigures(find.text('22'))).label, contains('22'));
    expect(inFigures(find.text('Voir ces jours dans la grille ›')), findsOneWidget, reason: 'the link stays, under the tiles');
  });

  testWidgets('every day: no record line when the current streak is the record', (tester) async {
    await open(tester, StatsHarness(days: [...run(DateTime(2026, 3, 11), 10, '#A2')]));
    expect(inFigures(find.textContaining('record')), findsNothing);
  });

  testWidgets('only when: two tiles — how many, and the days since the last', (tester) async {
    await open(tester, StatsHarness(page: {'cadence': 'occasional', 'scale': false}, days: [(DateTime(2026, 3, 2), '#A1'), (DateTime(2026, 3, 9), '#A2'), (DateTime(2026, 3, 17), '#A1')]));
    expect(inFigures(find.text('3')), findsOneWidget);
    expect(inFigures(find.text('jours')), findsOneWidget);
    expect(inFigures(find.text('3\u00A0j')), findsOneWidget);
    expect(inFigures(find.text('depuis le dernier')), findsOneWidget);
  });

  testWidgets('a purchase from the page shows every card at once', (tester) async {
    final h = await open(tester, StatsHarness(days: history));
    expect(find.byKey(const Key('stats.card.monthLevel')), findsNothing);
    await tester.runAsync(() => h.premium.applyServerPremium(true));
    await tester.pump();
    expect(find.byKey(const Key('stats.card.monthLevel')), findsOneWidget);
    expect(find.byKey(const Key('stats.premiumList')), findsNothing);
  });

  testWidgets('its back is the app\'s « < », not Material\'s bar (2.0.0, device test)', (tester) async {
    await open(tester, StatsHarness(days: history), premium: true);
    expect(find.byType(AppBar), findsNothing);
    expect(find.descendant(of: find.byType(StatsScreen), matching: find.byType(DottedBackground)), findsOneWidget, reason: 'the dotted paper, as every screen');
    await tester.tap(find.byType(BackChevron));
    await tester.pumpAndSettle();
    expect(find.byType(StatsScreen), findsNothing);
    expect(find.text('open'), findsOneWidget);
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

  // Task 8: the questions at the top.

  testWidgets('never asked: « Pour des stats justes » at the top with the creation\'s two answers and « Plus tard »; an answer sets the filling, then the order follows on the same card', (tester) async {
    final h = await open(tester, StatsHarness(page: {'cadence': null, 'scale': null, 'reminder': 'evening'}, days: history), premium: true);
    final form = find.byKey(const Key('stats.form'));
    expect(form, findsOneWidget);
    expect(tester.getTopLeft(form).dy, lessThan(top(tester, 'figures')));
    expect(find.descendant(of: form, matching: find.text('POUR DES STATS JUSTES')), findsOneWidget);
    expect(find.descendant(of: form, matching: find.text('Comment coloriez-vous Énergie\u00A0?')), findsOneWidget);
    expect(find.descendant(of: form, matching: find.text('Plus tard')), findsOneWidget);
    await tester.tap(find.descendant(of: form, matching: find.text('Seulement quand ça arrive')));
    await tester.pumpAndSettle();
    final p = h.pages.pages.single;
    expect([p.cadence, p.reminder, p.fillConfirmedAt != null], [Cadence.occasional, Reminder.none, true]);
    expect(events, contains('stats.form_answered'));
    expect(find.descendant(of: form, matching: find.text('L1, L2\u00A0: ces couleurs vont…')), findsOneWidget);
    await tester.tap(find.descendant(of: form, matching: find.text('Des sortes différentes')));
    await tester.pumpAndSettle();
    expect(h.pages.pages.single.scale, isFalse);
    expect(events, contains('tracker.order_answered.kinds'));
    expect(form, findsNothing);
  });

  testWidgets('« Tous les jours » keeps the reminder', (tester) async {
    final h = await open(tester, StatsHarness(page: {'cadence': null, 'reminder': 'evening'}, days: history));
    await tester.tap(find.text('Tous les jours'));
    await tester.pumpAndSettle();
    expect([h.pages.pages.single.cadence, h.pages.pages.single.reminder], [Cadence.daily, Reminder.evening]);
  });

  testWidgets('the order: « Du plus au moins » on a tracker with days opens its legend to check the order', (tester) async {
    await open(tester, StatsHarness(page: {'scale': null}, days: history), premium: true);
    await tester.tap(find.descendant(of: find.byKey(const Key('stats.form')), matching: find.text('Du plus au moins')));
    await tester.pumpAndSettle();
    expect(events, contains('tracker.order_answered.scale'));
    expect(tester.widget<LegendEditorDialog>(find.byType(LegendEditorDialog)).verifyOrder, isTrue);
  });

  testWidgets('one colour: no order to ask', (tester) async {
    await open(tester, StatsHarness(page: {'scale': null}, legendRows: [{...legendJson('l0', 'p0', '#A1', 0, label: 'Prise'), 'inScale': true}], days: [...run(DateTime(2026, 3, 1), 3, '#A1')]));
    expect(find.byKey(const Key('stats.form')), findsNothing);
  });

  testWidgets('« Plus tard »: kept on the phone for the tracker', (tester) async {
    await open(tester, StatsHarness(page: {'cadence': null}, days: history));
    // A finger's target (Apple: 44 pt), not the height of its words.
    expect(tester.getSize(find.ancestor(of: find.text('Plus tard'), matching: find.byType(PressScale)).first).height, greaterThanOrEqualTo(44));
    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stats.form')), findsNothing);
    final prefs = await tester.runAsync(SharedPreferences.getInstance);
    expect(prefs!.getString('stats_later_p0'), '2026-03-20');
  });

  for (final (days, shown) in [(6, false), (7, true)]) {
    testWidgets('« Plus tard » $days days ago: ${shown ? 'back' : 'still away'}', (tester) async {
      SharedPreferences.setMockInitialValues({'app_language': 'fr', 'stats_later_p0': DateTime(2026, 3, 20 - days).toIso8601String().substring(0, 10)});
      await open(tester, StatsHarness(page: {'cadence': null}, days: history));
      expect(find.byKey(const Key('stats.form')), shown ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('the order has its own « Plus tard »', (tester) async {
    SharedPreferences.setMockInitialValues({'app_language': 'fr', 'stats_later_p0': '2026-03-19'});
    await open(tester, StatsHarness(page: {'scale': null}, days: history));
    expect(find.byKey(const Key('stats.form')), findsOneWidget, reason: 'the filling\'s later is not the order\'s');
    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    final prefs = await tester.runAsync(SharedPreferences.getInstance);
    expect(prefs!.getString('stats_later_order_p0'), '2026-03-20');
    expect(find.byKey(const Key('stats.form')), findsNothing);
  });

  testWidgets('hidden while the phone cannot write (before its full copy)', (tester) async {
    await open(tester, StatsHarness(page: {'cadence': null}, days: history, sink: RecordingSink()..canWrite = false));
    expect(find.byKey(const Key('stats.form')), findsNothing);
  });

  StatsHarness netHarness() => StatsHarness(
        page: {'reminder': 'evening'},
        days: [...run(DateTime(2026, 3, 1), 3, '#A2')],
        morePages: [pageJson('p1', title: 'Humeur', position: 1)],
        otherDays: {'p1': [...run(DateTime(2026, 3, 4), 9, '#B1')]},
      );

  testWidgets('the order said « Plus tard »: the safety net in its place (final review)', (tester) async {
    await open(tester, StatsHarness(
      page: {'reminder': 'evening', 'scale': null},
      days: [...run(DateTime(2026, 3, 1), 3, '#A2')],
      morePages: [pageJson('p1', title: 'Humeur', position: 1)],
      otherDays: {'p1': [...run(DateTime(2026, 3, 4), 9, '#B1')]},
    ));
    expect(find.byKey(const Key('stats.form')), findsOneWidget, reason: 'the order first');
    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stats.form')), findsNothing);
    expect(find.byKey(const Key('stats.net')), findsOneWidget);
  });

  testWidgets('the safety net: « Une question, une fois », its sentence, its two answers, no « Plus tard »', (tester) async {
    await open(tester, netHarness());
    final net = find.byKey(const Key('stats.net'));
    expect(net, findsOneWidget);
    expect(tester.getTopLeft(net).dy, lessThan(top(tester, 'figures')));
    for (final text in [
      'UNE QUESTION, UNE FOIS',
      'Énergie reste vide certains jours où vous coloriez Humeur (9 jours en 3 semaines). Une case vide sur Énergie, ça veut dire…',
      'Pas encore noté',
      'Je remplirai plus tard\u00A0: ces jours ne comptent pas',
      'Rien ce jour-là',
      'Les stats comptent les fois',
      'Modifiable à tout moment dans les réglages du tracker.',
    ]) {
      expect(find.descendant(of: net, matching: find.text(text)), findsOneWidget, reason: text);
    }
    expect(find.text('Plus tard'), findsNothing);
  });

  testWidgets('… « Pas encore noté » changes nothing but confirms; the settings do not open', (tester) async {
    final h = await open(tester, netHarness());
    await tester.tap(find.text('Pas encore noté'));
    await tester.pumpAndSettle();
    final p = h.pages.pages.first;
    expect([p.cadence, p.reminder, p.fillConfirmedAt != null], [Cadence.daily, Reminder.evening, true]);
    expect(events, contains('stats.safety_net.daily'));
    expect(find.byKey(const Key('stats.net')), findsNothing);
    expect(find.byType(TrackerSettingsSheet), findsNothing);
  });

  testWidgets('… « Rien ce jour-là » makes it only when, its reminder No, and opens the settings with both rows in highlight', (tester) async {
    final h = await open(tester, netHarness());
    await tester.tap(find.text('Rien ce jour-là'));
    await tester.pumpAndSettle();
    final p = h.pages.pages.first;
    expect([p.cadence, p.reminder, p.fillConfirmedAt != null], [Cadence.occasional, Reminder.none, true]);
    expect(events, contains('stats.safety_net.occasional'));
    final sheet = tester.widget<TrackerSettingsSheet>(find.byType(TrackerSettingsSheet));
    expect([sheet.pageId, sheet.highlight, sheet.reminderBefore], ['p0', true, Reminder.evening]);
  });

  testWidgets('« Le compter » that makes the rhythm ready: its example goes, its days can be seen (final review, M8)', (tester) async {
    final starts = [DateTime(2026, 1, 1), DateTime(2026, 1, 8), DateTime(2026, 1, 15), DateTime(2026, 3, 1)];
    await open(tester, StatsHarness(page: {'cadence': 'occasional'}, days: [for (final s in starts) (s, '#A1')]), premium: true);
    expect(find.byKey(const Key('stats.example.rhythm')), findsOneWidget, reason: 'two gaps kept: under its threshold');
    expect(find.byKey(const Key('stats.seeDays.rhythm')), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('stats.count.2026-03-01')));
    await tester.tap(find.byKey(const Key('stats.count.2026-03-01')));
    await tester.pump();
    expect(find.byKey(const Key('stats.example.rhythm')), findsNothing);
    expect(find.byKey(const Key('stats.seeDays.rhythm')), findsOneWidget);
  });

  testWidgets('a scale whose colours are all apart: « Voir toutes mes stats » opens the wall (final review, I3)', (tester) async {
    await open(tester, StatsHarness(
      legendRows: [for (var i = 0; i < 3; i++) {...legendJson('l$i', 'p0', '#C$i', i, label: 'C$i'), 'inScale': false}],
      days: [...run(DateTime(2026, 3, 1), 9, '#C0')],
    ));
    await tester.ensureVisible(find.byKey(const Key('stats.seeAll')));
    await tester.tap(find.byKey(const Key('stats.seeAll')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PaywallDialog), findsOneWidget);
    expect(find.text('Niveau du mois'), findsNothing, reason: 'no level to average');
  });

  // Task 7: « Voir ces jours dans la grille › ».

  testWidgets('« Voir ces jours dans la grille › » under each ready sentence, never under a chart: the page closes, handing its days back', (tester) async {
    final h = await open(tester, StatsHarness(days: history), premium: true);
    for (final id in ['figures', 'monthLevel', 'sinceLast', 'monthVsLast']) {
      expect(find.descendant(of: find.byKey(Key('stats.card.$id')), matching: find.byKey(Key('stats.seeDays.$id'))), findsOneWidget, reason: id);
    }
    expect(find.descendant(of: find.byKey(const Key('stats.card.sentences')), matching: find.byKey(const Key('stats.seeDays.sentences.trend'))), findsOneWidget, reason: 'the trend, an entry');
    for (final id in ['monthByMonth', 'weekday']) {
      expect(find.byKey(Key('stats.seeDays.$id')), findsNothing, reason: '$id: a chart');
    }
    expect(find.descendant(of: find.byKey(const Key('stats.seeDays.figures')), matching: find.text('Voir ces jours dans la grille ›')), findsOneWidget);
    // A finger's target (Apple: 44 pt), not the height of its words (review).
    for (final key in ['figures', 'monthLevel', 'sentences.trend']) {
      expect(tester.getSize(find.byKey(Key('stats.seeDays.$key'))).height, greaterThanOrEqualTo(44), reason: key);
    }
    await tester.tap(find.byKey(const Key('stats.seeDays.monthLevel')));
    await tester.pumpAndSettle();
    expect(find.byType(StatsScreen), findsNothing);
    expect(h.highlight!.days, {for (var i = 0; i < 10; i++) DateTime.utc(2026, 3, 1 + i)});
    expect(h.highlight!.title, 'Niveau du mois');
  });

  testWidgets('… not under a card still on its way, nor on its example; free cards have it too', (tester) async {
    await open(tester, StatsHarness(days: [...run(DateTime(2026, 3, 1), 4, '#A2')]), premium: true);
    expect(find.byKey(const Key('stats.seeDays.monthLevel')), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('stats.example.monthLevel')), matching: find.text('Voir ces jours dans la grille ›')), findsNothing);
    expect(find.byKey(const Key('stats.seeDays.figures')), findsOneWidget);
  });

  testWidgets('… on the free page too, under the free cards', (tester) async {
    await open(tester, StatsHarness(days: history));
    expect(find.byKey(const Key('stats.seeDays.figures')), findsOneWidget);
    expect(find.byKey(const Key('stats.seeDays.monthVsLast')), findsOneWidget);
  });

  // Task 6b: the cards' contents, the examples, the rhythm's actions.

  testWidgets('a Premium card not ready yet: its progress, then the same card on example days marked « Exemple »; a ready card has none', (tester) async {
    await open(tester, StatsHarness(days: [...run(DateTime(2026, 3, 1), 4, '#A2')]), premium: true);
    final example = find.byKey(const Key('stats.example.monthLevel'));
    expect(example, findsOneWidget);
    expect(find.descendant(of: example, matching: find.text('EXEMPLE')), findsOneWidget);
    expect(find.descendant(of: example, matching: find.textContaining('Juin\u00A0:')), findsOneWidget, reason: 'the example\'s fictive June, in a sentence as the mockup');
    expect(find.descendant(of: example, matching: find.byType(StatsHero)), findsNothing, reason: 'never bigger than its card');
    expect(find.byKey(const Key('stats.example.monthByMonth')), findsNothing, reason: 'no threshold, no example');
    expect(find.byKey(const Key('stats.example.sinceLast')), findsNothing, reason: 'a free card');
    expect(find.byKey(const Key('stats.progress.monthVsLast')), findsOneWidget);
    expect(find.byKey(const Key('stats.example.monthVsLast')), findsNothing, reason: 'a free card under its threshold: no example');
  });

  testWidgets('… none once ready', (tester) async {
    await open(tester, StatsHarness(days: history), premium: true);
    expect(find.byKey(const Key('stats.example.monthLevel')), findsNothing);
    expect(find.byKey(const Key('stats.example.trend')), findsNothing);
  });

  testWidgets('free: no example on the page; the wall opened from it shows this tracker\'s Premium cards on example days', (tester) async {
    await open(tester, StatsHarness(days: [...run(DateTime(2026, 3, 1), 4, '#A2')]));
    expect(find.textContaining('EXEMPLE'), findsNothing);
    await tester.tap(find.byKey(const Key('stats.seeAll')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final strip = find.byKey(const Key('paywall.examples'));
    expect(strip, findsOneWidget);
    expect(find.descendant(of: strip, matching: find.byKey(const Key('stats.example.monthLevel'))), findsOneWidget);
    expect(find.descendant(of: strip, matching: find.textContaining('L')), findsWidgets, reason: 'its own labels');
    expect(find.descendant(of: strip, matching: find.byKey(const Key('stats.shares'))), findsNothing, reason: 'sentences only');
    expect([for (final w in tester.widget<PaywallDialog>(find.byType(PaywallDialog)).examples!) w.key],
        [const Key('stats.example.links'), const Key('stats.example.monthLevel'), const Key('stats.example.trend')],
        reason: 'a link\'s example first (lot 3), then its Premium cards that speak in sentences; a chart card says nothing there');
  });

  testWidgets('kinds, every day (Émotions): the wall still has examples — each colour\'s count, each colour\'s rhythm', (tester) async {
    await open(tester, StatsHarness(page: {'scale': false}, days: [...run(DateTime(2026, 3, 1), 4, '#A2')]));
    await tester.tap(find.byKey(const Key('stats.seeAll')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect([for (final w in tester.widget<PaywallDialog>(find.byType(PaywallDialog)).examples!) w.key],
        [const Key('stats.example.links'), const Key('stats.example.hero'), const Key('stats.example.counts'), const Key('stats.example.colours')]);
    // Each colour's rhythm, small enough to read once fitted to the strip: its first two colours.
    final colours = tester.widget<PaywallDialog>(find.byType(PaywallDialog)).examples![3];
    await tester.pumpWidget(MaterialApp(home: Material(child: SingleChildScrollView(child: colours))));
    final lines = find.descendant(of: find.byKey(const Key('stats.example.colours')), matching: find.byType(RichText)).evaluate().where((e) => (e.widget as RichText).text.toPlainText().startsWith('L'));
    expect(lines.length, 2);
  });

  testWidgets('Niveau du mois with its distribution; Mois par mois with its bars and « pas noté »; Jour de la semaine\'s chart', (tester) async {
    await open(tester, StatsHarness(days: history), premium: true);
    expect(find.descendant(of: find.byKey(const Key('stats.card.monthLevel')), matching: find.byType(StatsGauge)), findsOneWidget, reason: 'the hero\'s gauge');
    expect(find.descendant(of: find.byKey(const Key('stats.card.monthByMonth')), matching: find.byKey(const Key('stats.monthBars'))), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('stats.card.monthByMonth')), matching: find.text('pas noté')), findsOneWidget);
    // « pas noté » drawn as the grid's empty dots, outlined: seen on the card in every theme (dark: the fill alone is the card's colour).
    final outlined = find.descendant(
      of: find.byKey(const Key('stats.card.monthByMonth')),
      matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration && (w.decoration! as BoxDecoration).color == AppColors.dotEmpty && (w.decoration! as BoxDecoration).border == Border.all(color: AppColors.dotBorder)),
    );
    final shapes = [for (final e in outlined.evaluate()) ((e.widget as Container).decoration! as BoxDecoration).shape];
    expect(shapes.where((s) => s == BoxShape.circle).length, 1, reason: 'its dot in the key');
    expect(shapes.where((s) => s == BoxShape.rectangle), isNotEmpty, reason: 'the bars\' days not noted');
    expect(find.descendant(of: find.byKey(const Key('stats.card.weekday')), matching: find.byKey(const Key('stats.weekdays'))), findsOneWidget);
    for (final day in ['L', 'J', 'V', 'D']) {
      expect(find.descendant(of: find.byKey(const Key('stats.weekdays')), matching: find.text(day)), findsWidgets, reason: day);
    }
  });

  testWidgets('the mockups\' head: « Stats · Énergie » in the top bar, the year at its right', (tester) async {
    await open(tester, StatsHarness());
    expect(find.descendant(of: find.byType(TopBar), matching: find.text('Stats · Énergie')), findsOneWidget);
    expect(find.descendant(of: find.byType(TopBar), matching: find.text('2026')), findsOneWidget);
  });

  testWidgets('the badge is a pill: solid for a template\'s shape, dashed for one\'s own; only when says so', (tester) async {
    final sleep = ['9 h et +', '8 h', '7 h', '6 h', '5 h et −'];
    await open(
      tester,
      StatsHarness(
        page: {'template': 'sleep', 'templateForm': 'new'},
        legendRows: [for (var i = 0; i < 5; i++) {...legendJson('s$i', 'p0', '#B${i + 1}', i, label: sleep[i]), 'inScale': true, 'templateSlot': i}],
      ),
    );
    expect(find.byKey(const Key('stats.badge.solid')), findsOneWidget);
    expect(find.byKey(const Key('stats.badge.dashed')), findsNothing);
  });

  testWidgets('one\'s own tracker, only when: a dashed pill, « Tracker perso · seulement quand ça arrive »', (tester) async {
    await open(tester, StatsHarness(page: {'cadence': 'occasional'}));
    expect(find.byKey(const Key('stats.badge.dashed')), findsOneWidget);
    expect(find.text('Tracker perso · seulement quand ça arrive'), findsOneWidget);
  });

  testWidgets('in a store trial the badge counts its day: « Modèle Sommeil · essai, jour 4 »', (tester) async {
    final sleep = ['9 h et +', '8 h', '7 h', '6 h', '5 h et −'];
    final sdk = FakeSdk()
      ..premium = true
      ..trialSince = DateTime(2026, 3, 17, 15);
    final h = StatsHarness(
      sdk: sdk,
      page: {'template': 'sleep', 'templateForm': 'new'},
      legendRows: [for (var i = 0; i < 5; i++) {...legendJson('s$i', 'p0', '#B${i + 1}', i, label: sleep[i]), 'inScale': true, 'templateSlot': i}],
    );
    await tester.runAsync(() => h.premium.onAccount('u1', serverKnows: true));
    await open(tester, h);
    expect(find.text('Modèle Sommeil · essai, jour 4'), findsOneWidget);
  });

  testWidgets('Depuis la dernière fois is a table: each colour\'s dot, label, how long ago at the right; a colour never used left out', (tester) async {
    await open(tester, StatsHarness(days: [...run(DateTime(2026, 3, 15), 3, '#A2'), ...run(DateTime(2026, 3, 19), 1, '#A4')]));
    final card = find.byKey(const Key('stats.card.sinceLast'));
    expect(find.descendant(of: card, matching: find.byType(StatsRow)), findsNWidgets(2));
    expect(find.descendant(of: card, matching: find.text('L2')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('il y a 3 jours')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('il y a 1 jour')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('L1')), findsNothing, reason: 'never used');
  });

  testWidgets('only when, at a level: since the last time in one sentence, its date and its level', (tester) async {
    await open(tester, StatsHarness(page: {'cadence': 'occasional', 'createdAt': '2026-01-01T09:00:00Z'}, days: [...run(DateTime(2026, 1, 10), 1, '#A3'), ...run(DateTime(2026, 1, 30), 1, '#A1'), ...run(DateTime(2026, 2, 20), 1, '#A3'), ...run(DateTime(2026, 3, 8), 1, '#A2')]));
    final card = find.byKey(const Key('stats.card.sinceLast'));
    expect(find.descendant(of: card, matching: find.text('Énergie : il y a 12 jours, le 8 mars (L2).')), findsOneWidget);
  });

  testWidgets('Ce mois-ci comparé is the free stat on offer: highlighted, a dot strip per month, then what changed', (tester) async {
    await open(tester, StatsHarness(days: [...run(DateTime(2026, 2, 1), 10, '#A2'), ...run(DateTime(2026, 3, 1), 9, '#A1')]));
    final card = find.byKey(const Key('stats.card.monthVsLast'));
    expect(tester.widget<StatsFrame>(card).highlight, isTrue);
    expect(find.descendant(of: card, matching: find.byType(StatsDotStrip)), findsNWidgets(2));
    expect(find.descendant(of: card, matching: find.text('févr.')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text("Qu'est-ce qui a changé depuis février ?")), findsOneWidget);
  });

  // The accent marks the stat a free person gets; in Premium every stat is
  // theirs, so this one is framed as the others (Charles, 2026-12-11: « une
  // raison de pk ce bloc est entouré plus foncé que les autres ? »).
  testWidgets('Premium: Ce mois-ci comparé framed as the other cards, not highlighted', (tester) async {
    await open(tester, StatsHarness(days: [...run(DateTime(2026, 2, 1), 10, '#A2'), ...run(DateTime(2026, 3, 1), 9, '#A1')]), premium: true);
    final card = find.byKey(const Key('stats.card.monthVsLast'));
    expect(card, findsOneWidget);
    expect(tester.widget<StatsFrame>(card).highlight, isFalse);
  });

  testWidgets('kinds: each month its line and its colours as chips', (tester) async {
    await open(
      tester,
      StatsHarness(page: {'scale': false}, days: [...run(DateTime(2026, 2, 1), 5, '#A1'), ...run(DateTime(2026, 2, 6), 5, '#A2'), ...run(DateTime(2026, 3, 1), 4, '#A1'), ...run(DateTime(2026, 3, 5), 4, '#A3')]),
    );
    final card = find.byKey(const Key('stats.card.monthVsLast'));
    expect(find.descendant(of: card, matching: find.text("Mars (jusqu'au 20) : 8 jours notés.")), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Février : 10 jours notés.')), findsOneWidget);
    final chips = tester.widgetList<StatsChip>(find.descendant(of: card, matching: find.byType(StatsChip))).map((c) => '${c.label} ${c.count}').toList();
    expect(chips, ['L1 4', 'L3 4', 'L1 5', 'L2 5']);
  });

  testWidgets('the first days: the month so far with its dots, and « Bientôt, en gratuit » with when it comes', (tester) async {
    await open(tester, StatsHarness(page: {'createdAt': '2026-03-14T09:00:00Z'}, days: [...run(DateTime(2026, 3, 16), 1, '#A1'), ...run(DateTime(2026, 3, 17), 3, '#A2')]));
    final card = find.byKey(const Key('stats.card.monthVsLast'));
    expect(find.descendant(of: card, matching: find.text('4 jours notés : L1 1 fois, L2 3 fois.')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.byType(StatsDotStrip)), findsOneWidget);
    final soon = find.byKey(const Key('stats.monthSoon'));
    expect(find.descendant(of: soon, matching: find.text('Dès 7 jours en mars, puis 7 en avril.')), findsOneWidget);
    expect(find.descendant(of: soon, matching: find.byKey(const Key('stats.progress.monthVsLast'))), findsOneWidget);
  });

  testWidgets('free, when the store offers a trial: « Avec Premium · 7 jours gratuits sur l\'abonnement » under the button', (tester) async {
    StatsScreen.trialLookup = (_) async => 7;
    await open(tester, StatsHarness(days: history));
    expect(find.text("Avec Premium · 7 jours gratuits sur l'abonnement"), findsOneWidget);
  });

  testWidgets('free, no trial offered: no trial line', (tester) async {
    await open(tester, StatsHarness(days: history));
    expect(find.textContaining('jours gratuits'), findsNothing);
  });

  group('the Premium hero, as the mockups draw it', () {
    Finder inCard(String card, Finder f) => find.descendant(of: find.byKey(Key('stats.card.$card')), matching: f);

    testWidgets('every day · scale: « MARS, EN MOYENNE », its level big, a gauge low to high with a cursor at the average', (tester) async {
      await open(tester, StatsHarness(days: history), premium: true);
      expect(inCard('monthLevel', find.text('MARS, EN MOYENNE')), findsOneWidget);
      expect(inCard('monthLevel', find.byType(StatsHero)), findsOneWidget);
      expect(tester.widget<StatsHero>(inCard('monthLevel', find.byType(StatsHero))).value, 'L2');
      expect(inCard('monthLevel', find.text('sur 10 jours')), findsOneWidget);
      final gauge = tester.widget<StatsGauge>(inCard('monthLevel', find.byType(StatsGauge)));
      expect(gauge.low, 'L5');
      expect(gauge.high, 'L1');
      expect(gauge.position, closeTo(0.75, 0.001), reason: 'L2 of L5…L1');
      final band = find.descendant(of: find.byType(StatsGauge), matching: find.byType(DecoratedBox));
      expect(tester.getSize(band.first).height, greaterThan(4), reason: 'the levels\' colours are drawn, not only the cursor');
    });

    testWidgets('Sommeil: the hours big, « par nuit · sur 10 nuits »', (tester) async {
      final labels = ['9 h et +', '8 h', '7 h', '6 h', '5 h et −'];
      await open(
        tester,
        StatsHarness(
          page: {'template': 'sleep', 'templateForm': 'new'},
          legendRows: [for (var i = 0; i < 5; i++) {...legendJson('s$i', 'p0', '#B${i + 1}', i, label: labels[i]), 'inScale': true, 'templateSlot': i}],
          days: [...run(DateTime(2026, 3, 1), 10, '#B2')],
        ),
        premium: true,
      );
      expect(tester.widget<StatsHero>(inCard('monthLevel', find.byType(StatsHero))).value, '8 h');
      expect(inCard('monthLevel', find.text('par nuit · sur 10 nuits')), findsOneWidget);
    });

    testWidgets('every day · kinds: « MARS », the top colour big, « 6 jours sur 10 notés », the shares', (tester) async {
      await open(tester, StatsHarness(page: {'scale': false}, days: [...run(DateTime(2026, 3, 1), 6, '#A1'), ...run(DateTime(2026, 3, 7), 4, '#A2')]), premium: true);
      expect(inCard('hero', find.text('MARS')), findsOneWidget);
      expect(tester.widget<StatsHero>(inCard('hero', find.byType(StatsHero))).value, 'L1');
      expect(inCard('hero', find.text('6 jours sur 10 notés')), findsOneWidget);
      expect(inCard('hero', find.byKey(const Key('stats.shares'))), findsOneWidget);
      expect(top(tester, 'hero'), lessThan(top(tester, 'counts')), reason: 'first');
    });

    testWidgets('only when, in days, at a level: « MARS », « 10 jours », out of the days so far against last month, the month\'s dots', (tester) async {
      await open(
        tester,
        StatsHarness(
          page: {'cadence': 'occasional', 'createdAt': '2026-01-01T09:00:00Z'},
          days: [for (var i = 0; i < 9; i++) (DateTime(2026, 2, 1 + 3 * i), '#A2'), for (var i = 0; i < 10; i++) (DateTime(2026, 3, 1 + 2 * i), '#A1')],
        ),
        premium: true,
      );
      expect(inCard('hero', find.text('MARS')), findsOneWidget);
      expect(tester.widget<StatsHero>(inCard('hero', find.byType(StatsHero))).value, '10 jours');
      expect(inCard('hero', find.text('sur 20 jours · 9 sur 28 en février')), findsOneWidget);
      expect(tester.widget<StatsDotStrip>(inCard('hero', find.byType(StatsDotStrip))).dots, hasLength(20));
      // A day not noted outlined, as the grid draws it: seen on a dark card too (review).
      final empty = tester.widgetList<StatsDot>(find.descendant(of: find.byType(StatsDotStrip), matching: find.byType(StatsDot))).toList()[1];
      expect(empty.color, isNull, reason: 'the 2nd: not noted');
    });

    testWidgets('only when, in days, kinds: « EN MOYENNE », the days a week since its start', (tester) async {
      await open(
        tester,
        StatsHarness(page: {'cadence': 'occasional', 'scale': false, 'createdAt': '2026-01-01T09:00:00Z'}, days: [for (var i = 0; i < 27; i++) (DateTime(2026, 1, 1 + 3 * i), '#A${1 + i % 2}')]),
        premium: true,
      );
      expect(inCard('hero', find.text('EN MOYENNE')), findsOneWidget);
      expect(tester.widget<StatsHero>(inCard('hero', find.byType(StatsHero))).value, '2,4 jours');
      expect(inCard('hero', find.text('par semaine, depuis le 1er janvier (27 jours sur 79)')), findsOneWidget);
    });

    testWidgets('only when, in times: since the last time big, then its usual gap, how many times and the usual level; no figure tiles', (tester) async {
      await open(
        tester,
        StatsHarness(
          page: {'cadence': 'occasional', 'createdAt': '2026-01-01T09:00:00Z'},
          days: [(DateTime(2026, 1, 10), '#A3'), (DateTime(2026, 1, 30), '#A1'), (DateTime(2026, 2, 20), '#A3'), (DateTime(2026, 3, 8), '#A2')],
        ),
        premium: true,
      );
      expect(inCard('hero', find.text('DEPUIS LA DERNIÈRE FOIS')), findsOneWidget);
      expect(tester.widget<StatsHero>(inCard('hero', find.byType(StatsHero))).value, '12 jours');
      expect(inCard('hero', find.text('le 8 mars, L2')), findsOneWidget);
      expect(inCard('hero', find.text('20 j')), findsOneWidget);
      expect(inCard('hero', find.text('écart habituel')), findsOneWidget);
      expect(inCard('hero', find.text('fois depuis janvier')), findsOneWidget);
      expect(inCard('hero', find.text('intensité habituelle')), findsOneWidget);
      expect(inCard('hero', find.text('Écart habituel : la médiane de vos 3 écarts, de 16 à 21 jours. Intensité : L1 1, L2 1, L3 2.')), findsOneWidget);
      expect(find.byKey(const Key('stats.card.figures')), findsNothing, reason: 'its hero says it');
    });

    testWidgets('every day with a « rien » colour: « MARS », the days with big, « sans « Rien » sur 10 notés · … par semaine »', (tester) async {
      await open(
        tester,
        StatsHarness(
          legendRows: [
            for (var i = 0; i < 3; i++) {...legendJson('l$i', 'p0', '#A${i + 1}', i, label: 'L${i + 1}'), 'inScale': true},
            {...legendJson('l3', 'p0', '#A4', 3, label: 'Rien'), 'inScale': true, 'nothing': true},
          ],
          days: [...run(DateTime(2026, 3, 1), 7, '#A1'), ...run(DateTime(2026, 3, 8), 3, '#A4')],
        ),
        premium: true,
      );
      expect(inCard('howMany', find.text('MARS')), findsOneWidget);
      expect(tester.widget<StatsHero>(inCard('howMany', find.byType(StatsHero))).value, '7 jours');
      expect(tester.widget<StatsHero>(inCard('howMany', find.byType(StatsHero))).side, startsWith('sans «\u00A0Rien\u00A0» sur 10 notés · '));
    });

    testWidgets('Sport\'s words beside its big figure: « de sport par semaine, depuis le … »', (tester) async {
      await open(
        tester,
        StatsHarness(
          page: {'cadence': 'occasional', 'scale': false, 'createdAt': '2026-01-01T09:00:00Z', 'template': 'exercise', 'templateForm': 'new'},
          days: [for (var i = 0; i < 27; i++) (DateTime(2026, 1, 1 + 3 * i), '#A${1 + i % 2}')],
        ),
        premium: true,
      );
      expect(inCard('hero', find.text('de sport par semaine, depuis le 1er janvier (27 jours sur 79)')), findsOneWidget);
    });

    testWidgets('only when, in times, the estimate on but without a window (too irregular): the hero still says since the last time', (tester) async {
      await open(
        tester,
        StatsHarness(
          page: {'cadence': 'occasional', 'createdAt': '2026-01-01T09:00:00Z', 'estimate': true},
          days: [(DateTime(2026, 1, 1), '#A3'), (DateTime(2026, 1, 4), '#A1'), (DateTime(2026, 1, 30), '#A3'), (DateTime(2026, 2, 5), '#A2'), (DateTime(2026, 3, 8), '#A2')],
        ),
        premium: true,
      );
      expect(find.byKey(const Key('stats.card.estimate')), findsOneWidget);
      expect(inCard('hero', find.text('DEPUIS LA DERNIÈRE FOIS')), findsOneWidget);
      expect(tester.widget<StatsHero>(inCard('hero', find.byType(StatsHero))).value, '12 jours');
    });
  });

  group('« Ce que disent vos nuits »: the sentences as entries, each with its counts and its days', () {
    Finder inCard(String card, Finder f) => find.descendant(of: find.byKey(Key('stats.card.$card')), matching: f);
    final sleepLabels = ['9 h et +', '8 h', '7 h', '6 h', '5 h et −'];
    final sleepRows = [for (var i = 0; i < 5; i++) {...legendJson('s$i', 'p0', '#B${i + 1}', i, label: sleepLabels[i]), 'inScale': true, 'templateSlot': i}];

    testWidgets('Sommeil: the trend in hours with each month\'s average and nights, then its short nights with the last one\'s date', (tester) async {
      await open(
        tester,
        StatsHarness(
          page: {'template': 'sleep', 'templateForm': 'new'},
          legendRows: sleepRows,
          days: [...run(DateTime(2026, 2, 1), 20, '#B4'), ...run(DateTime(2026, 2, 24), 3, '#B5'), ...run(DateTime(2026, 3, 1), 15, '#B2')],
        ),
        premium: true,
      );
      expect(inCard('sentences', find.text('CE QUE DISENT VOS NUITS')), findsOneWidget);
      expect(inCard('sentences', find.text('Depuis février, vos nuits ont pris environ 2 h 10.')), findsOneWidget);
      expect(inCard('sentences', find.text('Février : environ 5 h 50 (23 nuits). Mars : environ 8 h (15 nuits).')), findsOneWidget);
      expect(inCard('sentences', find.text('3 nuits de 5 h ou moins, toutes en février.')), findsOneWidget);
      expect(inCard('sentences', find.text('La dernière le 26 févr. Une moyenne les cacherait : les voici à part.')), findsOneWidget);
      expect(inCard('sentences', find.text('Voir ces nuits dans la grille ›')), findsNWidgets(2));
      expect(find.byKey(const Key('stats.card.trend')), findsNothing, reason: 'in the sentences');
      expect(find.byKey(const Key('stats.card.special')), findsNothing, reason: 'in the sentences');
      expect(top(tester, 'monthLevel'), lessThan(top(tester, 'sentences')), reason: 'the hero first');
    });

    testWidgets('a tracker of one\'s own at a level: « CE QUE DIT ÉNERGIE », the trend in its labels with each month\'s days noted', (tester) async {
      await open(tester, StatsHarness(days: [...run(DateTime(2026, 2, 1), 12, '#A4'), ...run(DateTime(2026, 3, 1), 10, '#A2')]), premium: true);
      expect(inCard('sentences', find.text('CE QUE DIT ÉNERGIE')), findsOneWidget);
      expect(inCard('sentences', find.text('Énergie, depuis février : plutôt L4, puis plutôt L2.')), findsOneWidget);
      expect(inCard('sentences', find.text('Février : 12 jours notés. Mars : 10.')), findsOneWidget);
    });

    testWidgets('a « see these days » per entry puts that entry\'s days forward', (tester) async {
      await open(tester, StatsHarness(days: [...run(DateTime(2026, 2, 1), 12, '#A4'), ...run(DateTime(2026, 3, 1), 10, '#A2')]), premium: true);
      expect(find.byKey(const Key('stats.seeDays.sentences.trend')), findsOneWidget);
    });

    testWidgets('every day · kinds: each colour\'s favourite day is an entry (« L1 revient surtout le dimanche. »)', (tester) async {
      // 16 weeks: L1 every Sunday, L2 the other days.
      final weeks = [for (var i = 0; i < 112; i++) if (DateTime(2026, 1, 4 + i) case final day) (day, day.weekday == DateTime.sunday ? '#A1' : '#A2')];
      await open(
        tester,
        StatsHarness(
          page: {'scale': false},
          legendRows: [for (var i = 0; i < 3; i++) legendJson('l$i', 'p0', '#A${i + 1}', i, label: 'L${i + 1}')],
          days: weeks,
        ),
        premium: true,
      );
      expect(inCard('sentences', find.text('L1 revient surtout le dimanche.')), findsOneWidget);
      expect(inCard('sentences', find.byKey(const Key('stats.seeDays.sentences.favourite.l0'))), findsOneWidget);
    });

    testWidgets('every day with a « rien » (from the Sport template): its rhythm « un jour de sport tous les 3 jours » with its range and longest period without', (tester) async {
      await open(
        tester,
        StatsHarness(
          page: {'template': 'exercise', 'templateForm': 'new'},
          legendRows: [
            for (var i = 0; i < 3; i++) {...legendJson('l$i', 'p0', '#A${i + 1}', i, label: 'L${i + 1}'), 'inScale': true},
            {...legendJson('l3', 'p0', '#A4', 3, label: 'Rien'), 'inScale': true, 'nothing': true},
          ],
          days: [for (var i = 0; i < 60; i++) (DateTime(2026, 1, 15 + i), i % 3 == 0 ? '#A1' : '#A4')],
        ),
        premium: true,
      );
      expect(inCard('sentences', find.text('CE QUE DIT ÉNERGIE')), findsOneWidget, reason: 'its colours are its own: its name');
      expect(inCard('sentences', find.text('En général, un jour de sport tous les 3 jours.')), findsOneWidget);
      expect(inCard('sentences', find.textContaining('Toujours 3 jours (19 écarts). Plus longue période sans : 2 jours (')), findsOneWidget);
      expect(find.byKey(const Key('stats.card.rhythm')), findsNothing, reason: 'its rhythm is a sentence');
    });
  });

  testWidgets('Sommeil with its shape, as the mockup: « Nuits notées par mois, par durée » stacked, « Par jour de la semaine (durée moyenne) », its short nights', (tester) async {
    final labels = ['9 h et +', '8 h', '7 h', '6 h', '5 h et −'];
    await open(
      tester,
      StatsHarness(
        page: {'template': 'sleep', 'templateForm': 'new'},
        legendRows: [for (var i = 0; i < 5; i++) {...legendJson('s$i', 'p0', '#B${i + 1}', i, label: labels[i]), 'inScale': true, 'templateSlot': i}],
        days: [...run(DateTime(2026, 2, 1), 10, '#B2'), ...run(DateTime(2026, 3, 1), 8, '#B3'), ...run(DateTime(2026, 3, 9), 2, '#B5')],
      ),
      premium: true,
    );
    expect(find.text('Modèle Sommeil · phrases écrites pour lui'), findsOneWidget);
    final months = find.byKey(const Key('stats.card.monthByMonth'));
    expect(find.descendant(of: months, matching: find.text('NUITS NOTÉES PAR MOIS, PAR DURÉE')), findsOneWidget);
    expect(find.descendant(of: months, matching: find.text('Votre nuit moyenne, mois par mois')), findsNothing, reason: 'stacked counts, not average bars');
    expect(find.descendant(of: months, matching: find.text('9 h et +')), findsOneWidget, reason: 'its key: each duration');
    final week = find.byKey(const Key('stats.card.weekday'));
    expect(find.descendant(of: week, matching: find.text('PAR JOUR DE LA SEMAINE (DURÉE MOYENNE)')), findsOneWidget);
    // Feb 1 and Mar 1 2026 are Sundays: Sunday 8 h, 8 h, 7 h, 7 h (7 h 30); Monday 8 h, 8 h, 7 h, 5 h (7 h).
    expect(tester.widget<Text>(find.byKey(const Key('stats.weekday.count.7'))).data, '4');
    expect(tester.widget<Text>(find.byKey(const Key('stats.weekday.count.3'))).data, '2');
    expect(tester.getSize(find.byKey(const Key('stats.weekday.bar.7'))).height, greaterThan(tester.getSize(find.byKey(const Key('stats.weekday.bar.1'))).height),
        reason: 'one bar per day at its average night');
    expect(find.descendant(of: find.byKey(const Key('stats.card.sentences')), matching: find.text('2 nuits de 5 h ou moins, toutes en mars.')), findsOneWidget);
  });

  testWidgets('a Premium card not ready, as the mockup: « Prête dès 7 nuits dans le mois · 4 / 7 nuits », its example under it in a dashed frame', (tester) async {
    final labels = ['9 h et +', '8 h', '7 h', '6 h', '5 h et −'];
    await open(
      tester,
      StatsHarness(
        page: {'template': 'sleep', 'templateForm': 'new', 'createdAt': '2026-03-01T09:00:00Z'},
        legendRows: [for (var i = 0; i < 5; i++) {...legendJson('s$i', 'p0', '#B${i + 1}', i, label: labels[i]), 'inScale': true, 'templateSlot': i}],
        days: [...run(DateTime(2026, 3, 1), 4, '#B2')],
      ),
      premium: true,
    );
    final card = find.byKey(const Key('stats.card.monthLevel'));
    expect(find.descendant(of: card, matching: find.text('VOTRE NUIT MOYENNE, MOIS PAR MOIS')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Prête dès 7 nuits dans le mois')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('4 / 7 nuits')), findsOneWidget);
    final example = find.byKey(const Key('stats.example.monthLevel'));
    expect(tester.widget(example), isA<StatsExampleFrame>());
    expect(find.descendant(of: example, matching: find.text('À QUOI ELLE RESSEMBLERA')), findsOneWidget);
    expect(find.descendant(of: example, matching: find.text('EXEMPLE')), findsOneWidget);
    expect(tester.getTopLeft(example).dy, greaterThan(tester.getBottomLeft(card).dy), reason: 'under its card');
    expect(find.descendant(of: example, matching: find.textContaining(RegExp(r'^Juin\u00A0: (environ )?\d+ h \d\d par nuit en moyenne · sur \d+ nuits$'))), findsOneWidget);
    expect(
      find.descendant(of: example, matching: find.byWidgetPredicate((w) => w is DecoratedBox && (w.decoration as BoxDecoration).color == AppColors.shell)),
      findsOneWidget,
      reason: 'filled as a card, the paper does not show through',
    );
    final frame = tester.widget<CustomPaint>(find.descendant(of: example, matching: find.byWidgetPredicate((w) => w is CustomPaint && (w.painter is StatsDashedBorder || w.foregroundPainter is StatsDashedBorder))).first);
    expect(frame.foregroundPainter, isA<StatsDashedBorder>(), reason: 'its dashes drawn over its fill, not under it');
  });

  testWidgets('the month chart in the tracker\'s words: by level, by colour, its template\'s days; every weekday chart counts its days', (tester) async {
    await open(tester, StatsHarness(days: [...run(DateTime(2026, 2, 1), 10, '#A2'), ...run(DateTime(2026, 3, 1), 8, '#A1')]), premium: true);
    expect(find.descendant(of: find.byKey(const Key('stats.card.monthByMonth')), matching: find.text('JOURS NOTÉS PAR MOIS, PAR NIVEAU')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('stats.weekday.count.1'))).data, '3', reason: 'Mondays: 2 and 9 February, 2 March');
  });

  testWidgets('only when, a template: « Jours de lecture par mois »; kinds: « … par couleur »', (tester) async {
    final labels = ['1 h et +', '30 min', '15 min', 'Rien'];
    await open(
      tester,
      StatsHarness(
        page: {'template': 'reading', 'templateForm': 'new', 'cadence': 'occasional'},
        legendRows: [for (var i = 0; i < 4; i++) {...legendJson('r$i', 'p0', '#C${i + 1}', i, label: labels[i]), 'inScale': true, 'nothing': i == 3, 'templateSlot': i}],
        days: [for (var i = 0; i < 20; i++) (DateTime(2026, 2, 1 + 2 * i), '#C${1 + i % 3}')],
      ),
      premium: true,
    );
    expect(find.descendant(of: find.byKey(const Key('stats.card.monthByMonth')), matching: find.text('JOURS DE LECTURE PAR MOIS')), findsOneWidget);
  });

  testWidgets('Lecture with its shape (values in minutes too): its month by month in colours, never « votre nuit moyenne »', (tester) async {
    final labels = ['1 h et +', '30 min', '15 min', 'Rien'];
    await open(
      tester,
      StatsHarness(
        page: {'template': 'reading', 'templateForm': 'new'},
        legendRows: [for (var i = 0; i < 4; i++) {...legendJson('r$i', 'p0', '#C${i + 1}', i, label: labels[i]), 'inScale': true, 'nothing': i == 3, 'templateSlot': i}],
        days: [...run(DateTime(2026, 2, 1), 10, '#C2'), ...run(DateTime(2026, 3, 1), 8, '#C1')],
      ),
      premium: true,
    );
    final card = find.byKey(const Key('stats.card.monthByMonth'));
    expect(find.descendant(of: card, matching: find.textContaining('nuit')), findsNothing);
    expect(find.descendant(of: card, matching: find.text('pas noté')), findsOneWidget, reason: 'its colours\' key');
  });

  final onlyWhen = [
    for (var i = 0; i < 3; i++) {...legendJson('l$i', 'p0', '#A${i + 1}', i, label: 'L${i + 1}'), 'inScale': true},
    {...legendJson('l3', 'p0', '#A4', 3, label: 'Rien'), 'inScale': true, 'nothing': true},
  ];

  testWidgets('« Chaque couleur » as the Sport mockup: its days, its favourite day with its count, « trop peu de fois »', (tester) async {
    // Sport, only when, kinds, every 3 or 4 days: Course 8 Sundays and 2
    // Thursdays, Muscu 6 Wednesdays, Yoga twice.
    final days = [
      for (var i = 0; i < 8; i++) (DateTime(2026, 1, 4 + 7 * i), '#A1'),
      (DateTime(2026, 1, 8), '#A1'), (DateTime(2026, 2, 12), '#A1'),
      for (var i = 0; i < 6; i++) (DateTime(2026, 1, 7 + 7 * i), '#A2'),
      (DateTime(2026, 1, 16), '#A3'), (DateTime(2026, 1, 30), '#A3'),
    ];
    await open(
      tester,
      StatsHarness(
        page: {'title': 'Sport', 'cadence': 'occasional', 'scale': false},
        legendRows: [for (final (i, l) in ['Course', 'Muscu', 'Yoga'].indexed) {...legendJson('l$i', 'p0', '#A${i + 1}', i, label: l)}],
        days: days,
      ),
      premium: true,
    );
    final card = find.byKey(const Key('stats.card.colours'));
    expect(find.descendant(of: card, matching: find.text('CHAQUE COULEUR')), findsOneWidget);
    Finder inRow(String id, Finder f) => find.descendant(of: find.byKey(Key('stats.colour.$id')), matching: f);
    expect(inRow('l0', find.text('Course')), findsOneWidget);
    expect(inRow('l0', find.text('10 j')), findsOneWidget);
    expect(inRow('l0', find.text('surtout le dim. (8)')), findsOneWidget);
    expect(inRow('l2', find.text('2 j')), findsOneWidget);
    expect(inRow('l2', find.text('trop peu de fois')), findsOneWidget);
    // One line a colour: its label, its days and its detail on the same row.
    expect(tester.getCenter(inRow('l0', find.text('10 j'))).dy, closeTo(tester.getCenter(inRow('l0', find.text('Course'))).dy, 2));
    expect(tester.getTopRight(inRow('l0', find.text('surtout le dim. (8)'))).dx, closeTo(tester.getTopRight(find.byKey(const Key('stats.colour.l0'))).dx, 1));
    expect(tester.getTopRight(inRow('l2', find.text('trop peu de fois'))).dx, closeTo(tester.getTopRight(find.byKey(const Key('stats.colour.l2'))).dx, 1), reason: 'a short detail at the right too');
    // Muscu has no favourite day: its gap takes the right; Course's goes
    // under its label, short, never the rhythm card's long sentence.
    expect(tester.getTopRight(inRow('l1', find.text('tous les 7 j'))).dx, closeTo(tester.getTopRight(find.byKey(const Key('stats.colour.l1'))).dx, 1));
    expect(inRow('l0', find.textContaining(RegExp(r'^tous les [\d,]+ j$'))), findsOneWidget);
    expect(find.descendant(of: card, matching: find.textContaining('En général')), findsNothing);
  });

  testWidgets('only when: « Rythme de … » offers the whole tracker and each colour but « rien »; a choice sets the subject', (tester) async {
    final h = await open(
      tester,
      StatsHarness(
        page: {'cadence': 'occasional', 'scale': false},
        legendRows: onlyWhen,
        days: [for (final day in [1, 4, 8, 11, 15, 18]) (DateTime(2026, 3, day), '#A${day.isEven ? 2 : 1}')],
      ),
      premium: true,
    );
    // Every 3 or 4 days: counted in days, the rhythm is a sentence; its
    // choice of colour sits in « Ce que disent … », above it.
    final sentences = find.byKey(const Key('stats.card.sentences'));
    expect(find.byKey(const Key('stats.card.rhythm')), findsNothing);
    expect(find.descendant(of: sentences, matching: find.byKey(const Key('stats.subject'))), findsOneWidget);
    expect(find.descendant(of: sentences, matching: find.text('En général, tous les 3 jours.')), findsOneWidget, reason: 'the whole tracker: six times');
    await tester.tap(find.byKey(const Key('stats.subject')));
    await tester.pumpAndSettle();
    expect(find.text('Tout le tracker'), findsWidgets);
    expect(find.text('Rien'), findsNothing);
    await tester.tap(find.text('L2').last);
    await tester.pumpAndSettle();
    expect(h.pages.pages.single.rhythmLegendId, 'l1');
    // L2 alone, three times: on its way; the choice stays, to go back.
    expect(find.descendant(of: sentences, matching: find.text('Rythme\u00A0: L2')), findsOneWidget);
    expect(find.descendant(of: sentences, matching: find.byKey(const Key('stats.progress.rhythm'))), findsOneWidget);
    expect(find.descendant(of: sentences, matching: find.text('2 / 3 écarts')), findsOneWidget);
    // As every card on its way: when it is ready, and an example of it (review).
    expect(find.descendant(of: sentences, matching: find.text('Prête dès 3 écarts')), findsOneWidget);
    expect(find.byKey(const Key('stats.example.rhythm')), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const Key('stats.example.rhythm'))).dy, greaterThan(tester.getBottomLeft(sentences).dy - 1), reason: 'under the card');
    await tester.tap(find.byKey(const Key('stats.seeDays.figures')));
    await tester.pumpAndSettle();
    expect(h.highlight!.days.length, 6, reason: 'Chiffres: every time this year');
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final hRhythm = find.byKey(const Key('stats.seeDays.rhythm'));
    expect(hRhythm, findsNothing, reason: 'L2 alone is under its threshold');
  });

  testWidgets('« Le compter »: a gap set aside counts back, kept on the phone for the tracker', (tester) async {
    final starts = [DateTime(2025, 12, 1), DateTime(2025, 12, 8), DateTime(2025, 12, 16), DateTime(2025, 12, 23), DateTime(2026, 2, 1), DateTime(2026, 2, 8), DateTime(2026, 2, 16)];
    final days = [for (final s in starts) (s, '#A1')];
    final h = await open(tester, StatsHarness(page: {'cadence': 'occasional'}, days: days), premium: true);
    final count = find.byKey(const Key('stats.count.2026-02-01'));
    expect(count, findsOneWidget);
    final rhythm = find.byKey(const Key('stats.card.rhythm'));
    // As the Migraine mockup: since the last time and how many are the hero's
    // tiles; « Les dernières fois » the table, the gap set aside greyed.
    final hero = find.byKey(const Key('stats.card.hero'));
    expect(find.descendant(of: hero, matching: find.text('32 jours')), findsOneWidget, reason: 'the hero: since the last time');
    expect(find.descendant(of: rhythm, matching: find.text('LES DERNIÈRES FOIS')), findsOneWidget);
    expect(find.descendant(of: rhythm, matching: find.text('40 j · ignoré')), findsOneWidget);
    // Why it is set aside, under the table, as the Cycle mockup (review, I5).
    expect(find.descendant(of: rhythm, matching: find.text('Écart de 40\u00A0j ignoré\u00A0: sans doute un mois non noté. «\u00A0Le compter\u00A0» le réintègre.')), findsOneWidget);
    await tester.tap(count);
    await tester.pump();
    expect(find.textContaining('ignoré'), findsNothing);
    final prefs = await tester.runAsync(SharedPreferences.getInstance);
    expect(prefs!.getStringList('stats_counted_p0'), ['2026-02-01']);
    // Open again: still counted.
    Navigator.of(tester.element(find.byType(StatsScreen))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.textContaining('ignoré'), findsNothing);
    expect(h.pages.pages.single.id, 'p0');
  });

  testWidgets('« Le compter » on a tracker that estimates: the gap counts back, the window goes (simulator pass)', (tester) async {
    // Five days every 27–30 days, one 69-day gap; the last start on 20 February: the window holds today.
    final starts = [DateTime(2025, 6, 26), DateTime(2025, 7, 24), DateTime(2025, 8, 22), DateTime(2025, 9, 21), DateTime(2025, 11, 29), DateTime(2025, 12, 26), DateTime(2026, 1, 23), DateTime(2026, 2, 20)];
    final days = [for (final s in starts) ...run(s, 5, '#A1')];
    await open(tester, StatsHarness(page: {'cadence': 'occasional', 'estimate': true}, days: days), premium: true);
    // The row set aside, and why under the table.
    expect(find.textContaining('ignoré'), findsNWidgets(2));
    final count = find.byKey(const Key('stats.count.2025-11-29'));
    await tester.ensureVisible(count);
    await tester.pumpAndSettle();
    // A finger's target (Apple: 44 pt), not the height of its words.
    expect(tester.getSize(count).height, greaterThanOrEqualTo(44));
    await tester.tap(count);
    await tester.pump();
    expect(find.textContaining('ignoré'), findsNothing);
  });

  testWidgets('in times, « Depuis la dernière fois » is its rhythm\'s colour\'s last time, not another colour\'s (review)', (tester) async {
    await open(
      tester,
      StatsHarness(
        page: {'cadence': 'occasional', 'scale': false, 'rhythmLegendId': 'l0'},
        legendRows: [for (final (i, l) in ['Crise', 'Traces'].indexed) {...legendJson('l$i', 'p0', '#A${i + 1}', i, label: l)}],
        days: [
          for (final day in [DateTime(2025, 12, 1), DateTime(2025, 12, 15), DateTime(2026, 1, 2), DateTime(2026, 1, 20), DateTime(2026, 2, 8), DateTime(2026, 3, 1)]) (day, '#A1'),
          (DateTime(2026, 3, 15), '#A2'),
        ],
      ),
      premium: true,
    );
    final hero = find.byKey(const Key('stats.card.hero'));
    expect(find.descendant(of: hero, matching: find.text('19 jours')), findsOneWidget, reason: 'Crise on 1 March, not Traces on the 15th');
    expect(find.descendant(of: hero, matching: find.textContaining('Crise')), findsWidgets);
  });

  testWidgets('the top bar in large text: the tracker\'s name is read whole, never cut (review)', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, StatsHarness(page: {'title': 'Qualité du sommeil'}, days: history), premium: true);
    final title = tester.renderObject<RenderParagraph>(find.text('Stats · Qualité du sommeil'));
    expect(title.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull, reason: 'no overflow');
  });

  testWidgets('« Chaque couleur » in large text: the label keeps its line, the detail goes under it (review)', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final days = [
      for (var i = 0; i < 8; i++) (DateTime(2026, 1, 4 + 7 * i), '#A1'),
      for (var i = 0; i < 6; i++) (DateTime(2026, 1, 7 + 7 * i), '#A2'),
    ];
    await open(
      tester,
      StatsHarness(
        page: {'title': 'Sport', 'cadence': 'occasional', 'scale': false},
        legendRows: [for (final (i, l) in ['Natation', 'Musculation'].indexed) {...legendJson('l$i', 'p0', '#A${i + 1}', i, label: l)}],
        days: days,
      ),
      premium: true,
    );
    for (final (id, label) in [('l0', 'Natation'), ('l1', 'Musculation')]) {
      final row = find.byKey(Key('stats.colour.$id'));
      final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: row, matching: find.text(label)));
      final oneLine = TextPainter(text: paragraph.text, textDirection: TextDirection.ltr, textScaler: paragraph.textScaler)..layout();
      expect(paragraph.size.height, oneLine.height, reason: '« $label » on one line');
      oneLine.dispose();
    }
    final detail = find.descendant(of: find.byKey(const Key('stats.colour.l0')), matching: find.text('tous les 7 j'));
    expect(tester.getTopLeft(detail).dy, greaterThanOrEqualTo(tester.getBottomLeft(find.descendant(of: find.byKey(const Key('stats.colour.l0')), matching: find.text('Natation'))).dy - 1),
        reason: 'the detail under the label');
  });

  testWidgets('« Les dernières fois »: a long date stays on one line (simulator pass: « 17 septembre »)', (tester) async {
    final starts = [DateTime(2025, 6, 13), DateTime(2025, 8, 21), DateTime(2025, 9, 17), DateTime(2025, 10, 15), DateTime(2025, 11, 12)];
    await open(tester, StatsHarness(page: {'cadence': 'occasional'}, days: [for (final s in starts) ...run(s, 5, '#A1')]), premium: true);
    for (final date in ['17 septembre', '12 novembre', '21 août']) {
      final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: find.byKey(const Key('stats.card.rhythm')), matching: find.text(date)));
      final oneLine = TextPainter(text: paragraph.text, textDirection: TextDirection.ltr, textScaler: paragraph.textScaler)..layout();
      expect(paragraph.size.height, oneLine.height, reason: '« $date » on one line');
      final column = tester.getSize(find.ancestor(of: find.text(date), matching: find.byType(SizedBox)).first).width;
      expect(column, greaterThanOrEqualTo(oneLine.width + 4), reason: '« $date » clear of the dot after it');
      oneLine.dispose();
    }
  });

  testWidgets('« Les dernières fois » in the largest text: the date, the words and « Le compter » share the row, nothing overflows (review)', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.1; // iOS's largest accessibility size
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final starts = [DateTime(2025, 12, 1), DateTime(2025, 12, 8), DateTime(2025, 12, 16), DateTime(2025, 12, 23), DateTime(2026, 2, 1), DateTime(2026, 2, 8), DateTime(2026, 2, 16)];
    await open(tester, StatsHarness(page: {'cadence': 'occasional'}, days: [for (final s in starts) (s, '#A1')]), premium: true);
    expect(find.byKey(const Key('stats.count.2026-02-01')), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'no RenderFlex overflow');
  });

  // Lot 3: the estimate, the band, the links, the weekday note.
  group('lot 3', () {
    // Énergie (p0) and Humeur (p1), every day from 10 January to 20 March
    // 2026 (70 days): Énergie L1 its first 37 days, L4 after; Humeur Génial on
    // 29 of those 37 and 9 of the 33 others.
    List<(DateTime, String)> seventy(bool Function(int i) on, String top, String low) => [for (var i = 0; i < 70; i++) (DateTime(2026, 1, 10 + i), on(i) ? top : low)];
    final energie = seventy((i) => i < 37, '#A1', '#A4');
    final humeurDays = seventy((i) => i < 29 || (i >= 37 && i < 46), '#H1', '#H4');
    final humeurPage = {...pageJson('p1', title: 'Humeur', position: 1, createdAt: '2025-01-01T09:00:00Z'), 'cadence': 'daily', 'scale': true};
    final humeurLegends = [
      for (var i = 0; i < 5; i++) {...legendJson('h$i', 'p1', '#H${i + 1}', i, label: ['Génial', 'Super', 'Bien', 'Bof', 'Mou'][i]), 'inScale': true},
    ];
    StatsHarness linked({Map<String, dynamic> page = const {}, List<Map<String, dynamic>> more = const [], List<(DateTime, String)>? humeur}) => StatsHarness(
          page: page,
          days: energie,
          morePages: [humeurPage, ...more],
          moreLegends: {'p1': humeurLegends},
          otherDays: {'p1': humeur ?? humeurDays},
        );

    testWidgets('Premium: the link\'s two lines, right before Mois par mois; « Voir ces jours » closes the page with its condition\'s days', (tester) async {
      final h = await open(tester, linked(), premium: true);
      final card = find.byKey(const Key('stats.card.links'));
      expect(find.descendant(of: card, matching: find.text('AVEC VOS AUTRES TRACKERS')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Les jours avec Énergie L1 ou L2\u00A0: Humeur Génial ou Super, 29 fois sur 37.')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text("Les autres jours\u00A0: 9 fois sur 33. Sur 70 jours notés dans les deux. Ce n'est pas une preuve de cause.")), findsOneWidget);
      expect(top(tester, 'links'), lessThan(top(tester, 'monthByMonth')));
      expect(top(tester, 'links'), lessThan(top(tester, 'weekday')), reason: 'as the Sommeil mockup: the links, the month chart, the weekday chart');
      expect(find.byKey(const Key('stats.example.links')), findsNothing);
      await tester.tap(find.byKey(const Key('stats.seeDays.links.0')));
      await tester.pumpAndSettle();
      expect(find.byType(StatsScreen), findsNothing);
      expect(h.highlight!.days, {for (var i = 0; i < 37; i++) DateTime.utc(2026, 1, 10 + i)});
      expect(h.highlight!.title, 'Énergie L1 ou L2');
    });

    testWidgets('a link is an entry: its sentence, its counts under it, its own « Voir ces jours »', (tester) async {
      await open(tester, linked(), premium: true);
      final entry = find.ancestor(of: find.text('Les jours avec Énergie L1 ou L2\u00A0: Humeur Génial ou Super, 29 fois sur 37.'), matching: find.byType(StatsEntry));
      expect(entry, findsOneWidget);
      expect(find.descendant(of: entry, matching: find.text("Les autres jours\u00A0: 9 fois sur 33. Sur 70 jours notés dans les deux. Ce n'est pas une preuve de cause.")), findsOneWidget);
      expect(find.descendant(of: entry, matching: find.byKey(const Key('stats.seeDays.links.0'))), findsOneWidget);
    });

    testWidgets('free: « Un lien apparaît entre Énergie et Humeur » after the month\'s comparison — no count, no direction, no days; the free list names it', (tester) async {
      await open(tester, linked());
      final card = find.byKey(const Key('stats.card.linkNews'));
      expect(find.descendant(of: card, matching: find.text('Un lien apparaît entre Énergie et Humeur.')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Avec Premium\u00A0: lequel, et sur combien de jours.')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.byIcon(Icons.lock_outline)), findsOneWidget, reason: 'the mockups\' lock');
      expect(find.descendant(of: card, matching: find.text('UN LIEN APPARAÎT')), findsNothing, reason: 'no title');
      expect(find.descendant(of: card, matching: find.textContaining('fois')), findsNothing);
      expect(find.textContaining('Génial'), findsNothing);
      expect(find.byKey(const Key('stats.seeDays.linkNews')), findsNothing);
      expect(top(tester, 'linkNews'), greaterThan(top(tester, 'monthVsLast')));
      expect(find.byKey(const Key('stats.card.links')), findsNothing);
      expect(find.text('Le lien avec Humeur, en détail'), findsOneWidget);
      expect(find.text('avec ses comptes'), findsOneWidget);
    });

    testWidgets('a free account over its limit: a link with a locked tracker is never named, nor announced', (tester) async {
      await open(tester, linked(page: {'keepFree': true}, more: [for (var i = 2; i <= 3; i++) pageJson('p$i', position: i, keepFree: true, createdAt: '2025-0$i-01T09:00:00Z')]));
      expect(find.byKey(const Key('stats.card.linkNews')), findsNothing);
      expect(find.textContaining('Humeur'), findsNothing);
    });

    testWidgets('under the thresholds: where the closest pair stands, then a link on example days, without its days', (tester) async {
      await open(tester, linked(humeur: humeurDays.sublist(50)), premium: true);
      final links = find.byKey(const Key('stats.card.links'));
      expect(find.descendant(of: links, matching: find.text('Lien avec Humeur')), findsOneWidget, reason: 'as the mockup draws a pair on its way');
      expect(find.descendant(of: links, matching: find.text('20 / 30 jours')), findsOneWidget);
      expect(find.descendant(of: links, matching: find.text('Jours notés dans les deux. Il en faut 30.')), findsOneWidget);
      final ex = find.byKey(const Key('stats.example.links'));
      expect(find.descendant(of: ex, matching: find.textContaining('Les jours avec Énergie L1 ou L2\u00A0: Humeur Génial ou Super, ')), findsOneWidget);
      expect(find.descendant(of: ex, matching: find.byKey(const Key('stats.seeDays.links.0'))), findsNothing);
    });

    testWidgets('only when, estimate off: « Estimation désactivée », what it would say, the mention, right before the rhythm; on, irregular, it stays there', (tester) async {
      final starts = [DateTime(2026, 1, 3), DateTime(2026, 1, 13), DateTime(2026, 1, 29), DateTime(2026, 2, 10), DateTime(2026, 2, 28), DateTime(2026, 3, 9)];
      final h = await open(tester, StatsHarness(page: {'title': 'Migraine', 'cadence': 'occasional'}, days: [for (final s in starts) (s, '#A2')]), premium: true);
      final card = find.byKey(const Key('stats.card.estimate'));
      expect(find.descendant(of: card, matching: find.text('PROCHAINE FOIS, PROBABLEMENT')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Estimation désactivée.')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Activée, elle ne dirait rien ici\u00A0: le rythme est trop irrégulier ces derniers temps (de 9 à 18 jours entre deux fois).')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text('Calculé à partir de vos cases. Pas un avis médical.')), findsOneWidget, reason: 'the contraception mention is a Cycle\'s');
      expect(find.byKey(const Key('stats.example.estimate')), findsNothing);
      expect(top(tester, 'estimate'), lessThan(top(tester, 'rhythm')), reason: 'as the Migraine mockup: « Prochaine fois », then « Les dernières fois »');
      expect(tester.getCenter(find.byKey(const Key('stats.estimate.switch'))).dy, lessThan(tester.getTopLeft(find.descendant(of: card, matching: find.text('Estimation désactivée.'))).dy),
          reason: 'its switch in the card\'s header');
      // A finger's target (Apple: 44 pt), however small it is drawn (review, I3).
      final target = tester.getSize(find.byKey(const Key('stats.estimate.target')));
      expect([target.width, target.height], everyElement(greaterThanOrEqualTo(44)));
      expect(find.descendant(of: find.byKey(const Key('stats.estimate.target')), matching: find.byKey(const Key('stats.estimate.switch'))), findsOneWidget);
      // A touch at the target's corner, off the drawn switch, turns it on too.
      await tester.tapAt(tester.getTopLeft(find.byKey(const Key('stats.estimate.target'))) + const Offset(3, 3));
      await tester.pumpAndSettle();
      expect(h.pages.pages.first.estimate, isTrue);
      expect(find.descendant(of: card, matching: find.text("Pas d'estimation\u00A0: le rythme est trop irrégulier ces derniers temps (de 9 à 18 jours entre deux fois).")), findsOneWidget);
      // On but with nothing to say: still after the hero, never at the top.
      expect(top(tester, 'estimate'), greaterThan(top(tester, 'hero')));
      expect(top(tester, 'estimate'), lessThan(top(tester, 'rhythm')));
    });

    testWidgets('an example never carries the switch, even handed one', (tester) async {
      final t = engine.of(engine.tracker(cadence: Cadence.occasional), engine.five, const [], engine.d(2026, 3, 20));
      Widget card({required bool example}) => MaterialApp(
            home: Material(
              child: statsCard(t: t, year: 2026, id: CardId.estimate, words: StatsWords(Language.fr), example: example, extras: const StatsExtras(estimate: Estimate(on: true)), onEstimate: (_) {})!,
            ),
          );
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(card(example: false));
      expect(find.byKey(const Key('stats.estimate.switch')), findsOneWidget);
      expect(tester.getSemantics(find.byKey(const Key('stats.estimate.switch'))), isSemantics(label: 'Estimer la prochaine fois', hasToggledState: true),
          reason: 'a screen reader says what the switch turns on');
      await tester.pumpWidget(card(example: true));
      expect(find.byKey(const Key('stats.estimate.switch')), findsNothing);
      semantics.dispose();
    });

    testWidgets('a free account two trackers over its limit: a rebuild does not compute the page again', (tester) async {
      await open(tester, linked(page: {'keepFree': true}, more: [
        for (var i = 2; i <= 3; i++) pageJson('p$i', position: i, keepFree: true, createdAt: '2025-0$i-01T09:00:00Z'),
        pageJson('p4', position: 4, createdAt: '2025-04-01T09:00:00Z'),
      ]));
      final before = StatsScreen.computations;
      for (var i = 0; i < 2; i++) {
        tester.element(find.byType(StatsScreen)).markNeedsBuild();
        await tester.pump();
      }
      expect(StatsScreen.computations, before);
    });

    testWidgets('a Cycle in large text: no tile label breaks inside a word (« durée ha / bituelle », review)', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final cycle = templateById('cycle')!;
      final form = cycle.form(TemplateForm.fresh);
      final rows = [for (final (i, l) in form.indexed) {...legendJson('c$i', 'p0', l.color, i, label: l.label(Language.fr)), 'inScale': true, 'templateSlot': i}];
      final starts = [DateTime(2025, 11, 30), DateTime(2025, 12, 28), DateTime(2026, 1, 26), DateTime(2026, 2, 22)];
      await open(
        tester,
        StatsHarness(
          page: {'title': 'Cycle', 'cadence': 'occasional', 'estimate': true, 'template': 'cycle', 'templateForm': 'new'},
          legendRows: rows,
          days: [for (final s in starts) ...run(s, 4, form.first.color)],
        ),
        premium: true,
      );
      expect(tester.takeException(), isNull);
      for (final label in ['écart habituel', 'durée habituelle']) {
        final finder = find.text(label);
        expect(finder, findsOneWidget, reason: label);
        final paragraph = tester.renderObject<RenderParagraph>(finder);
        var at = 0;
        for (final word in label.split(' ')) {
          final boxes = paragraph.getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + word.length));
          expect({for (final b in boxes) b.top}.length, 1, reason: '« $word » of « $label » on one line');
          at += word.length + 1;
        }
      }
    });

    testWidgets('a Cycle: « Prochaines règles, probablement », its window, the band with the window dotted and its key, the mention', (tester) async {
      final cycle = templateById('cycle')!;
      final form = cycle.form(TemplateForm.fresh);
      final rows = [for (final (i, l) in form.indexed) {...legendJson('c$i', 'p0', l.color, i, label: l.label(Language.fr)), 'inScale': true, 'templateSlot': i}];
      final starts = [DateTime(2025, 11, 30), DateTime(2025, 12, 28), DateTime(2026, 1, 26), DateTime(2026, 2, 22)];
      await open(
        tester,
        StatsHarness(
          page: {'title': 'Cycle', 'cadence': 'occasional', 'estimate': true, 'template': 'cycle', 'templateForm': 'new'},
          legendRows: rows,
          days: [for (final s in starts) ...run(s, 4, form.first.color)],
        ),
        premium: true,
      );
      final semantics = tester.ensureSemantics();
      await tester.pump();
      expect(find.bySemanticsLabel(RegExp(r'^Les 60 derniers jours et la suite\u00A0: .+, \d+ jours\. Fenêtre probable\u00A0: du 21 mars au 23 mars\.$')), findsOneWidget,
          reason: 'the band in words for a screen reader');
      semantics.dispose();
      final card = find.byKey(const Key('stats.card.estimate'));
      expect(find.descendant(of: card, matching: find.text('PROCHAINES RÈGLES, PROBABLEMENT')), findsOneWidget);
      // Its window is the page's big figure, as the Cycle mockup (review, I6).
      final window = find.descendant(of: card, matching: find.text('Entre le 21 mars et le 23 mars'));
      expect(window, findsOneWidget);
      expect(tester.widget<Text>(window).style!.fontSize, greaterThanOrEqualTo(22));
      // Three tiles as the mockup: the usual gap, the usual length, the count — no fourth to cut a word (review, I4).
      expect(find.text('durée habituelle'), findsOneWidget);
      expect(find.text('intensité habituelle'), findsNothing);
      // « Les dernières fois »: a dot for each day of the episode (plan; review, I6).
      for (final day in [22, 23, 24, 25]) {
        expect(find.byKey(Key('stats.recent.dot.2026-02-$day')), findsOneWidget, reason: '$day');
      }
      expect(find.descendant(of: card, matching: find.text('Dans 1 à 3 jours. Dernier début\u00A0: le 22 février.')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.byKey(const Key('stats.estimate.switch'))), findsOneWidget, reason: 'its switch in the header');
      final reader = tester.ensureSemantics();
      await tester.pump();
      expect(find.bySemanticsLabel(RegExp('^Estimer les prochaines règles')), findsOneWidget, reason: 'a screen reader hears what it turns on');
      reader.dispose();
      expect(find.descendant(of: card, matching: find.text('Calculé à partir de vos cases. Ni avis médical, ni méthode de contraception.')), findsOneWidget);
      expect(top(tester, 'estimate'), lessThan(top(tester, 'rhythm')));
      final rhythm = find.byKey(const Key('stats.card.rhythm'));
      expect(find.descendant(of: rhythm, matching: find.byKey(const Key('stats.band'))), findsOneWidget);
      expect(find.descendant(of: rhythm, matching: find.text('LES 60 DERNIERS JOURS ET LA SUITE')), findsOneWidget);
      for (final day in [21, 22, 23]) {
        expect(find.byKey(Key('stats.band.window.2026-03-$day')), findsOneWidget, reason: '$day');
      }
      expect(find.byKey(const Key('stats.band.window.2026-03-20')), findsNothing);
      expect(find.byKey(const Key('stats.band.window.2026-03-24')), findsNothing);
      expect(find.descendant(of: rhythm, matching: find.text('fenêtre probable')), findsOneWidget);
      // As the Cycle mockup: rows of 30 dots, each with its first day — the
      // 60 days to today, then the suite (review: the mockups' dots).
      final band = find.byKey(const Key('stats.band'));
      for (final (i, label) in ['20 janv.', '19 févr.', '21 mars'].indexed) {
        final row = find.descendant(of: band, matching: find.byKey(Key('stats.band.row.$i')));
        expect(row, findsOneWidget, reason: 'row $i');
        expect(find.descendant(of: row, matching: find.text(label)), findsOneWidget, reason: 'row $i: $label');
      }
      expect(find.descendant(of: band, matching: find.byKey(const Key('stats.band.row.3'))), findsNothing);
      // A day of its rhythm a dot of its colour; the window's days dashed, in the third row.
      expect(find.descendant(of: find.byKey(const Key('stats.band.row.1')), matching: find.byKey(const Key('stats.band.day.2026-02-22'))), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('stats.band.row.2')), matching: find.byKey(const Key('stats.band.window.2026-03-21'))), findsOneWidget);
    });

    testWidgets('Jour de la semaine: its sentence above its chart; « Voir ces jours » hands that weekday\'s days', (tester) async {
      final weeks = [
        for (var i = 0; i < 84; i++)
          if (DateTime(2025, 12, 22 + i) case final day) (day, (day.weekday == DateTime.sunday || i ~/ 7 < 3) ? '#A1' : '#A4'),
      ];
      final h = await open(tester, StatsHarness(days: weeks), premium: true);
      final sentence = find.text('Énergie, le dimanche\u00A0: L1 ou L2, 12 dimanches sur 12.');
      expect(find.descendant(of: find.byKey(const Key('stats.card.sentences')), matching: sentence), findsOneWidget, reason: 'an entry of « Ce que dit Énergie »');
      expect(find.descendant(of: find.byKey(const Key('stats.card.weekday')), matching: find.byKey(const Key('stats.weekdays'))), findsOneWidget, reason: 'its chart stays');
      await tester.ensureVisible(find.byKey(const Key('stats.seeDays.sentences.weekday')));
      await tester.tap(find.byKey(const Key('stats.seeDays.sentences.weekday')));
      await tester.pumpAndSettle();
      expect(h.highlight!.days.length, 12);
      expect(h.highlight!.days.every((x) => x.weekday == DateTime.sunday), isTrue);
    });
  });

  group('only when, as the Migraine and Lecture mockups draw it', () {
    testWidgets('in times (Migraine): its rhythm in the hero, « Les dernières fois » as a table — date, intensity, the gap at the right, « la 1re »', (tester) async {
      final starts = [DateTime(2026, 1, 3), DateTime(2026, 1, 13), DateTime(2026, 1, 29), DateTime(2026, 2, 10), DateTime(2026, 2, 28), DateTime(2026, 3, 9)];
      await open(tester, StatsHarness(page: {'title': 'Migraine', 'cadence': 'occasional'}, days: [for (final s in starts) (s, '#A2')]), premium: true);
      final recent = find.byKey(const Key('stats.card.rhythm'));
      expect(find.descendant(of: recent, matching: find.text('LES DERNIÈRES FOIS')), findsOneWidget);
      expect(find.descendant(of: recent, matching: find.textContaining('En général')), findsNothing, reason: 'the hero\'s tiles say it');
      final last = find.byKey(const Key('stats.recent.2026-03-09'));
      expect(find.descendant(of: last, matching: find.text('L2')), findsOneWidget);
      expect(find.descendant(of: last, matching: find.text('9 j')), findsOneWidget);
      expect(tester.getTopRight(find.descendant(of: last, matching: find.text('9 j'))).dx, closeTo(tester.getTopRight(last).dx, 1), reason: 'the gap at the right');
      expect(find.descendant(of: find.byKey(const Key('stats.recent.2026-01-03')), matching: find.text('la 1re')), findsOneWidget);
    });

    testWidgets('in days with levels (Lecture): « QUAND VOUS LISEZ », then its rhythm as a sentence', (tester) async {
      // Every other day from 1 September: 15 min, 30 min, 15 min, 1 h et +…
      final levels = ['#A3', '#A2', '#A3', '#A1'];
      await open(
        tester,
        StatsHarness(
          page: {'title': 'Lecture', 'cadence': 'occasional', 'template': 'reading', 'templateForm': 'new', 'createdAt': '2026-09-01T09:00:00Z'},
          legendRows: [
            for (final (i, l) in ['1 h et +', '30 min', '15 min', 'Rien'].indexed)
              {...legendJson('l$i', 'p0', '#A${i + 1}', i, label: l), 'inScale': true, 'nothing': i == 3, 'templateSlot': i},
          ],
          days: [for (var i = 0; i < 40; i++) (DateTime(2026, 9, 1 + 2 * i), levels[i % 4])],
          now: DateTime(2026, 11, 22, 12),
        ),
        premium: true,
      );
      final when = find.byKey(const Key('stats.card.howMany'));
      expect(find.descendant(of: when, matching: find.text('QUAND VOUS LISEZ')), findsOneWidget);
      expect(find.descendant(of: when, matching: find.text('Le plus souvent 15 min (20 fois), puis 1 h et + (10 fois), puis 30 min (10 fois), depuis le 1er septembre.')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('stats.card.sentences')), matching: find.text('En général, un jour de lecture tous les 2 jours.')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('stats.card.rhythm')), matching: find.textContaining('En général')), findsNothing);
      expect(top(tester, 'howMany'), lessThan(top(tester, 'sentences')));
    });
  });

  testWidgets('the hero\'s gauge counts « Rien » as its lowest level: its cursor where the average is (review, I1)', (tester) async {
    final reading = [
      for (var i = 0; i < 4; i++)
        LegendModel(id: 'r$i', pageId: engine.pageId, color: ['#FF0000', '#00FF00', '#0000FF', '#999999'][i], label: ['1 h et +', '30 min', '15 min', 'Rien'][i], position: i, createdAt: '', nothing: i == 3, templateSlot: i),
    ];
    final t = engine.of(engine.tracker(template: 'reading'), reading, engine.run(engine.d(2026, 3, 1), 10, '#0000FF'), engine.d(2026, 3, 20));
    await tester.pumpWidget(MaterialApp(home: Material(child: SingleChildScrollView(child: statsCard(t: t, year: 2026, id: CardId.monthLevel, words: StatsWords(Language.fr))!))));
    final gauge = tester.widget<StatsGauge>(find.byType(StatsGauge));
    expect([gauge.low, gauge.high, gauge.colors.length], ['Rien', '1 h et +', 4]);
    expect(gauge.position, closeTo(1 / 3, 0.001), reason: '15 min, the second of four from the left');
  });

  testWidgets('a brand-new kinds tracker on Premium opens on its hero standing, its example under it (review, I2)', (tester) async {
    await open(
      tester,
      StatsHarness(page: {'title': 'Émotions', 'scale': false}, days: [...run(DateTime(2026, 3, 1), 4, '#A1')]),
      premium: true,
    );
    final card = find.byKey(const Key('stats.card.hero'));
    expect(find.descendant(of: card, matching: find.text('Prête dès 7 jours dans le mois')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('4 / 7 jours')), findsOneWidget);
    final example = find.byKey(const Key('stats.example.hero'));
    expect(tester.widget(example), isA<StatsExampleFrame>());
    expect(top(tester, 'hero'), lessThan(top(tester, 'counts')), reason: 'the page opens on it');
  });
}
