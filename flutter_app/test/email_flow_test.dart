import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/auth_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/screens/email_flow_screen.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/widgets/top_bar.dart';

import 'auth_fakes.dart';
import 'helpers.dart';
import 'sync_fakes.dart';

/// A server for the e-mail flow: each route answers what the test says.
class FlowServer {
  final requests = <http.Request>[];
  http.Response Function(http.Request) code = (_) => http.Response('{"ok":true}', 200);
  http.Response Function(http.Request) verify = (_) => session(created: false);
  http.Response Function(http.Request) login = (_) => session();
  http.Response Function(http.Request) password = (_) => http.Response(jsonEncode({'userId': 'u1', 'email': 'moi@exemple.fr', 'kind': 'attached', 'methods': ['email', 'password']}), 200);

  static http.Response session({bool created = false, bool notice = false}) => http.Response(jsonEncode({
        'accessToken': 'a1', 'refreshToken': 'r1', 'userId': 'u1', 'email': 'moi@exemple.fr', 'kind': 'attached', 'methods': ['email'],
        'created': created, 'passwordNotice': notice,
      }), created ? 201 : 200);

  late final client = MockClient((req) async {
    requests.add(req);
    return switch (req.url.path) {
      '/api/auth/email/code' => code(req),
      '/api/auth/email/verify' => verify(req),
      '/api/auth/login' => login(req),
      '/api/auth/password' => password(req),
      '/api/auth/proof' => http.Response('{"proved":"code"}', 200),
      '/api/auth/logout' => http.Response('', 204),
      _ => http.Response('{}', 401),
    };
  });

  List<String> get paths => requests.map((r) => r.url.path).toList();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late FlowServer server;
  late AuthProvider auth;
  late FakeStorage storage;
  late int backs;

