import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/network_gate.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/models/year_cells.dart';
import 'package:dian_dian/providers/auth_provider.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/screens/identity_flow.dart';
import 'package:dian_dian/services/purchase_service.dart';
import 'package:dian_dian/widgets/account_section.dart';
import 'package:dian_dian/widgets/purchase_rows.dart';
import 'package:dian_dian/widgets/top_bar.dart';

import 'auth_fakes.dart';
import 'fake_offers.dart';
import 'fake_rc_sdk.dart';
import 'helpers.dart';
import 'sync_fakes.dart';

const _invisibleKey = 'k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late AuthProvider auth;
  late List<http.Request> sent;
  late int logouts;

  /// The server never answers which devices have the account.
  var devicesHang = false;

  /// The account section of the settings, for an [invisible] or an attached
  /// account, with two trackers and three days coloured. [delete]: how the
  /// server answers the deletion.
  Future<void> pump(WidgetTester tester, {
    required bool invisible,
    bool created = true,
    http.Response Function()? delete,
    List<String> methods = const ['email', 'password'],
    http.Response Function(http.Request)? other,
    PremiumProvider? premium,
  }) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    ignoreOverflowUnderTestFont(tester);
    sent = [];
    logouts = 0;
    final storage = FakeStorage()..values['user'] = 'u1';
    if (invisible) {
      storage.values['key:u1'] = _invisibleKey;
      if (created) storage.values['created:u1'] = 'yes';
    } else {
      storage.values['refresh'] = 'r1';
    }
    final profile = jsonEncode({
      'accessToken': 'a1', 'refreshToken': 'r2', 'userId': 'u1',
      'email': invisible ? null : 'a@b.fr', 'kind': invisible ? 'invisible' : 'attached', 'methods': invisible ? [] : methods,
      'addressProof': invisible ? null : 'code',
    });
    auth = AuthProvider.custom(
      api: ApiService.custom(
        client: MockClient((req) async {
          sent.add(req);
          if (devicesHang && req.url.path == '/api/auth/devices') return Completer<http.Response>().future;
          return switch (req.url.path) {
            '/api/auth/refresh' || '/api/auth/key' => http.Response(profile, 200),
            '/api/auth/account' => delete?.call() ?? http.Response('{"ok":true}', 200),
            '/api/auth/sessions/close-others' => http.Response('{"closed":2}', 200),
            _ => other?.call(req) ?? http.Response('{}', 404),
          };
        }),
        tokens: storage,
        keys: storage,
      ),
      ws: FakeWs(),
      storage: storage,
      copiesOnPhone: storage.copiesOnPhone,
    );
    final pages = PagesProvider(audio: AudioService.silent())
      ..applyPages([PageModel.fromJson(pageJson('p1', title: 'Sport')), PageModel.fromJson(pageJson('p2', title: 'Mood'))]);
    CellModel cell(String page, int day) => CellModel(pageId: page, year: 2026, month: 1, day: day, color: '#AAAAAA', updatedAt: '');
    final cells = CellsProvider(audio: AudioService.silent())
      ..applyCopy({
        'p1': {2025: YearCells.fromList('p1', 2025, [cell('p1', 1)]), 2026: YearCells.fromList('p1', 2026, [cell('p1', 2)])},
        'p2': {2026: YearCells.fromList('p2', 2026, [cell('p2', 3)])},
      });
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: lang),
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: pages),
        ChangeNotifierProvider.value(value: cells),
        ChangeNotifierProvider(create: (_) => premium ?? PremiumProvider()),
      ],
      // The settings' purchase rows (under Premium since 2.0.0) and the account section.
      child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Column(children: [
        PurchaseRows(tile: (label, onTap) => TextButton(onPressed: onTap, child: Text(label))),
        AccountSection(onLogout: () async => logouts++),
      ])))),
    ));
    await tester.pumpAndSettle();
    expect(auth.isAuthenticated, isTrue);
    sent.clear();
  }

  const sentence = 'Sans compte, vos trackers peuvent ne pas vous suivre sur un autre téléphone. «\u00A0Mes données\u00A0» dit ce qu\'il en est.';

  testWidgets('an invisible account: the sentence of case 10, no sign-out, « Supprimer mes données », « Restaurer les achats »', (tester) async {
    await pump(tester, invisible: true);
    expect(find.text(sentence), findsOneWidget);
    expect(find.text('Se déconnecter'), findsNothing);
    expect(find.text('Déconnecter mes autres appareils'), findsNothing);
    expect(find.text('Supprimer mes données'), findsOneWidget);
    expect(find.text('Restaurer les achats'), findsOneWidget);
  });

  /// « Restaurer les achats » with the store saying [storeHas], and the server answering [verified].
  Future<FakeSdk> restoreWith(WidgetTester tester, {required bool invisible, required bool storeHas, required Object verified}) async {
    // French from the start: the providers below read the preferences in their own time.
    SharedPreferences.setMockInitialValues({'app_language': 'fr'});
    final sdk = FakeSdk()..premium = storeHas;
    final premium = PremiumProvider(
      purchases: PurchaseService.custom(sdk: sdk, apiKeyAvailable: true),
      verify: (path) async => verified is Exception ? throw verified : verified as Map<String, dynamic>,
      retryEvery: null,
    );
    await pump(tester, invisible: invisible, premium: premium);
    await premium.onAccount('u1', serverKnows: true);
    await tester.tap(find.text('Restaurer les achats'));
    await tester.pumpAndSettle();
    return sdk;
  }

  testWidgets('case 39: the settings keep the offer\'s line, with its date, and it opens the offer', (tester) async {
    SharedPreferences.setMockInitialValues({'app_language': 'fr'});
    final offers = FakeOffers()
      ..current = {'available': {'trackers': 2, 'points': 3, 'sameName': 0, 'deadline': '2028-03-03T00:00:00.000Z', 'declined': true}, 'movedToAccount': false};
    await pump(tester, invisible: true, premium: PremiumProvider(offers: offers, retryEvery: null));
    expect(find.text("Des trackers d'un autre téléphone sont liés à votre achat · Les reprendre"), findsOneWidget);
    expect(find.text('à reprendre avant le 3 mars 2028'), findsOneWidget);
    await tester.tap(find.text("Des trackers d'un autre téléphone sont liés à votre achat · Les reprendre"));
    await tester.pumpAndSettle();
    expect(find.text('Reprendre mes trackers'), findsOneWidget);
  });

  testWidgets('case 39, second end: the origin got an identity — said once in place of the line', (tester) async {
    SharedPreferences.setMockInitialValues({'app_language': 'fr'});
    final offers = FakeOffers()..current = {'available': null, 'movedToAccount': true};
    await pump(tester, invisible: false, premium: PremiumProvider(offers: offers, retryEvery: null));
    expect(find.text('Les trackers liés à votre achat sont maintenant dans un compte Dian Dian. Connectez-vous-y pour les retrouver.'), findsOneWidget);
    expect(offers.movedSeen, 1, reason: 'said once: the server forgets those offers');
  });

  testWidgets('both at once: the end of one origin is said, and the line of another still offered (review of lot 4, minor 6)', (tester) async {
    SharedPreferences.setMockInitialValues({'app_language': 'fr'});
    final offers = FakeOffers()
      ..current = {'available': {'trackers': 1, 'points': 1, 'sameName': 0, 'deadline': null, 'declined': false}, 'movedToAccount': true};
    await pump(tester, invisible: true, premium: PremiumProvider(offers: offers, retryEvery: null));
    expect(find.text('Les trackers liés à votre achat sont maintenant dans un compte Dian Dian. Connectez-vous-y pour les retrouver.'), findsOneWidget);
    expect(find.text("Des trackers d'un autre téléphone sont liés à votre achat · Les reprendre"), findsOneWidget);
  });

  testWidgets('no offer: no line', (tester) async {
    SharedPreferences.setMockInitialValues({'app_language': 'fr'});
    await pump(tester, invisible: true, premium: PremiumProvider(offers: FakeOffers(), retryEvery: null));
    expect(find.textContaining('Les reprendre'), findsNothing);
  });

  testWidgets('restore, nothing found (case 35): what can and cannot be restored here', (tester) async {
    await restoreWith(tester, invisible: true, storeHas: false, verified: {'checked': true, 'premium': false, 'found': []});
    expect(find.textContaining('Aucun achat en cours trouvé avec ce compte'), findsOneWidget);
  });

  testWidgets('restore, it was on an attached account (case 34): said, with « J\'ai déjà un compte »', (tester) async {
    await restoreWith(tester, invisible: true, storeHas: true, verified: {
      'checked': true, 'premium': true,
      'found': [{'rcId': 'p', 'store': 'apple', 'product': 'x', 'cameFrom': 'attached', 'alreadyOwned': true}],
    });
    expect(find.text('Premium restauré. Cet achat était lié à un compte Dian Dian\u00A0: connectez-vous-y pour retrouver ses trackers.'), findsOneWidget);
    expect(find.text("J'ai déjà un compte"), findsWidgets);
  });

  testWidgets('restore that the store could not make (case 36)', (tester) async {
    SharedPreferences.setMockInitialValues({'app_language': 'fr'});
    final sdk = FakeSdk();
    final premium = PremiumProvider(purchases: PurchaseService.custom(sdk: sdk, apiKeyAvailable: true), verify: (_) async => {'checked': false}, retryEvery: null);
    await pump(tester, invisible: true, premium: premium); // no onAccount: the SDK is not there
    await tester.tap(find.text('Restaurer les achats'));
    await tester.pumpAndSettle();
    expect(find.text('Restauration impossible, réessayez.'), findsOneWidget);
  });

  testWidgets('restore on an attached account whose purchase went elsewhere (35 → 44): « Reprendre mon Premium » takes it back', (tester) async {
    SharedPreferences.setMockInitialValues({'app_language': 'fr'});
    var asked = 0;
    final sdk = FakeSdk();
    final premium = PremiumProvider(
      purchases: PurchaseService.custom(sdk: sdk, apiKeyAvailable: true),
      verify: (_) async => {'checked': true, 'premium': false, 'found': [], 'takeBack': {'store': 'apple'}},
      takeBack: () async {
        asked++;
        return {'ok': true, 'premium': true};
      },
      retryEvery: null,
    );
    await pump(tester, invisible: false, premium: premium);
    await premium.onAccount('u1', serverKnows: true);
    await tester.tap(find.text('Restaurer les achats'));
    await tester.pumpAndSettle();
    expect(find.text('Votre Premium a été restauré sur un autre appareil.'), findsOneWidget);
    await tester.tap(find.text('Reprendre mon Premium'));
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(find.text('Premium repris.'), findsOneWidget);
    expect(premium.isPremium, isTrue);
  });

  testWidgets('an invisible account: « Créer mon compte » and « J\'ai déjà un compte » open their door (case 10, lot 3)', (tester) async {
    await pump(tester, invisible: true);
    expect(find.text("J'ai déjà un compte"), findsOneWidget);
    await tester.tap(find.text('Créer mon compte'));
    await tester.pumpAndSettle();
    expect(find.byType(IdentityFlowScreen), findsOneWidget);
    expect(tester.widget<IdentityFlowScreen>(find.byType(IdentityFlowScreen)).door, IdentityDoor.create);
    await tester.tap(find.byType(BackChevron));
    await tester.pumpAndSettle();
    await tester.tap(find.text("J'ai déjà un compte"));
    await tester.pumpAndSettle();
    expect(tester.widget<IdentityFlowScreen>(find.byType(IdentityFlowScreen)).door, IdentityDoor.signIn);
  });

  testWidgets('an attached account: its address, sign-out, « Déconnecter mes autres appareils », « Supprimer mon compte et mes données »', (tester) async {
    await pump(tester, invisible: false);
    expect(find.text('a@b.fr'), findsOneWidget);
    expect(find.text(sentence), findsNothing);
    expect(find.text('Créer mon compte'), findsNothing);
    expect(find.text("J'ai déjà un compte"), findsNothing);
    expect(find.text('Se déconnecter'), findsOneWidget);
    expect(find.text('Déconnecter mes autres appareils'), findsOneWidget);
    expect(find.text('Supprimer mon compte et mes données'), findsOneWidget);
    expect(find.text('Restaurer les achats'), findsOneWidget);
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(logouts, 1);
  });

  for (final invisible in [true, false]) {
    testWidgets('the confirmation says what goes, with its numbers, and that it goes everywhere (case 65, ${invisible ? 'invisible' : 'attached'})', (tester) async {
      await pump(tester, invisible: invisible);
      await tester.tap(find.text(invisible ? 'Supprimer mes données' : 'Supprimer mon compte et mes données'));
      await tester.pumpAndSettle();
      expect(
        find.text('${invisible ? 'Vos' : 'Votre compte, vos'} 2 trackers et leurs 3 points seront effacés du serveur, de cet appareil, et de tout autre appareil ou sauvegarde qui les contient. Pour vider seulement cet appareil, désinstallez l\'app.'),
        findsOneWidget,
      );
    });
  }

  Future<void> confirmDeletion(WidgetTester tester, {required bool invisible}) async {
    await tester.tap(find.text(invisible ? 'Supprimer mes données' : 'Supprimer mon compte et mes données'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), invisible ? 'DELETE' : 'a@b.fr');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Supprimer').last);
    await tester.pumpAndSettle();
  }

  testWidgets('no answer from the server: « Suppression impossible pour l\'instant, réessayez. », and nothing changes (case 66)', (tester) async {
    await pump(tester, invisible: true, delete: () => http.Response('{"error":"Server error"}', 500));
    await confirmDeletion(tester, invisible: true);
    expect(find.text('Suppression impossible pour l\'instant, réessayez.'), findsOneWidget);
    expect(auth.isAuthenticated, isTrue);
  });

  testWidgets('the deletion is done: the session ends as asked, the copy goes, the data said deleted', (tester) async {
    await pump(tester, invisible: false);
    await confirmDeletion(tester, invisible: false);
    expect(sent.where((r) => r.url.path == '/api/auth/account').single.method, 'DELETE');
    expect(auth.isAuthenticated, isFalse);
    expect(auth.sessionEnded, SessionEnd.deletedHere);
    expect(SessionEnd.deletedHere.keepsCopy, isFalse);
  });

  testWidgets('a retried deletion whose first answer was lost: told deleted, not « deleted on another device » (case 66)', (tester) async {
    await pump(tester, invisible: true, delete: () => http.Response('{"error":"Session ended","code":"account_deleted"}', 401));
    await confirmDeletion(tester, invisible: true);
    expect(auth.isAuthenticated, isFalse);
    expect(auth.sessionEnded, SessionEnd.deletedHere);
  });

  testWidgets('refused because the password changed meanwhile: that reason ends the session, no « réessayez » (review, minor 4)', (tester) async {
    await pump(tester, invisible: false, delete: () => http.Response('{"error":"Session ended","code":"password_changed"}', 401));
    await confirmDeletion(tester, invisible: false);
    expect(auth.isAuthenticated, isFalse);
    expect(auth.sessionEnded, SessionEnd.passwordChanged);
    expect(find.text('Suppression impossible pour l\'instant, réessayez.'), findsNothing);
  });

  testWidgets('an account born here that the server does not have yet is deleted offline, on the phone alone (review, minor 3)', (tester) async {
    await pump(tester, invisible: true, created: false);
    NetworkGate.deviceOffline = () async => true;
    await confirmDeletion(tester, invisible: true);
    expect(sent.where((r) => r.url.path == '/api/auth/account'), isEmpty);
    expect(auth.isAuthenticated, isFalse);
    expect(auth.sessionEnded, SessionEnd.deletedHere);
  });

  testWidgets('offline, the deletion is not begun (H6)', (tester) async {
    await pump(tester, invisible: true);
    NetworkGate.deviceOffline = () async => true;
    await tester.tap(find.text('Supprimer mes données'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(sent.where((r) => r.url.path == '/api/auth/account'), isEmpty);
  });

  testWidgets('« Déconnecter mes autres appareils » asks first, then closes the others and says so (case 52)', (tester) async {
    await pump(tester, invisible: false);
    await tester.tap(find.text('Déconnecter mes autres appareils'));
    await tester.pumpAndSettle();
    expect(sent.where((r) => r.url.path == '/api/auth/sessions/close-others'), isEmpty, reason: 'a confirmation first');
    await tester.tap(find.text('Déconnecter'));
    await tester.pumpAndSettle();
    expect(sent.where((r) => r.url.path == '/api/auth/sessions/close-others'), hasLength(1));
    expect(find.text('Vos autres appareils ont été déconnectés.'), findsOneWidget);
    expect(auth.isAuthenticated, isTrue);
  });

  http.Response account({String email = 'a@b.fr', List<String> methods = const ['email', 'password']}) =>
      http.Response(jsonEncode({'userId': 'u1', 'email': email, 'kind': 'attached', 'methods': methods, 'addressProof': 'code'}), 200);

  testWidgets('« Ajouter un mot de passe »: a code to the address first, then the password (case 75)', (tester) async {
    await pump(tester, invisible: false, methods: const ['email'], other: (req) => switch (req.url.path) {
          '/api/auth/email/code' => http.Response('{"ok":true}', 200),
          '/api/auth/proof' => http.Response('{"proved":"code"}', 200),
          '/api/auth/password' => account(),
          _ => http.Response('{}', 404),
        });
    expect(find.text('Retirer le mot de passe'), findsNothing);
    await tester.tap(find.text('Ajouter un mot de passe'));
    await tester.pumpAndSettle();
    expect(find.text('Nous avons envoyé un code à 6 chiffres à a@b.fr.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('code.field')), '123456');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('password.field')), 'Tigre-du-Bengale-7');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(sent.map((r) => r.url.path), containsAllInOrder(['/api/auth/email/code', '/api/auth/proof', '/api/auth/password']));
    expect(find.text('Mot de passe enregistré.'), findsOneWidget);
  });

  testWidgets('« Changer d\'adresse »: the proof, the new address and its code, « Adresse changée. » (case 77)', (tester) async {
    var taken = false;
    await pump(tester, invisible: false, other: (req) => switch (req.url.path) {
          '/api/auth/email/code' => http.Response('{"ok":true}', 200),
          '/api/auth/proof' => http.Response('{"proved":"code"}', 200),
          '/api/auth/email/change' => taken ? http.Response('{"code":"email_taken"}', 409) : account(email: 'nouveau@b.fr'),
          _ => http.Response('{}', 404),
        });
    Future<void> changeTo(String address) async {
      await tester.tap(find.text('Changer d\'adresse'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('code.field')), '111111');
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('prompt.field')), address);
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('code.field')), '222222');
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
    }
    taken = true;
    await changeTo('pris@b.fr');
    expect(find.text('Cette adresse est déjà utilisée par un autre compte.'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    taken = false;
    await changeTo('nouveau@b.fr');
    expect(find.text('Adresse changée.'), findsOneWidget);
    final change = sent.lastWhere((r) => r.url.path == '/api/auth/email/change');
    expect(jsonDecode(change.body), allOf(containsPair('newEmail', 'nouveau@b.fr'), containsPair('newCode', '222222'), contains('requestId')));
    expect(auth.email, 'nouveau@b.fr');
  });

  /// « Changer d'adresse » to [address], through the proof and the code.
  Future<void> changeAddress(WidgetTester tester, String address) async {
    await tester.tap(find.text('Changer d\'adresse'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('code.field')), '111111');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('prompt.field')), address);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('code.field')), '222222');
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
  }

  testWidgets('case 77, the address of an empty account: it is replaced, and said so (lot 3)', (tester) async {
    await pump(tester, invisible: false, other: (req) => switch (req.url.path) {
          '/api/auth/email/code' => http.Response('{"ok":true}', 200),
          '/api/auth/proof' => http.Response('{"proved":"code"}', 200),
          '/api/auth/email/change' => http.Response(jsonEncode({...jsonDecode(account(email: 'vide@b.fr').body) as Map, 'replaced': true}), 200),
          _ => http.Response('{}', 404),
        });
    await changeAddress(tester, 'vide@b.fr');
    expect(find.text('Adresse changée. Un compte vide existait à cette adresse\u00A0: il a été remplacé.'), findsOneWidget);
    expect(auth.email, 'vide@b.fr');
  });

  testWidgets('case 77, the address of an account with data: « Ce compte existe déjà », then « Réunir » (lot 3)', (tester) async {
    const token = 'merge-token-0123456789abcdef';
    await pump(tester, invisible: false, other: (req) => switch (req.url.path) {
          '/api/auth/email/code' => http.Response('{"ok":true}', 200),
          '/api/auth/proof' => http.Response('{"proved":"code"}', 200),
          '/api/auth/email/change' => http.Response(jsonEncode({'code': 'account_exists', 'token': token, 'passwordNotice': false, 'maskedEmail': 'p•••@b.fr'}), 409,
              headers: {'content-type': 'application/json; charset=utf-8'}),
          '/api/auth/join/preview' => http.Response(jsonEncode({
              'phone': {'trackers': 1, 'points': 5, 'premium': false}, 'account': {'trackers': 2, 'points': 3},
              'added': 1, 'identical': 0, 'sameName': 0, 'emptyNotKept': false, 'overFree': false, 'settingsDiffer': false, 'merge': true,
            }), 200),
          '/api/auth/merge' => http.Response(jsonEncode({...jsonDecode(account(email: 'plein@b.fr').body) as Map, 'added': 1}), 200),
          _ => http.Response('{}', 404),
        });
    await changeAddress(tester, 'plein@b.fr');
    expect(find.text('Ce compte existe déjà'), findsOneWidget);
    expect(find.text('À cette adresse'), findsOneWidget);
    expect(find.text('1 tracker · 5 points'), findsOneWidget);
    expect(find.text('Dans votre compte'), findsOneWidget);
    expect(find.text('2 trackers · 3 points'), findsOneWidget);
    expect(find.text("Le tracker de ce compte sera ajouté au vôtre. Rien n'est effacé."), findsOneWidget);
    expect(auth.email, 'a@b.fr', reason: 'nothing changed before « Réunir »');
    await tester.tap(find.text('Réunir'));
    await tester.pumpAndSettle();
    final merge = sent.lastWhere((r) => r.url.path == '/api/auth/merge');
    expect(jsonDecode(merge.body), allOf(containsPair('token', token), contains('requestId')));
    expect(find.text('Adresse changée. 1 tracker ajouté à votre compte.'), findsOneWidget);
    expect(auth.email, 'plein@b.fr');
  });

  group('« Mes données » (chantier 9, lot 5, case 79)', () {
    http.Response devices(http.Request req) => req.url.path == '/api/auth/devices'
        ? http.Response(jsonEncode({'devices': [
            {'current': true, 'device': 'iphone', 'lastSeenAt': DateTime.now().toUtc().toIso8601String()},
            {'current': false, 'device': 'ipad', 'lastSeenAt': DateTime.now().subtract(const Duration(days: 1)).toUtc().toIso8601String()},
          ]}), 200)
        : http.Response('{}', 404);

    setUp(() => ApiService.device = 'iphone');
    tearDown(() => ApiService.device = null);

    testWidgets('in the settings of an account without identity: its three parts, as the spec draws them', (tester) async {
      SharedPreferences.setMockInitialValues({'app_language': 'fr'});
      await pump(tester, invisible: true, other: devices);
      await tester.tap(find.text('Mes données'));
      await tester.pumpAndSettle();
      for (final text in [
        'Où elles sont', 'Sur cet iPhone', 'oui', 'Sur le serveur', 'à jour', 'Compte', 'sans compte',
        'Mes appareils', 'Cet iPhone', 'iPad', 'ouvert hier',
        'Si je change de téléphone', 'Avec un compte', 'tout revient, iPhone ou Android', 'Vers un autre iPhone', 'Vers un Android', 'il faut un compte',
      ]) {
        expect(find.text(text), findsWidgets, reason: text);
      }
      expect(find.textContaining("L'app ne peut pas le vérifier."), findsOneWidget);
      expect(find.text('Premium'), findsNothing, reason: 'no purchase: no Premium line');
      expect(find.text('Créer mon compte'), findsOneWidget, reason: 'the button of « Avec un compte »');
    });

    testWidgets('in the settings of an account with an identity too: one sentence for a change of phone', (tester) async {
      SharedPreferences.setMockInitialValues({'app_language': 'fr'});
      await pump(tester, invisible: false, other: devices);
      await tester.tap(find.text('Mes données'));
      await tester.pumpAndSettle();
      expect(find.text('a@b.fr'), findsWidgets);
      expect(find.text('Connectez-vous sur le nouveau téléphone\u00A0: tout revient, iPhone ou Android.'), findsOneWidget);
      expect(find.text('Vers un autre iPhone'), findsNothing);
    });

    testWidgets('the server cannot say which devices opened the account: that part is not shown', (tester) async {
      SharedPreferences.setMockInitialValues({'app_language': 'fr'});
      await pump(tester, invisible: true);
      await tester.tap(find.text('Mes données'));
      await tester.pumpAndSettle();
      expect(find.text('Mes appareils'), findsNothing);
      expect(find.text('Où elles sont'), findsOneWidget);
    });
  });

  group('an invisible account open on two devices (chantier 9, lot 5, case 55)', () {
    http.Response devices(int n) => http.Response(jsonEncode({'devices': [for (var i = 0; i < n; i++) {'current': i == 0, 'device': 'iphone', 'lastSeenAt': '2026-06-10T10:00:00.000Z'}]}), 200);

    testWidgets('« Supprimer mes données » says it: the data will be erased there too', (tester) async {
      SharedPreferences.setMockInitialValues({'app_language': 'fr'});
      await pump(tester, invisible: true, other: (req) => req.url.path == '/api/auth/devices' ? devices(2) : http.Response('{}', 404));
      await tester.tap(find.text('Supprimer mes données'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ces données sont aussi ouvertes sur un autre appareil\u00A0: elles y seront effacées aussi.'), findsOneWidget);
    });

    // Review of lot 5, M18: the confirmation waited for the server's list
    // of devices, with nothing on screen — up to the request's own timeout.
    testWidgets('a server slow to say which devices have the account: the confirmation opens all the same, without the sentence', (tester) async {
      SharedPreferences.setMockInitialValues({'app_language': 'fr'});
      await pump(tester, invisible: true, other: (req) => http.Response('{}', 404));
      devicesHang = true; // the server never says
      addTearDown(() => devicesHang = false);
      await tester.tap(find.text('Supprimer mes données'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50)); // what comes before the question is asked
      }
      await tester.pump(const Duration(seconds: 2)); // the question is given up
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100)); // the window opens
      }
      expect(find.text('Tapez DELETE pour confirmer'), findsOneWidget);
      expect(find.textContaining('aussi ouvertes sur un autre appareil'), findsNothing);
      await tester.pump(const Duration(seconds: 30)); // the request gives up on its own, later
    });

    testWidgets('…and not on a single device, nor for an account with an identity', (tester) async {
      SharedPreferences.setMockInitialValues({'app_language': 'fr'});
      await pump(tester, invisible: true, other: (req) => req.url.path == '/api/auth/devices' ? devices(1) : http.Response('{}', 404));
      await tester.tap(find.text('Supprimer mes données'));
      await tester.pumpAndSettle();
      expect(find.textContaining('aussi ouvertes sur un autre appareil'), findsNothing);
    });
  });
}
