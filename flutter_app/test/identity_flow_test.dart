import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/auth_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/screens/identity_flow.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/widgets/oauth_buttons.dart';
import 'package:dian_dian/widgets/top_bar.dart';
import 'package:dian_dian/widgets/dotted_background.dart';

import 'auth_fakes.dart';
import 'helpers.dart';
import 'sync_fakes.dart';

/// The server of an invisible account proving an identity (chantier 9, lot 3).
class IdentityServer {
  final requests = <http.Request>[];

  /// How many devices have this account open.
  int devices = 1;
  http.Response Function(http.Request) prove = (_) => proof(exists: false);
  http.Response Function(http.Request) attach = (_) => json({'userId': 'u1', 'email': 'moi@exemple.fr', 'kind': 'attached', 'methods': ['email']});

  static http.Response json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});
  static http.Response proof({required bool exists, bool notice = false, String token = 'proof-token-0123456789abcdef'}) =>
      json({'token': token, 'exists': exists, 'passwordNotice': notice});

  late final client = MockClient((req) async {
    requests.add(req);
    return switch (req.url.path) {
      '/api/auth/refresh' => json({'accessToken': 'a0', 'refreshToken': 'r0', 'userId': 'u1', 'email': null, 'kind': 'invisible', 'methods': []}),
      '/api/auth/email/code' => json({'ok': true}),
      '/api/auth/identity/prove' => prove(req),
      '/api/auth/attach' => attach(req),
      '/api/auth/identity/disown' => json({'ok': true}),
      '/api/auth/devices' => json({'devices': [for (var i = 0; i < devices; i++) {'current': i == 0, 'device': 'iphone', 'lastSeenAt': '2026-06-10T10:00:00.000Z'}]}),
      _ => json({}, 404),
    };
  });

  List<String> get paths => requests.map((r) => r.url.path).toList();
  Map<String, dynamic> bodyOf(String path) => jsonDecode(requests.lastWhere((r) => r.url.path == path).body) as Map<String, dynamic>;
}

class TokenWindows implements IdentityWindows {
  @override
  Future<String?> apple() async => 'apple-token';
  @override
  Future<String?> google() async => 'google-token';
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late IdentityServer server;
  late AuthProvider auth;
  late FakeStorage storage;
  late List<IdentityProof> found;
  late int closed;