  Future<void> pump(WidgetTester tester, {AudioService? audio}) async {
    phone(tester);
    ignoreOverflowUnderTestFont(tester);
    backs = 0;
    server = FlowServer();
    storage = FakeStorage();
    auth = AuthProvider.custom(api: ApiService.custom(client: server.client, tokens: storage, keys: storage), ws: FakeWs(), storage: storage, copiesOnPhone: storage.copiesOnPhone);
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: lang),
        ChangeNotifierProvider.value(value: auth),
        if (audio != null) ChangeNotifierProvider<AudioService>.value(value: audio),
      ],
      child: MaterialApp(home: EmailFlowScreen(onBack: () => backs++)),
    ));
    await tester.pumpAndSettle();
    server.requests.clear();
  }

  Future<void> askCode(WidgetTester tester, [String email = 'moi@exemple.fr']) async {
    await tester.enterText(find.byKey(const ValueKey('email.address')), email);
    await tester.tap(find.text('Recevoir un code'));
    await tester.pumpAndSettle();
  }

  Future<void> typeCode(WidgetTester tester, [String code = '123456']) async {
    await tester.enterText(find.byKey(const ValueKey('email.code')), code);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
  }

  testWidgets('the address, then the code sent to it, with the spam reminder; nothing says whether it has an account (case 70)', (tester) async {
    await pump(tester);
    await askCode(tester);
    expect(server.paths, ['/api/auth/email/code']);
    expect(server.requests.single.headers['Accept-Language'], 'fr');
    expect(find.text('Nous avons envoyé un code à 6 chiffres à moi@exemple.fr.'), findsOneWidget);
    expect(find.text('Il peut arriver dans les courriers indésirables.'), findsOneWidget);
  });

  testWidgets('a new account says so, then the app opens (case 70)', (tester) async {
    await pump(tester);
    server.verify = (_) => FlowServer.session(created: true);
    await askCode(tester);
    await typeCode(tester);
    expect(find.text('Nouveau compte créé pour moi@exemple.fr. Si vous aviez déjà un compte, il est peut-être à une autre adresse.'), findsOneWidget);
    expect(auth.isAuthenticated, isFalse, reason: 'told first');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(auth.isAuthenticated, isTrue);
  });

  testWidgets('an account of today with a password: told once; « Ce n\'est pas moi qui l\'ai créé » removes it (case 70)', (tester) async {
    await pump(tester);
    server.verify = (_) => FlowServer.session(notice: true);
    await askCode(tester);
    await typeCode(tester);
    expect(find.text('Ce compte a aussi un mot de passe\u00A0: vous pouvez vous connecter avec le code ou avec lui.'), findsOneWidget);
    await tester.tap(find.text('Ce n\'est pas moi qui l\'ai créé'));
    await tester.pumpAndSettle();
    final removal = server.requests.lastWhere((r) => r.url.path == '/api/auth/password');
    expect(jsonDecode(removal.body), {'password': null});
    expect(auth.isAuthenticated, isTrue);
  });

  testWidgets('« Renvoyer le code » after 30 seconds; « Changer d\'adresse » goes back to the address (cases 71, 72)', (tester) async {
    await pump(tester);
    await askCode(tester);
    expect(find.text('Renvoyer le code'), findsNothing);
    await tester.pump(const Duration(seconds: 31));
    expect(find.text('Renvoyer le code'), findsOneWidget);
    await tester.tap(find.text('Changer d\'adresse'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('email.address')), findsOneWidget);
  });

  for (final (code, text) in [
    ('wrong_code', 'Code incorrect.'),
    ('code_spent', 'Trop d\'essais. Demandez un nouveau code.'),
    ('expired', 'Ce code a expiré. Demandez-en un nouveau.'),
    ('held_address', 'Cette adresse vient d\'être remplacée sur un compte. Le lien reçu à cette adresse permet d\'annuler ce changement.'),
  ]) {
    testWidgets('a refused code says why: $code (case 73)', (tester) async {
      await pump(tester);
      server.verify = (_) => http.Response(jsonEncode({'error': 'x', 'code': code}), code == 'held_address' ? 409 : 400);
      await askCode(tester);
      await typeCode(tester);
      expect(find.text(text), findsOneWidget);
      expect(auth.isAuthenticated, isFalse);
    });
  }

  for (final (retryAfter, text) in [(900, 'Trop de codes demandés. Réessayez dans 15 minutes.'), (40000, 'Trop de codes demandés. Réessayez plus tard.')]) {
    testWidgets('too many codes: $retryAfter s (case 72)', (tester) async {
      await pump(tester);
      server.code = (_) => http.Response(jsonEncode({'code': 'too_many_codes', 'retryAfter': retryAfter}), 429);
      await askCode(tester);
      expect(find.text(text), findsOneWidget);
    });
  }

  testWidgets('a lost answer: « Connexion impossible, réessayez », and the retry is the same request (case 22)', (tester) async {
    await pump(tester);
    var calls = 0;
    server.verify = (req) {
      calls++;
      if (calls == 1) throw http.ClientException('connection reset');
      return FlowServer.session();
    };
    await askCode(tester);
    await typeCode(tester);
    expect(find.text('Connexion impossible, réessayez'), findsOneWidget);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    final verifies = server.requests.where((r) => r.url.path == '/api/auth/email/verify').map((r) => jsonDecode(r.body)['requestId']).toList();
    expect(verifies, hasLength(2));
    expect(verifies.toSet(), hasLength(1), reason: 'the same number');
    expect(auth.isAuthenticated, isTrue);
  });

  testWidgets('« Utiliser mon mot de passe », and the limit per account says when to try again (case 76)', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Utiliser mon mot de passe'));
    await tester.pumpAndSettle();
    server.login = (_) => http.Response('{"code":"wrong_password"}', 401);
    await tester.enterText(find.byKey(const ValueKey('email.address')), 'moi@exemple.fr');
    await tester.enterText(find.byKey(const ValueKey('email.password')), 'nope');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text('Adresse ou mot de passe incorrect.'), findsOneWidget);
    server.login = (_) => http.Response('{"code":"too_many_attempts","retryAfter":60}', 429);
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text('Trop d\'essais. Réessayez dans une minute, ou recevez un code par e-mail.'), findsOneWidget);
    server.login = (_) => http.Response('{"code":"too_many_attempts","retryAfter":240}', 429);
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text('Trop d\'essais. Réessayez dans 4 minutes, ou recevez un code par e-mail.'), findsOneWidget);
  });

  testWidgets('« Mot de passe oublié »: a code, in, then a new password offered — too weak says what lacks, « Plus tard » passes (case 74)', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Utiliser mon mot de passe'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('email.address')), 'moi@exemple.fr');
    await tester.tap(find.text('Mot de passe oublié'));
    await tester.pumpAndSettle();
    expect(server.paths, ['/api/auth/email/code']);
    await typeCode(tester);
    expect(find.text('Choisissez un nouveau mot de passe.'), findsOneWidget);
    server.password = (_) => http.Response(jsonEncode({'code': 'weak_password', 'missing': ['kinds']}), 400);
    await tester.enterText(find.byKey(const ValueKey('email.newPassword')), 'abcdefgh');
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('Au moins trois types parmi\u00A0: majuscules, minuscules, chiffres, autres caractères.'), findsOneWidget);
    expect(auth.isAuthenticated, isFalse);
    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    expect(auth.isAuthenticated, isTrue);
  });

  testWidgets('the app\'s « < » goes back a step, then to the welcome screen; no Material arrow (2.0.0, device test)', (tester) async {
    await pump(tester);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    await askCode(tester);
    await tester.tap(find.byType(BackChevron));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('email.address')), findsOneWidget);
    expect(backs, 0);
    await tester.tap(find.byType(BackChevron));
    await tester.pumpAndSettle();
    expect(backs, 1);
  });

  testWidgets('the system back goes back a step, then to the welcome screen', (tester) async {
    await pump(tester);
    await askCode(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('email.address')), findsOneWidget);
    expect(backs, 0);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(backs, 1);
  });

  testWidgets('the system back sounds as the back chevron does (Charles, 2026-12-15)', (tester) async {
    final rec = await recordingAudio();
    await pump(tester, audio: rec.service);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(backs, 1);
    expect(rec.players.played, [SoundCue.press]);
  });

  testWidgets('« Ce n\'est pas moi qui l\'ai créé » that fails keeps the person on the notice, with why, until it goes through (review, I3)', (tester) async {
    await pump(tester);
    server.verify = (_) => FlowServer.session(notice: true);
    var removals = 0;
    server.password = (_) {
      removals++;
      if (removals == 1) throw http.ClientException('no network');
      return http.Response(jsonEncode({'userId': 'u1', 'email': 'moi@exemple.fr', 'kind': 'attached', 'methods': ['email']}), 200);
    };
    await askCode(tester);
    await typeCode(tester);
    await tester.tap(find.text('Ce n\'est pas moi qui l\'ai créé'));
    await tester.pumpAndSettle();
    expect(find.text('Connexion impossible, réessayez'), findsOneWidget);
    expect(auth.isAuthenticated, isFalse, reason: 'not in before the password is gone');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Ce compte a aussi un mot de passe\u00A0: vous pouvez vous connecter avec le code ou avec lui.'), findsOneWidget, reason: 'the notice comes back');
    await tester.tap(find.text('Ce n\'est pas moi qui l\'ai créé'));
    await tester.pumpAndSettle();
    expect(removals, 2);
    expect(auth.isAuthenticated, isTrue);
  });

  testWidgets('a removal refused for want of a recent proof asks for a code, then goes through (review, I3)', (tester) async {
    await pump(tester);
    server.verify = (_) => FlowServer.session(notice: true);
    var removals = 0;
    server.password = (_) => ++removals == 1
        ? http.Response('{"code":"proof_needed"}', 403)
        : http.Response(jsonEncode({'userId': 'u1', 'email': 'moi@exemple.fr', 'kind': 'attached', 'methods': ['email']}), 200);
    final proofs = <String>[];
    await askCode(tester);
    await typeCode(tester);
    server.code = (req) => http.Response('{"ok":true}', 200);
    await tester.tap(find.text('Ce n\'est pas moi qui l\'ai créé'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('code.field')), findsOneWidget, reason: 'a code to the address first');
    await tester.enterText(find.byKey(const ValueKey('code.field')), '654321');
    await tester.tap(find.text('Continuer').last);
    await tester.pumpAndSettle();
    proofs.addAll(server.requests.where((r) => r.url.path == '/api/auth/proof').map((r) => r.body));
    expect(proofs, hasLength(1));
    expect(removals, 2);
    expect(auth.isAuthenticated, isTrue);
  });

  testWidgets('« Mot de passe oublié » then « Changer d\'adresse »: a plain code sign-in offers no new password (review, M7)', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Utiliser mon mot de passe'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('email.address')), 'moi@exemple.fr');
    await tester.tap(find.text('Mot de passe oublié'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Changer d\'adresse'));
    await tester.pumpAndSettle();
    await askCode(tester, 'autre@exemple.fr');
    await typeCode(tester);
    expect(find.text('Choisissez un nouveau mot de passe.'), findsNothing);
    expect(auth.isAuthenticated, isTrue);
  });

  testWidgets('the session a code opened is kept on the phone only once the app opens (review, M8)', (tester) async {
    await pump(tester);
    server.verify = (_) => FlowServer.session(created: true);
    await askCode(tester);
    await typeCode(tester);
    expect(storage.values['refresh'], isNull, reason: 'killed now, the app would not land in an account it never showed');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(storage.values['refresh'], 'r1');
  });

  testWidgets('left before the app opens: the session is dropped, no token kept (review, M8)', (tester) async {
    await pump(tester);
    server.verify = (_) => FlowServer.session(created: true);
    await askCode(tester);
    await typeCode(tester);
    await tester.pumpWidget(const SizedBox()); // the screen goes
    await tester.pumpAndSettle();
    expect(storage.values['refresh'], isNull);
    expect(server.paths.last, '/api/auth/logout', reason: 'its session closed on the server');
  });

  testWidgets('a second « Continuer » after the code went through sends nothing (review, M15)', (tester) async {
    await pump(tester);
    await askCode(tester);
    await typeCode(tester);
    expect(auth.isAuthenticated, isTrue);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(server.paths.where((p) => p == '/api/auth/email/verify'), hasLength(1));
  });
}
