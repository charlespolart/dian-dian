import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:dian_dian/data/network_gate.dart';
import 'package:dian_dian/providers/auth_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/widgets/connection_needed_dialog.dart';

import 'auth_fakes.dart';
import 'sync_fakes.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NetworkGate.deviceOffline = () async => false;
    NetworkGate.serverReachable = null;
  });

  test('a phone without a network is offline, without asking the server', () async {
    var asked = false;
    NetworkGate.deviceOffline = () async => true;
    NetworkGate.serverReachable = () async => asked = true;
    expect(await NetworkGate.isOffline(), isTrue);
    expect(asked, isFalse);
  });

  test('with a network, the session decides: a server that does not answer is offline too (H16)', () async {
    NetworkGate.serverReachable = () async => false;
    expect(await NetworkGate.isOffline(), isTrue);
    NetworkGate.serverReachable = () async => true;
    expect(await NetworkGate.isOffline(), isFalse);
    NetworkGate.serverReachable = null;
    expect(await NetworkGate.isOffline(), isFalse, reason: 'no session (login screen): the gesture tries');
  });

  Future<bool?> tap(WidgetTester tester) async {
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    bool? blocked;
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: lang,
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => blocked = await ConnectionNeededDialog.blockIfOffline(context),
            child: const Text('buy'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('buy'));
    await tester.pumpAndSettle();
    return blocked;
  }

  testWidgets('H6: offline, a gesture that needs the server is not started, and the app says why', (tester) async {
    NetworkGate.deviceOffline = () async => true;
    await tap(tester);
    expect(find.text('Il faut une connexion'), findsOneWidget);
    expect(
      find.text("Acheter ou restaurer Premium, créer un compte, s'y connecter et supprimer ses données demandent du réseau. Vos trackers restent utilisables."),
      findsOneWidget,
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  });

  // Review of lot 5, I10: the app is open on a copy without its key, and the
  // gesture makes the server say what became of its account — it has an
  // identity now. The copy's session ends there: the gesture must not go on
  // over the welcome screen.
  testWidgets('a gesture on a copy whose account turns out to have an identity: not started, and no « Il faut une connexion »', (tester) async {
    const origin = '11111111-1111-4111-8111-111111111111';
    SharedPreferences.setMockInitialValues({'current_account': origin});
    var online = false;
    final storage = FakeStorage();
    final auth = AuthProvider.custom(
      api: ApiService.custom(
        client: MockClient((req) async {
          if (!online) throw http.ClientException('no network');
          return http.Response(jsonEncode({'state': 'attached'}), 200);
        }),
        tokens: storage,
        keys: storage,
      ),
      ws: FakeWs(),
      storage: storage,
      copiesOnPhone: () async => {origin},
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect([auth.isAuthenticated, auth.copyOnly], [true, true]);
    online = true;
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    bool? blocked;
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: lang), ChangeNotifierProvider.value(value: auth)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => blocked = await ConnectionNeededDialog.blockIfOffline(context),
            child: const Text('buy'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('buy'));
    await tester.pumpAndSettle();
    expect([auth.isAuthenticated, auth.copyOnly, auth.sessionEnded], [false, false, SessionEnd.copyOfAccount]);
    expect(blocked, isTrue, reason: 'there is no session to buy, restore or create an account in');
    expect(find.text('Il faut une connexion'), findsNothing, reason: 'the end of the copy says why, on its own');
  });

  testWidgets('online, the gesture goes ahead without a word', (tester) async {
    expect(await tap(tester), isFalse);
    expect(find.text('Il faut une connexion'), findsNothing);
  });

  test('the texts exist in the four languages', () {
    for (final key in ['net.required.title', 'net.required.body', 'net.purchaseLater']) {
      for (final lang in Language.values) {
        expect(LanguageProvider.translationFor(lang, key), isNotNull, reason: '$key in ${lang.name}');
      }
    }
  });
}
