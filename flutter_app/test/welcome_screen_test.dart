import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/network_gate.dart';
import 'package:dian_dian/providers/auth_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/screens/welcome_screen.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/widgets/oauth_buttons.dart';

import 'auth_fakes.dart';
import 'sync_fakes.dart';

/// Apple's and Google's windows, closed by the person (case 4) or failing.
class FakeWindows implements IdentityWindows {
  int opened = 0;
  Object? failure;
  @override
  Future<String?> apple() async {
    opened++;
    if (failure != null) throw failure!;
    return null;
  }

  @override
  Future<String?> google() => apple();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // The buttons' font, in place of the test font whose every glyph is a
  // square: a proportional one from the app's assets, present on any
  // machine, whose labels measure as in the iPhone's system font (the
  // longest, 244 points against 245 at full size).
  setUpAll(() async {
    final loader = FontLoader('.SF Pro Text')
      ..addFont(Future.value(ByteData.view(Uint8List.fromList(File('assets/fonts/DotGothic16-Regular.ttf').readAsBytesSync()).buffer)));
    await loader.load();
  });

  late AuthProvider auth;
  late ApiService authApi;
  late FakeStorage storage;
  late int emails;

  /// [seed]: what the phone's secure storage holds before the app starts.
  Future<void> pump(WidgetTester tester, {IdentityWindows windows = const IdentityWindows(), http.Client? client, void Function(FakeStorage)? seed}) async {
    emails = 0;
    storage = FakeStorage();
    seed?.call(storage);
    authApi = ApiService.custom(client: client ?? MockClient((req) async => throw http.ClientException('no network')), tokens: storage, keys: storage);
    auth = AuthProvider.custom(
      api: authApi,
      ws: FakeWs(),
      storage: storage,
      copiesOnPhone: storage.copiesOnPhone,
    );
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: lang),
        ChangeNotifierProvider.value(value: auth),
      ],
      child: MaterialApp(home: WelcomeScreen(onEmail: () => emails++, windows: windows)),
    ));
    await tester.pumpAndSettle();
  }

  const keys = ['welcome.apple', 'welcome.google', 'welcome.email', 'welcome.noAccount'];

  testWidgets('four buttons of the same size, and the sentence below (iPhone)', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await pump(tester);
      final sizes = [for (final k in keys) tester.getSize(find.byKey(ValueKey(k)))];
      expect(sizes.toSet(), hasLength(1), reason: '$sizes');
      for (final label in ['Continuer avec Apple', 'Continuer avec Google', 'Continuer avec un e-mail', 'Continuer sans compte']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text("Avec un compte, vous retrouvez vos points sur un autre téléphone. Sans compte, ils restent liés à cette installation de l'app."), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final language in Language.values) {
    testWidgets('a narrow phone (${language.name}): every label shows whole, all four in one size, not small', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(360 * 3, 640 * 3);
      tester.view.devicePixelRatio = 3;
      try {
        await pump(tester);
        final lang = tester.element(find.byType(WelcomeScreen)).read<LanguageProvider>();
        await lang.setLang(language);
        await tester.pumpAndSettle();
        final sizes = <double?>{};
        for (final k in keys) {
          final label = find.descendant(of: find.byKey(ValueKey(k)), matching: find.text(lang.t(k)));
          final paragraph = tester.renderObject<RenderParagraph>(label);
          expect(paragraph.didExceedMaxLines, isFalse, reason: '$k is cut');
          sizes.add(paragraph.text.style?.fontSize);
        }
        expect(sizes, hasLength(1), reason: 'the same weight for the four: $sizes');
        expect(sizes.single, greaterThanOrEqualTo(16), reason: '« Continuer sans compte » never small (an anti-goal of the spec)');
      } finally {
        debugDefaultTargetPlatformOverride = null;
        tester.view.reset();
      }
    });
  }

  testWidgets('Apple only on the iPhone', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await pump(tester);
      expect(find.byKey(const ValueKey('welcome.apple')), findsNothing);
      expect(find.byKey(const ValueKey('welcome.google')), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('« Continuer sans compte » enters at once, offline too (cases 1 and 5)', (tester) async {
    NetworkGate.deviceOffline = () async => true;
    await pump(tester);
    await tester.tap(find.text('Continuer sans compte'));
    await tester.pumpAndSettle();
    expect(auth.isAuthenticated, isTrue);
    expect(auth.isNewAccount, isTrue);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('offline, Apple, Google and e-mail say a connection is needed, and that one can start without an account (case 5)', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      NetworkGate.deviceOffline = () async => true;
      final windows = FakeWindows();
      await pump(tester, windows: windows);
      for (final k in ['welcome.apple', 'welcome.google', 'welcome.email']) {
        await tester.tap(find.byKey(ValueKey(k)));
        await tester.pumpAndSettle();
        expect(find.text('Il faut une connexion pour se connecter à un compte. Vous pouvez commencer sans compte et le créer plus tard.'), findsOneWidget, reason: k);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }
      expect(windows.opened, 0);
      expect(emails, 0);
      expect(auth.isAuthenticated, isFalse);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('online, « Continuer avec un e-mail » opens the e-mail screen', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Continuer avec un e-mail'));
    await tester.pumpAndSettle();
    expect(emails, 1);
  });

  testWidgets('an Apple or Google window closed by the person: back to the welcome screen, no message (case 4)', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final windows = FakeWindows();
      await pump(tester, windows: windows);
      for (final k in ['welcome.apple', 'welcome.google']) {
        await tester.tap(find.byKey(ValueKey(k)));
        await tester.pumpAndSettle();
      }
      expect(windows.opened, 2);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byKey(const ValueKey('welcome.error')), findsNothing);
      expect(auth.isAuthenticated, isFalse);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Apple on an address that has an account: the code sent there links it; « Annuler » creates nothing (case 24)', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      final sent = <String>[];
      final client = MockClient((req) async {
        sent.add(req.url.path);
        return switch (req.url.path) {
          '/api/auth/oauth' => http.Response(jsonEncode({'code': 'email_taken', 'maskedEmail': 'm•••@exemple.fr', 'codeSent': true}), 409,
              headers: {'content-type': 'application/json; charset=utf-8'}),
          '/api/auth/oauth/link' => http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r1', 'userId': 'u1', 'email': 'moi@exemple.fr', 'kind': 'attached', 'methods': ['email', 'apple'], 'passwordNotice': false}), 200),
          _ => http.Response('{}', 401),
        };
      });
      await pump(tester, windows: TokenWindows(), client: client);
      await tester.tap(find.byKey(const ValueKey('welcome.apple')));
      await tester.pumpAndSettle();
      expect(find.text('Cette adresse a déjà un compte. Pour y relier Apple, saisissez le code que nous venons d\'envoyer à m•••@exemple.fr.'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(sent.where((p) => p == '/api/auth/oauth/link'), isEmpty);
      expect(auth.isAuthenticated, isFalse);

      await tester.tap(find.byKey(const ValueKey('welcome.apple')));
      await tester.pumpAndSettle();
      // « Renvoyer le code » after 30 seconds asks Apple's identity again with `link` (review, M11).
      await tester.pump(const Duration(seconds: 31));
      await tester.tap(find.text('Renvoyer le code'));
      await tester.pumpAndSettle();
      expect(sent.where((p) => p == '/api/auth/oauth'), hasLength(3), reason: 'two taps, one resend');
      await tester.enterText(find.byKey(const ValueKey('code.field')), '123456');
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(sent.last, '/api/auth/oauth/link');
      expect(auth.isAuthenticated, isTrue);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  group('what was found on the phone (chantier 9, lot 5, case 80)', () {
    const k1 = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
    const k2 = 'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';
    final yesterday = DateTime.now().subtract(const Duration(days: 1)).toUtc().toIso8601String();
    Map<String, dynamic> invisible(String id, {int trackers = 3, int points = 210, String? lastDevice}) =>
        {'state': 'invisible', 'id': id, 'trackers': trackers, 'points': points, 'lastSeenAt': yesterday, 'lastDevice': lastDevice};
    late List<http.Request> asked;

    /// A server that answers the peek with [answers] (in the order asked) and opens any key.
    http.Client server(List<Map<String, dynamic>> answers) => MockClient((req) async {
          asked.add(req);
          return switch (req.url.path) {
            '/api/auth/keys/peek' => http.Response(jsonEncode({'keys': answers}), 200),
            '/api/auth/key' => http.Response(
                jsonEncode({'accessToken': 'a', 'refreshToken': 'r', 'userId': (jsonDecode(req.body) as Map)['id'], 'kind': 'invisible', 'methods': <String>[], 'email': null}), 200),
            _ => http.Response('{"error":"no route"}', 404),
          };
        });
    setUp(() => asked = []);

    testWidgets('a key in this device\'s entry: the spec\'s sentence above the four buttons, with « Les retrouver ici »', (tester) async {
      await pump(tester, client: server([invisible('u1')]), seed: (s) => s.values['key:u1'] = k1);
      expect(find.text('Des trackers ont déjà été utilisés sur cet appareil\u00A0: 3 trackers · 210 points, ouverts hier.'), findsOneWidget);
      expect(find.text('Les retrouver ici'), findsOneWidget);
      expect(find.text('Continuer sans compte'), findsOneWidget, reason: 'the four buttons are always there (case 81)');
      expect(auth.isAuthenticated, isFalse, reason: 'finding a key never enters by itself (principle 7)');
      expect(asked.map((r) => r.url.path), ['/api/auth/keys/peek']);
      expect(jsonDecode(asked.single.body), {'keys': [{'id': 'u1', 'key': k1}]});
    });

    testWidgets('« Les retrouver ici »: the trackers are found here — opened by the key, which is now this phone\'s too', (tester) async {
      await pump(tester, client: server([invisible('u1', lastDevice: 'iphone')]), seed: (s) => s.values['synced:u1'] = k1);
      expect(find.text("Des trackers d'un autre de vos appareils Apple ont été retrouvés\u00A0: 3 trackers · 210 points, ouverts hier sur un iPhone."), findsOneWidget);
      await tester.tap(find.text('Les retrouver ici'));
      await tester.pumpAndSettle();
      expect([auth.isAuthenticated, auth.userId, auth.isInvisible], [true, 'u1', true]);
      expect(jsonDecode(asked.last.body), {'id': 'u1', 'key': k1, 'found': 'synced'});
      expect([storage.values['user'], storage.values['key:u1'], storage.values['created:u1']], ['u1', k1, 'yes']);
      expect((await SharedPreferences.getInstance()).getString('current_account'), 'u1');
    });

    testWidgets('several keys: each its line and its button', (tester) async {
      await pump(tester, client: server([invisible('u1'), invisible('u2', trackers: 1, points: 1)]), seed: (s) => s.values.addAll({'key:u1': k1, 'synced:u2': k2}));
      expect(find.text('Les retrouver ici'), findsNWidgets(2));
      expect(find.textContaining('1 tracker · 1 point'), findsOneWidget);
      await tester.tap(find.text('Les retrouver ici').last);
      await tester.pumpAndSettle();
      expect(auth.userId, 'u2');
    });

    testWidgets('without a network: the sentence without its figures, and the button says a connection is needed', (tester) async {
      await pump(tester, seed: (s) => s.values['key:u1'] = k1);
      expect(find.text('Des trackers ont déjà été utilisés sur cet appareil.'), findsOneWidget);
      await tester.tap(find.text('Les retrouver ici'));
      await tester.pumpAndSettle();
      expect(find.text('Il faut une connexion pour les retrouver.'), findsOneWidget);
      expect(auth.isAuthenticated, isFalse);
    });

    // Review of lot 5, M4: a refusal is not a missing network.
    testWidgets('the key was spent since the screen looked (its account got an identity): the screen looks again and says that — not « Il faut une connexion »', (tester) async {
      var peeks = 0;
      final client = MockClient((req) async {
        asked.add(req);
        return switch (req.url.path) {
          '/api/auth/keys/peek' => http.Response(jsonEncode({'keys': [peeks++ == 0 ? invisible('u1') : {'state': 'attached'}]}), 200),
          '/api/auth/key' => http.Response('{"error":"x","code":"identity_added"}', 401),
          _ => http.Response('{"error":"no route"}', 404),
        };
      });
      await pump(tester, client: client, seed: (s) => s.values['key:u1'] = k1);
      await tester.tap(find.text('Les retrouver ici'));
      await tester.pumpAndSettle();
      expect(find.text('Il faut une connexion pour les retrouver.'), findsNothing);
      expect(find.text('Des trackers utilisés sur cet appareil sont maintenant dans un compte. Connectez-vous pour les retrouver.'), findsOneWidget);
      expect(find.text('Les retrouver ici'), findsNothing);
      expect(peeks, 2);
    });

    testWidgets('…and too many tries are said as such: « Connexion impossible, réessayez »', (tester) async {
      final client = MockClient((req) async {
        asked.add(req);
        return switch (req.url.path) {
          '/api/auth/keys/peek' => http.Response(jsonEncode({'keys': [invisible('u1')]}), 200),
          '/api/auth/key' => http.Response('{"error":"Too many attempts"}', 429),
          _ => http.Response('{"error":"no route"}', 404),
        };
      });
      await pump(tester, client: client, seed: (s) => s.values['key:u1'] = k1);
      await tester.tap(find.text('Les retrouver ici'));
      await tester.pumpAndSettle();
      expect(find.text('Connexion impossible, réessayez'), findsOneWidget);
      expect(find.text('Il faut une connexion pour les retrouver.'), findsNothing);
      expect(find.text('Les retrouver ici'), findsOneWidget, reason: 'still offered');
    });

    testWidgets('a key of an account that has an identity now: « Connectez-vous pour les retrouver », no button', (tester) async {
      await pump(tester, client: server([{'state': 'attached'}]), seed: (s) => s.values['key:u1'] = k1);
      expect(find.text('Des trackers utilisés sur cet appareil sont maintenant dans un compte. Connectez-vous pour les retrouver.'), findsOneWidget);
      expect(find.text('Les retrouver ici'), findsNothing);
    });

    testWidgets('deleted or erased: nothing to find, and the entries leave the keychain; erased is said once for this device\'s key', (tester) async {
      await pump(tester, client: server([{'state': 'deleted'}, {'state': 'purged'}, {'state': 'unknown'}]),
          seed: (s) => s.values.addAll({'key:u1': k1, 'synced:u1': k1, 'key:u2': k2, 'key:u3': k1}));
      expect(find.text('Les retrouver ici'), findsNothing);
      expect(find.text("Les trackers liés à cet appareil ont été effacés après 12 mois sans ouverture de l'app."), findsOneWidget);
      expect(storage.values.keys.where((k) => k.contains('u1') || k.contains('u2')), isEmpty, reason: 'both entries of a deleted or erased account');
      expect(storage.values['key:u3'], k1, reason: 'unknown removes nothing: removing a synchronized entry is for every device');
    });

    testWidgets('an account without a single tracker is not offered', (tester) async {
      await pump(tester, client: server([invisible('u1', trackers: 0, points: 0)]), seed: (s) => s.values['key:u1'] = k1);
      expect(find.textContaining('Des trackers'), findsNothing);
      expect(find.text('Les retrouver ici'), findsNothing);
    });

    testWidgets('case 55 on the welcome screen: « Continuer sans compte avec les trackers de cet appareil » makes an account of this phone\'s copy', (tester) async {
      SharedPreferences.setMockInitialValues({'current_account': 'u1', 'account_end_u1': 'identityAdded', 'account_apart_u1': true});
      final copies = <Map<String, dynamic>>[];
      final client = MockClient((req) async {
        asked.add(req);
        if (req.url.path != '/api/auth/copy') return http.Response('{"error":"no route"}', 404);
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        copies.add(body);
        return http.Response(jsonEncode({'accessToken': 'a', 'refreshToken': 'r', 'userId': body['id'], 'kind': 'invisible', 'methods': <String>[], 'email': null, 'copyOf': 'u1', 'provisional': false}), 201);
      });
      await pump(tester, client: client, seed: (s) => s.values.addAll({'user': 'u1', 'key:u1': k1}));
      // The phone's copies: the one to send, and the new account's made of it.
      authApi.copyOf = (userId) async => (body: {'pages': [{'id': 'p1', 'title': 'Sport', 'legends': <Object>[], 'cells': <Object>[]}], 'settings': <String, Object?>{}}, upTo: 0);
      authApi.cloneCopy = ({required source, required newUserId, required ids, required upTo, required keepOrigin}) async => null;
      await tester.tap(find.text('Continuer sans compte avec les trackers de cet appareil'));
      await tester.pumpAndSettle();
      final sent = copies.single;
      expect([sent['origin'], sent['asked'], sent['id'] != 'u1', (sent['pages'] as List).single['origin']], ['u1', true, true, 'p1']);
      expect([auth.isAuthenticated, auth.userId, auth.isInvisible], [true, sent['id'], true]);
      expect(storage.values['key:u1'], isNull, reason: 'the key of the account that has an identity now opens nothing: gone');
      expect((await SharedPreferences.getInstance()).getString('account_end_u1'), isNull);
    });

    // Review of lot 5, I9: its data was deleted on request meanwhile — the
    // copy is erased, and it is SAID (case 86), with nothing left behind to
    // offer the same button again.
    testWidgets('« Continuer sans compte… » on data deleted on request since: erased, said with its date, and the welcome screen is plain again', (tester) async {
      SharedPreferences.setMockInitialValues({'current_account': 'u1', 'account_end_u1': 'identityAdded', 'account_apart_u1': true});
      final client = MockClient((req) async {
        asked.add(req);
        if (req.url.path != '/api/auth/copy') return http.Response('{"error":"no route"}', 404);
        return http.Response(jsonEncode({'error': 'deleted', 'code': 'deleted', 'at': '2026-03-03T10:00:00.000Z'}), 409);
      });
      await pump(tester, client: client, seed: (s) => s.values.addAll({'user': 'u1', 'key:u1': k1}));
      authApi.copyOf = (userId) async => (body: {'pages': [{'id': 'p1', 'title': 'Sport', 'legends': <Object>[], 'cells': <Object>[]}], 'settings': <String, Object?>{}}, upTo: 0);
      await tester.tap(find.text('Continuer sans compte avec les trackers de cet appareil'));
      await tester.pumpAndSettle();
      expect(find.text('Ces trackers avaient été supprimés à votre demande le 3 mars. Ils ne sont pas rétablis.'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Continuer sans compte avec les trackers de cet appareil'), findsNothing);
      expect(find.byKey(const ValueKey('welcome.ended')), findsNothing, reason: 'nothing of that account is left to say or to offer');
      final prefs = await SharedPreferences.getInstance();
      expect([prefs.getString('account_end_u1'), prefs.getBool('account_apart_u1'), prefs.getString('current_account')], [null, null, null]);
      expect([storage.values['user'], storage.values['key:u1']], [null, null]);
      expect(auth.takeCopyDeleted(), isFalse, reason: 'said once');
    });

    // Review of lot 5, M6: with no copy of that account on the phone (the
    // app was reinstalled since), there is nothing to go on apart with: the
    // button failed with « Connexion impossible, réessayez », for ever.
    testWidgets('…and without that account\'s copy on the phone, going on apart is not offered', (tester) async {
      SharedPreferences.setMockInitialValues({'current_account': 'u1', 'account_end_u1': 'identityAdded', 'account_apart_u1': true});
      await pump(tester, client: server([]), seed: (s) => s
        ..values.addAll({'user': 'u1', 'key:u1': k1})
        ..copies = {});
      expect(find.text('Ce compte a maintenant un identifiant, créé depuis un autre appareil.'), findsOneWidget);
      expect(find.text('Continuer sans compte avec les trackers de cet appareil'), findsNothing);
    });

    testWidgets('an end that is final is said again on the welcome screen, and its own key is not offered', (tester) async {
      SharedPreferences.setMockInitialValues({'current_account': 'u1', 'account_end_u1': 'identityAdded'});
      await pump(tester, client: server([]), seed: (s) => s.values.addAll({'user': 'u1', 'key:u1': k1}));
      expect(find.text('Ce compte a maintenant un identifiant, créé depuis un autre appareil.'), findsOneWidget);
      expect(find.text('Les retrouver ici'), findsNothing);
      expect(find.text('Continuer sans compte avec les trackers de cet appareil'), findsNothing,
          reason: 'only for a phone that was in the account without an identity (review of lot 5, C1)');
      expect(asked, isEmpty);
    });
  });
}

/// Apple's and Google's windows, giving a token.
class TokenWindows implements IdentityWindows {
  @override
  Future<String?> apple() async => 'apple-token';
  @override
  Future<String?> google() async => 'google-token';
}
