import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/stats_cards.dart';
import 'package:dian_dian/data/stats_links.dart';
import 'package:dian_dian/data/upsell.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/paywall_dialog.dart';
import 'package:dian_dian/widgets/stats_parts.dart';
import 'package:dian_dian/widgets/upsell_dialog.dart';
import 'package:dian_dian/widgets/press_scale.dart';

import 'stats_links_test.dart' as links;
import 'package:dian_dian/models/legend_model.dart';
import 'stats_test.dart' show d, five, of, pageId, run, tracker;
import 'upsell_test.dart' show page;

// Chantier 6, task 4: the Premium pop-up — its words for each reason, its
// button, its answers, the walls it opens.

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final sommeil = of(page('Sommeil'), five, run(d(2026, 6, 17), 14, '#A2'), d(2026, 6, 30));
  final s = links.scale('Sommeil', links.range(0, 70), (i) => i < 37);
  final h = links.scale('Humeur', links.range(0, 70), (i) => i < 29 || (i >= 37 && i < 46), position: 1);
  final link = accountLinks([s, h], year: 2026, pageId: 'Sommeil').single;

  bool? result;
  Future<void> open(WidgetTester tester, UpsellDue due, {int? trialDays, Language language = Language.fr, Size size = const Size(390, 844)}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final lang = LanguageProvider();
    await tester.runAsync(() => lang.setLang(language));
    result = null;
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: lang,
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await UpsellDialog.show(context, due, trialDays: trialDays),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('the free limit: its words, with the locked trackers counted when there are some', (tester) async {
    await open(tester, const UpsellTrackers(count: 3, locked: 0));
    expect(find.text('Trackers illimités'), findsOneWidget);
    expect(find.text('Vous avez vos 3 trackers. Avec Premium, ajoutez-en autant que vous voulez — pour toujours avec l\'achat unique.'), findsOneWidget);
    // A finger's target (Apple: 44 pt), not the height of its words.
    expect(tester.getSize(find.ancestor(of: find.text('Plus tard'), matching: find.byType(PressScale)).first).height, greaterThanOrEqualTo(44));
    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    await open(tester, const UpsellTrackers(count: 4, locked: 1));
    expect(find.text('Vous avez 4 trackers, dont 1 verrouillé. Avec Premium, il rouvre, et ajoutez-en autant que vous voulez — pour toujours avec l\'achat unique.'),
        findsOneWidget);
    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    await open(tester, const UpsellTrackers(count: 5, locked: 2));
    expect(find.text('Vous avez 5 trackers, dont 2 verrouillés. Avec Premium, ils rouvrent tous, et ajoutez-en autant que vous voulez — pour toujours avec l\'achat unique.'),
        findsOneWidget);
  });

  testWidgets('a stat ready: its card on the person\'s own days, compact, without « Voir ces jours »', (tester) async {
    await open(tester, UpsellStatsReady(sommeil, CardId.monthLevel));
    expect(find.text('Nouveau pour Sommeil'), findsOneWidget);
    expect(find.byKey(const Key('stats.card.monthLevel')), findsOneWidget);
    expect(find.byKey(const Key('stats.seeDays.monthLevel')), findsNothing);
    expect(find.byKey(const Key('stats.progress.monthLevel')), findsNothing);
  });

  testWidgets('a stat ready, Sommeil as the mockup: « Votre nuit moyenne de juin est prête. », then what Premium gives every month', (tester) async {
    const hex = ['#3F51B5', '#5C6BC0', '#7986CB', '#9FA8DA', '#C5CAE9'];
    final sleep = [for (var i = 0; i < 5; i++) LegendModel(id: 's$i', pageId: pageId, color: hex[i], label: ['9 h et +', '8 h', '7 h', '6 h', '5 h et −'][i], position: i, createdAt: '', templateSlot: i)];
    final nights = of(tracker(template: 'sleep').copyWith(title: 'Sommeil'), sleep, run(d(2026, 6, 17), 14, hex[2]), d(2026, 6, 30));
    await open(tester, UpsellStatsReady(nights, CardId.monthLevel));
    expect(find.text('Nouveau pour Sommeil'), findsOneWidget);
    // The hero as the mockup draws it in the pop-up: its gauge too (review).
    expect(find.byType(StatsGauge), findsOneWidget);
    expect(find.text('Votre nuit moyenne de juin est prête.'), findsOneWidget);
    expect(find.text('Premium vous la donne chaque mois, avec la tendance, les jours de la semaine et les liens avec vos autres trackers.'), findsOneWidget);
  });

  testWidgets('a level ready on a tracker of its own: « Votre niveau moyen de juin est prêt. »', (tester) async {
    await open(tester, UpsellStatsReady(sommeil, CardId.monthLevel));
    expect(find.text('Votre niveau moyen de juin est prêt.'), findsOneWidget);
    expect(find.text('Premium vous le donne chaque mois, avec la tendance, les jours de la semaine et les liens avec vos autres trackers.'), findsOneWidget);
  });

  testWidgets('a link: the two trackers and their days in common, never which way — « Nouveau », then the news, then the days (the mockup and the spec)', (tester) async {
    await open(tester, UpsellLink(link));
    expect(find.text('Nouveau'), findsOneWidget);
    expect(find.text('Un lien apparaît entre Sommeil et Humeur.'), findsOneWidget);
    expect(find.text('Sur 70 jours notés dans les deux. Premium vous montre lequel, avec ses comptes.'), findsOneWidget);
    final ys = [for (final t in ['Nouveau', 'Un lien apparaît entre Sommeil et Humeur.', 'Sur 70 jours notés dans les deux. Premium vous montre lequel, avec ses comptes.']) tester.getTopLeft(find.text(t)).dy];
    expect(ys, [...ys]..sort());
  });

  // The mockup of 2026-11-24 (histoire 9, panels 1 and 2): parity pass.
  testWidgets('as the mockup draws it: a small title, the news in large words, a full-width accent button, « Plus tard » in plain words', (tester) async {
    await open(tester, UpsellStatsReady(sommeil, CardId.monthLevel), trialDays: 7);
    double size(String text) => tester.widget<Text>(find.text(text)).style!.fontSize!;
    expect(size('Nouveau pour Sommeil'), 11);
    expect(size('Votre niveau moyen de juin est prêt.'), 16);
    final button = find.byKey(const Key('upsell.button'));
    expect((tester.widget<Container>(button).decoration! as BoxDecoration).color, AppColors.accent);
    expect(tester.getSize(button).width, closeTo(tester.getSize(find.byKey(const Key('stats.card.monthLevel'))).width, 1), reason: 'as wide as the card');
    expect(tester.getSize(button).height, greaterThanOrEqualTo(44));
    expect(tester.widget<Text>(find.text('Plus tard')).style!.fontFamily, isNot(tester.widget<Text>(find.text('Essayer 7 jours gratuits')).style!.fontFamily),
        reason: '« Plus tard » in the words\' font, not the button\'s');
  });

  testWidgets('the year end: the year and its days noted', (tester) async {
    await open(tester, const UpsellYearEnd(year: 2027, days: 33));
    expect(find.text('Votre année 2027'), findsOneWidget);
    expect(find.text('33 jours notés en 2027. Gardez vos grilles en image avec Premium.'), findsOneWidget);
  });

  testWidgets('the button: the trial\'s days when the store offers one, « Découvrir » otherwise', (tester) async {
    await open(tester, const UpsellTrackers(count: 3, locked: 0), trialDays: 7);
    expect(find.text('Essayer 7 jours gratuits'), findsOneWidget);
    await tester.tap(find.text('Essayer 7 jours gratuits'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    await open(tester, const UpsellTrackers(count: 3, locked: 0));
    expect(find.text('Découvrir'), findsOneWidget);
    await tester.tap(find.text('Découvrir'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    await open(tester, const UpsellTrackers(count: 3, locked: 0), trialDays: 1);
    expect(find.text('Découvrir'), findsOneWidget, reason: 'never « 1 jours »');
  });

  testWidgets('« Plus tard », the barrier, back: a refusal; taken away by the shell: no answer', (tester) async {
    const due = UpsellTrackers(count: 3, locked: 0);
    await open(tester, due);
    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
    await open(tester, due);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect([result, find.text('Plus tard').evaluate().isEmpty], [false, true]);
    await open(tester, due);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect([result, find.text('Plus tard').evaluate().isEmpty], [false, true]);
    await open(tester, due);
    UpsellDialog.dismiss();
    await tester.pumpAndSettle();
    expect([result, find.text('Plus tard').evaluate().isEmpty], [null, true]);
    UpsellDialog.dismiss(); // nothing open: nothing happens
  });

  testWidgets('read by a screen reader: the title as a header, the two actions as buttons', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, const UpsellYearEnd(year: 2027, days: 33), trialDays: 7);
    expect(tester.getSemantics(find.text('Votre année 2027')), isSemantics(isHeader: true, label: 'Votre année 2027'));
    expect(find.bySemanticsLabel('Essayer 7 jours gratuits'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Essayer 7 jours gratuits')), isSemantics(isButton: true, hasTapAction: true));
    expect(tester.getSemantics(find.bySemanticsLabel('Plus tard')), isSemantics(isButton: true, hasTapAction: true));
    semantics.dispose();
  });

  testWidgets('a small phone, text at 1.3: the card scrolls, both actions stay in view', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, UpsellStatsReady(sommeil, CardId.monthLevel), trialDays: 7, size: const Size(320, 568));
    expect(tester.takeException(), isNull);
    for (final action in ['Essayer 7 jours gratuits', 'Plus tard']) {
      final r = tester.getRect(find.text(action));
      expect(r.top >= 0 && r.bottom <= 568, isTrue, reason: '$action in view: $r');
    }
  });

  testWidgets('landscape, text at 1.3: every reason scrolls in its card, both actions stay in view', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final due in [UpsellStatsReady(sommeil, CardId.monthLevel), UpsellLink(link), const UpsellTrackers(count: 5, locked: 2), const UpsellYearEnd(year: 2027, days: 33)]) {
      await open(tester, due, trialDays: 7, size: const Size(844, 390));
      expect(tester.takeException(), isNull, reason: due.trigger);
      for (final action in ['Essayer 7 jours gratuits', 'Plus tard']) {
        final r = tester.getRect(find.text(action));
        expect(r.top >= 0 && r.bottom <= 390, isTrue, reason: '${due.trigger}: $action in view: $r');
      }
      await tester.tap(find.text('Plus tard'));
      await tester.pumpAndSettle();
    }
  });

  test('the walls the button opens: one per reason, named in the purchase events', () {
    expect(forUpsell(const UpsellTrackers(count: 3, locked: 0)), Wall.upsellTrackers);
    expect(forUpsell(UpsellStatsReady(sommeil, CardId.monthLevel)), Wall.upsellStatsReady);
    expect(forUpsell(UpsellLink(link)), Wall.upsellLinkFound);
    expect(forUpsell(const UpsellYearEnd(year: 2027, days: 33)), Wall.upsellYearEnd);
    expect([for (final w in [Wall.upsellTrackers, Wall.upsellStatsReady, Wall.upsellLinkFound, Wall.upsellYearEnd]) w.event],
        ['upsell_trackers', 'upsell_stats_ready', 'upsell_link_found', 'upsell_year_end']);
    expect([for (final w in [Wall.upsellTrackers, Wall.upsellStatsReady, Wall.upsellLinkFound, Wall.upsellYearEnd]) w.titleKey],
        ['premium.feature.trackers', 'premium.feature.stats', 'premium.feature.stats', 'premium.feature.export']);
    expect(Wall.upsellTrackers.aboutTrackers, isTrue, reason: 'it says the limit too');
    expect([for (final w in Wall.values) if (w.fromPopup) w], [Wall.upsellTrackers, Wall.upsellStatsReady, Wall.upsellLinkFound, Wall.upsellYearEnd]);
    expect('purchase.${Wall.upsellStatsReady.event}.lifetime.pending'.length, lessThanOrEqualTo(64), reason: 'the events\' longest name');
  });

  test('every word of the pop-up in the four languages; « gratuit » only on the trial\'s button', () {
    final keys = [for (final k in LanguageProvider.keysOf(Language.fr)) if (k.startsWith('upsell.')) k];
    expect(keys, hasLength(18));
    for (final lang in Language.values) {
      for (final k in keys) {
        expect(LanguageProvider.textOf(lang, k), isNotNull, reason: '$lang $k');
      }
      for (final k in keys.where((k) => k != 'upsell.try')) {
        expect(LanguageProvider.textOf(lang, k)!.toLowerCase(), isNot(matches(RegExp('gratuit|free|免费|免費'))), reason: '$lang $k');
      }
    }
    expect(LanguageProvider.textOf(Language.zhCN, 'upsell.later'), isNot(contains('您')));
    expect(LanguageProvider.textOf(Language.zhTW, 'upsell.trackers.bodyLocked'), contains('進階版'));
  });
}
