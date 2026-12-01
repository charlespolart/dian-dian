import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/widgets/no_account_premium_line.dart';

import 'helpers.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'app_language': 'fr'}));

  Future<int> pump(WidgetTester tester, {required bool invisible, required bool paid}) async {
    ignoreOverflowUnderTestFont(tester);
    var opened = 0;
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: lang,
      child: MaterialApp(home: Scaffold(body: NoAccountPremiumLine(invisible: invisible, paid: paid, onCreate: () => opened++))),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(NoAccountPremiumLine));
    return opened;
  }

  testWidgets('case 13: a payer without an account sees a discreet line that opens « Créer mon compte »', (tester) async {
    final opened = await pump(tester, invisible: true, paid: true);
    expect(find.text('Premium actif sans compte · Créer mon compte'), findsOneWidget);
    expect(opened, 1);
  });

  testWidgets('gone once the account is attached or the purchase is over', (tester) async {
    await pump(tester, invisible: false, paid: true);
    expect(find.text('Premium actif sans compte · Créer mon compte'), findsNothing);
    await pump(tester, invisible: true, paid: false);
    expect(find.text('Premium actif sans compte · Créer mon compte'), findsNothing);
  });
}
