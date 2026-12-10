import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/widgets/health_consent_dialog.dart';

// Open points, 2026-12-08: the consent asked before a Cycle tracker is made
// (register, fiche 3; GDPR art. 9(2)(a) and 7).

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<bool?> ask(WidgetTester tester, Language language, {String? tap}) async {
    final lang = LanguageProvider();
    await tester.runAsync(() => lang.setLang(language));
    bool? answer;
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: lang,
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(onPressed: () async => answer = await HealthConsentDialog.show(context), child: const Text('open')),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    if (tap != null) {
      await tester.tap(find.byKey(Key(tap)));
      await tester.pumpAndSettle();
    }
    return answer;
  }

  testWidgets('it says what is kept, why, where, that it is never shared, how to withdraw, what a refusal changes, and asks', (tester) async {
    await ask(tester, Language.fr);
    expect(find.text('Données de santé'), findsOneWidget);
    final body = tester.widget<Text>(find.byKey(const Key('healthConsent.body'))).data!;
    for (final part in ['les jours de vos règles et leur intensité', 'avec ou sans compte', 'jamais pour la publicité', 'en supprimant le tracker',
        'rien d\'autre ne change', 'moins de 15 ans']) {
      expect(body, contains(part), reason: part);
    }
    expect(find.text('Acceptez-vous que Dian Dian garde ces données\u00A0?'), findsOneWidget);
    // On the smallest screen the question stays with its answers, the body scrolling above them.
    tester.view.physicalSize = const Size(320, 568) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    final question = tester.getRect(find.byKey(const Key('healthConsent.question')));
    expect(question.bottom, lessThan(tester.getRect(find.byKey(const Key('healthConsent.accept'))).top + 60));
    expect(question.top, greaterThanOrEqualTo(0));
    expect(question.bottom, lessThanOrEqualTo(568));
    expect(find.text('Politique de confidentialité'), findsOneWidget);
    expect([find.text('Annuler'), find.text('J\'accepte')].map((f) => f.evaluate().length), [1, 1]);
  });

  testWidgets('« J\'accepte » alone says yes; « Annuler » and a tap outside say no', (tester) async {
    expect(await ask(tester, Language.en, tap: 'healthConsent.accept'), isTrue);
    expect(await ask(tester, Language.en, tap: 'healthConsent.cancel'), isFalse);
    await ask(tester, Language.en);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Health data'), findsNothing);
  });

  // Final review, M6: the smallest screen, in each language — the question and both answers in
  // view, the body scrolling above them, nothing overflowing.
  for (final language in Language.values) {
    testWidgets('on a 320 × 568 screen in ${language.name}: the question and both answers in view, nothing overflows', (tester) async {
      tester.view.physicalSize = const Size(320, 568) * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await ask(tester, language);
      expect(tester.takeException(), isNull);
      const screen = Rect.fromLTWH(0, 0, 320, 568);
      final question = tester.getRect(find.byKey(const Key('healthConsent.question')));
      for (final key in ['healthConsent.question', 'healthConsent.cancel', 'healthConsent.accept']) {
        final rect = tester.getRect(find.byKey(Key(key)));
        expect(screen.contains(rect.topLeft) && screen.contains(rect.bottomRight - const Offset(0.01, 0.01)), isTrue, reason: '$key at $rect');
      }
      expect(question.bottom, lessThan(tester.getRect(find.byKey(const Key('healthConsent.accept'))).top + 60), reason: 'the question with its answers');
      expect(find.ancestor(of: find.byKey(const Key('healthConsent.body')), matching: find.byType(Scrollable)), findsWidgets, reason: 'the body scrolls');
    });
  }

  testWidgets('the four languages say it', (tester) async {
    const keys = ['healthConsent.title', 'healthConsent.body', 'healthConsent.question', 'healthConsent.policy', 'healthConsent.accept'];
    for (final l in Language.values) {
      for (final k in keys) {
        expect(LanguageProvider.translationFor(l, k), isNotNull, reason: '${l.name} $k');
      }
      expect(LanguageProvider.translationFor(l, 'healthConsent.body'), contains('15'), reason: '${l.name}: the minors\' line');
    }
    expect(LanguageProvider.translationFor(Language.zhCN, 'healthConsent.body'), contains('你'), reason: 'the app\'s Chinese says 你');
  });
}
