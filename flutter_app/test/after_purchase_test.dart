import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/screens/after_purchase_screen.dart';
import 'package:dian_dian/screens/identity_flow.dart';

import 'helpers.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const sentence = "Votre Premium est actif. Créez votre compte pour retrouver vos points et votre Premium sur un autre téléphone, y compris d'iPhone à Android. Avec un compte, vous seul ouvrez vos trackers.";

  /// The list, and a button that runs [after] as the paywall does after a purchase.
  Future<List<String>> pump(WidgetTester tester, String key) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    ignoreOverflowUnderTestFont(tester);
    final events = <String>[];
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: lang,
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => AfterPurchase.maybeShow(context, purchaseKey: key, track: events.add, onExists: (_, _) async {}),
            child: const Text('bought'),
          ),
        ),
      ),
    ));
    return events;
  }

  testWidgets('case 12: a full screen, the three identity buttons and « Plus tard »', (tester) async {
    final events = await pump(tester, 'pur1');
    await tester.tap(find.text('bought'));
    await tester.pumpAndSettle();
    expect(find.text(sentence), findsOneWidget);
    expect(find.byType(IdentityFlowScreen), findsOneWidget);
    expect(find.text('Plus tard'), findsOneWidget);
    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    expect(find.text(sentence), findsNothing);
    expect(events, ['after_purchase.shown', 'after_purchase.later']);
  });

  testWidgets('once per purchase: the same purchase never shows it again, another one does', (tester) async {
    final events = await pump(tester, 'pur1');
    await tester.tap(find.text('bought'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('bought'));
    await tester.pumpAndSettle();
    expect(find.text(sentence), findsNothing, reason: 'the same purchase');
    expect(events, ['after_purchase.shown', 'after_purchase.later']);
  });

  testWidgets('no purchase key: shown (the server could not say which purchase it is)', (tester) async {
    await pump(tester, '');
    await tester.tap(find.text('bought'));
    await tester.pumpAndSettle();
    expect(find.text(sentence), findsOneWidget);
  });
}
