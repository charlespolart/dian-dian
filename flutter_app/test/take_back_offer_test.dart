import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/screens/take_back_offer_screen.dart';
import 'fake_offers.dart';
import 'helpers.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'app_language': 'fr'}));

  const summary = {'trackers': 2, 'points': 3, 'sameName': 1, 'deadline': null, 'declined': false};

  Future<(FakeOffers, List<String>)> open(WidgetTester tester, {Map<String, dynamic> offer = summary}) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    ignoreOverflowUnderTestFont(tester);
    final offers = FakeOffers();
    final events = <String>[];
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: lang,
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => TakeBackOffer.show(context, offer, offers: offers, track: events.add),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return (offers, events);
  }

  testWidgets('case 37: where the trackers come from, how many, what a copy does, and the same names said', (tester) async {
    final (_, events) = await open(tester);
    expect(find.text('Premium restauré'), findsOneWidget);
    expect(find.text("Cet achat vient d'un autre téléphone, utilisé sans compte\u00A0:"), findsOneWidget);
    expect(find.text('2 trackers · 3 points'), findsOneWidget);
    expect(find.text("En reprendre une copie ici\u00A0? Elle s'ajoute aux trackers de ce téléphone, rien n'est effacé. L'autre téléphone garde les siens."), findsOneWidget);
    expect(find.text("1 d'entre eux porte le nom d'un tracker que vous avez déjà\u00A0: vous aurez les deux."), findsOneWidget);
    expect(events, ['offer.shown']);
  });

  testWidgets('case 38: « Reprendre mes trackers » copies them: « 2 trackers repris. »', (tester) async {
    final (offers, events) = await open(tester);
    await tester.tap(find.text('Reprendre mes trackers'));
    await tester.pumpAndSettle();
    expect(offers.takes, hasLength(1));
    expect(find.text('2 trackers repris.'), findsOneWidget);
    expect(events, ['offer.shown', 'offer.accepted']);
  });

  testWidgets('a take-back whose answer was lost is asked again as the same request', (tester) async {
    final (offers, _) = await open(tester);
    offers.takeAnswer = Exception('offline');
    await tester.tap(find.text('Reprendre mes trackers'));
    await tester.pumpAndSettle();
    expect(find.text('Reprendre mes trackers'), findsOneWidget, reason: 'the offer stays');
    await tester.tap(find.text('OK')); // the network message
    await tester.pumpAndSettle();
    offers.takeAnswer = 2;
    await tester.tap(find.text('Reprendre mes trackers'));
    await tester.pumpAndSettle();
    expect(offers.takes, hasLength(2));
    expect(offers.takes.toSet(), hasLength(1), reason: 'one request: never copied twice');
  });

  testWidgets('nothing left when accepted (taken from another phone meanwhile): no « 0 trackers repris. » (review of lot 4, minor 11)', (tester) async {
    final (offers, _) = await open(tester);
    offers.takeAnswer = 0;
    await tester.tap(find.text('Reprendre mes trackers'));
    await tester.pumpAndSettle();
    expect(find.textContaining('repris'), findsNothing);
    expect(find.text('Reprendre mes trackers'), findsNothing, reason: 'the offer closed');
  });

  testWidgets('case 39: « Non, Premium seulement » copies nothing and keeps the offer for the settings', (tester) async {
    final (offers, events) = await open(tester);
    await tester.tap(find.text('Non, Premium seulement'));
    await tester.pumpAndSettle();
    expect([offers.declines, offers.takes], [1, <String>[]]);
    expect(events, ['offer.shown', 'offer.declined']);
  });
}