  Future<void> pump(WidgetTester tester, IdentityDoor door, {int devices = 1}) async {
    phone(tester);
    ignoreOverflowUnderTestFont(tester);
    found = [];
    closed = 0;
    server = IdentityServer()..devices = devices;
    storage = FakeStorage()
      ..values['user'] = 'u1'
      ..values['refresh'] = 'r-old'
      ..values['key:u1'] = 'k' * 43
      ..values['created:u1'] = 'yes';
    auth = AuthProvider.custom(api: ApiService.custom(client: server.client, tokens: storage, keys: storage), ws: FakeWs(), storage: storage, copiesOnPhone: storage.copiesOnPhone);
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: lang), ChangeNotifierProvider.value(value: auth)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => IdentityFlowScreen(
                      door: door,
                      windows: TokenWindows(),
                      onExists: (context, proof) async => found.add(proof),
                    ),
                  ));
                  closed++;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(auth.kind, 'invisible');
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    server.requests.clear();
  }

  Future<void> byEmail(WidgetTester tester, {String address = 'moi@exemple.fr', String code = '123456'}) async {
    await tester.tap(find.text('Continuer avec un e-mail'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('prompt.field')), address);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.text('Nous avons envoyé un code à 6 chiffres à $address.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('code.field')), code);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
  }

  testWidgets('its back is the app\'s « < », not Material\'s arrow (2.0.1, device test)', (tester) async {
    await pump(tester, IdentityDoor.create);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(find.descendant(of: find.byType(IdentityFlowScreen), matching: find.byType(DottedBackground)), findsOneWidget, reason: 'the dotted paper, as every screen');
    await tester.tap(find.byType(BackChevron));
    await tester.pumpAndSettle();
    expect(closed, 1);
  });

  testWidgets('« Créer mon compte » with an address that has no account: attached, said, the key gone (case 14)', (tester) async {
    await pump(tester, IdentityDoor.create);
    expect(find.text('Créer mon compte'), findsWidgets);
    await byEmail(tester);
    expect(server.paths, ['/api/auth/email/code', '/api/auth/identity/prove', '/api/auth/attach']);
    expect(server.bodyOf('/api/auth/identity/prove'), containsPair('email', 'moi@exemple.fr'));
    expect(server.bodyOf('/api/auth/attach'), {'token': 'proof-token-0123456789abcdef'});
    expect(find.text('Compte créé. Vos trackers sont maintenant liés à ce compte.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(closed, 1, reason: 'back to the settings');
    expect(auth.kind, 'attached');
    expect(auth.email, 'moi@exemple.fr');
    expect(auth.isInvisible, isFalse);
    expect(storage.values['key:u1'], isNull, reason: 'the key goes once the server confirmed');
  });

  testWidgets('an identity that has an account: « Ce compte existe déjà », nothing attached (cases 15 and 16)', (tester) async {
    await pump(tester, IdentityDoor.create);
    server.prove = (_) => IdentityServer.proof(exists: true);
    await byEmail(tester);
    expect(found.single.token, 'proof-token-0123456789abcdef');
    expect(server.paths, isNot(contains('/api/auth/attach')));
    expect(storage.values['key:u1'], isNotNull);
  });

  testWidgets('« J\'ai déjà un compte » and no account: said, then « Créer mon compte avec elle » attaches with the same proof (case 17)', (tester) async {
    await pump(tester, IdentityDoor.signIn);
    await byEmail(tester);
    expect(find.text('Aucun compte trouvé avec cette identité.'), findsOneWidget);
    expect(server.paths, isNot(contains('/api/auth/attach')), reason: 'nothing attached without the second gesture');
    await tester.tap(find.text('Créer mon compte avec elle'));
    await tester.pumpAndSettle();
    expect(server.paths.where((p) => p == '/api/auth/identity/prove'), hasLength(1), reason: 'no second code');
    expect(server.paths.last, '/api/auth/attach');
    expect(find.text('Compte créé. Vos trackers sont maintenant liés à ce compte.'), findsOneWidget);
  });

  testWidgets('« Essayer autrement »: back to the choice, nothing attached', (tester) async {
    await pump(tester, IdentityDoor.signIn);
    await byEmail(tester);
    await tester.tap(find.text('Essayer autrement'));
    await tester.pumpAndSettle();
    expect(find.text('Continuer avec un e-mail'), findsOneWidget);
    expect(server.paths, isNot(contains('/api/auth/attach')));
    expect(auth.kind, 'invisible');
  });

  testWidgets('Apple whose address has an account: the code sent there, then the proof (case 24)', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await pump(tester, IdentityDoor.signIn);
      server.prove = (req) {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        if (body['code'] == null) {
          return IdentityServer.json({'code': 'email_taken', 'maskedEmail': 'm•••@exemple.fr', 'codeSent': true}, 409);
        }
        return IdentityServer.proof(exists: true);
      };
      await tester.tap(find.byKey(const ValueKey('welcome.apple')));
      await tester.pumpAndSettle();
      expect(find.text("Cette adresse a déjà un compte. Pour y relier Apple, saisissez le code que nous venons d'envoyer à m•••@exemple.fr."), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('code.field')), '654321');
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(server.bodyOf('/api/auth/identity/prove'), allOf(containsPair('provider', 'apple'), containsPair('code', '654321')));
      expect(found, hasLength(1));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('an account of today with a password: the notice first; « Ce n\'est pas moi » removes it by the proof (case 70)', (tester) async {
    await pump(tester, IdentityDoor.signIn);
    server.prove = (_) => IdentityServer.proof(exists: true, notice: true);
    await byEmail(tester);
    expect(find.text('Ce compte a aussi un mot de passe\u00A0: vous pouvez vous connecter avec le code ou avec lui.'), findsOneWidget);
    expect(found, isEmpty, reason: 'the notice comes first');
    await tester.tap(find.text("Ce n'est pas moi qui l'ai créé"));
    await tester.pumpAndSettle();
    expect(server.bodyOf('/api/auth/identity/disown'), {'token': 'proof-token-0123456789abcdef'});
    expect(found, hasLength(1));
  });

  testWidgets('the address taken between the proof and « Créer »: « Ce compte existe déjà », after the notice when due (review, M2)', (tester) async {
    await pump(tester, IdentityDoor.create);
    server.attach = (_) => IdentityServer.json({'code': 'account_exists', 'passwordNotice': true}, 409);
    await byEmail(tester);
    expect(find.text('Ce compte a aussi un mot de passe\u00A0: vous pouvez vous connecter avec le code ou avec lui.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(found.single.token, 'proof-token-0123456789abcdef');
  });

  testWidgets('the answer to « Créer » lost: « Réessayer » sends the same proof again (review, M10)', (tester) async {
    await pump(tester, IdentityDoor.create);
    var lost = true;
    final ok = server.attach;
    server.attach = (req) {
      if (lost) {
        lost = false;
        throw http.ClientException('connection reset');
      }
      return ok(req);
    };
    await byEmail(tester);
    expect(find.text('Connexion impossible, réessayez'), findsOneWidget);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(server.requests.where((r) => r.url.path == '/api/auth/attach').map((r) => r.body).toSet(), hasLength(1), reason: 'the same proof');
    expect(find.text('Compte créé. Vos trackers sont maintenant liés à ce compte.'), findsOneWidget);
    expect(storage.values['key:u1'], isNull);
  });

  testWidgets('a proof refused: said in the box, nothing attached', (tester) async {
    await pump(tester, IdentityDoor.create);
    server.prove = (_) => IdentityServer.json({'code': 'wrong_code', 'error': 'x'}, 400);
    await byEmail(tester);
    expect(find.byKey(const ValueKey('code.field')), findsOneWidget, reason: 'still asking the code');
    expect(server.paths, isNot(contains('/api/auth/attach')));
  });

  testWidgets('case 55: the account is open on another device — the screen says so before it gets an identity', (tester) async {
    await pump(tester, IdentityDoor.create, devices: 2);
    expect(find.text('Votre autre appareil devra se connecter à ce compte, ou continuera à part avec ses trackers.'), findsOneWidget);
  });

  testWidgets('…and says nothing of it on a single device, nor when the server cannot say', (tester) async {
    await pump(tester, IdentityDoor.signIn);
    expect(find.textContaining('Votre autre appareil'), findsNothing);
  });
}
