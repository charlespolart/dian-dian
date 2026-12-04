import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/auth_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/screens/account_exists_screen.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/widgets/keep_trackers_dialog.dart';
import 'package:dian_dian/services/api_service.dart';

import 'auth_fakes.dart';
import 'helpers.dart';
import 'sync_fakes.dart';

/// « Ce compte existe déjà » (chantier 9, lot 3, cases 15 to 22).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const key = 'k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k';
  const proof = IdentityProof({'token': 'proof-token-0123456789abcdef', 'exists': true, 'passwordNotice': false});

  late List<http.Request> sent;
  late AuthProvider auth;
  late bool ready;
  late int readies;
  late Map<String, dynamic> summary;
  late http.Response Function(http.Request) join;
  late int mergeAdded;
  Map<String, dynamic>? mergeDouble;
  late FakeWs ws;

  Map<String, dynamic> preview({
    int phoneTrackers = 2, int phonePoints = 14, bool premium = true, int accountTrackers = 3, int accountPoints = 210,
    int added = 2, int identical = 0, int sameName = 0, bool emptyNotKept = false, bool overFree = false, bool settingsDiffer = false,
  }) => {
        'phone': {'trackers': phoneTrackers, 'points': phonePoints, 'premium': premium},
        'account': {'trackers': accountTrackers, 'points': accountPoints},
        'added': added, 'identical': identical, 'sameName': sameName, 'emptyNotKept': emptyNotKept,
        'overFree': overFree, 'settingsDiffer': settingsDiffer, 'merge': false,
      };

  Future<void> pump(WidgetTester tester, {bool merge = false, int trackers = 2}) async {
    phone(tester);
    ignoreOverflowUnderTestFont(tester);
    sent = [];
    ready = true;
    readies = 0;
    summary = preview();
    mergeAdded = 0;
    mergeDouble = null;
    ws = FakeWs();
    join = (_) => http.Response(jsonEncode({'accessToken': 'aA', 'refreshToken': 'rA', 'userId': 'A', 'email': 'moi@exemple.fr', 'kind': 'attached', 'methods': ['email'], 'added': 2}), 200);
    final storage = FakeStorage()
      ..values['user'] = 'B'
      ..values['refresh'] = 'rB'
      ..values['key:B'] = key
      ..values['created:B'] = 'yes';
    auth = AuthProvider.custom(
      api: ApiService.custom(
        client: MockClient((req) async {
          sent.add(req);
          return switch (req.url.path) {
            '/api/auth/refresh' => http.Response(jsonEncode({'accessToken': 'aB', 'refreshToken': 'rB2', 'userId': 'B', 'email': null, 'kind': 'invisible', 'methods': []}), 200),
            '/api/auth/join/preview' => http.Response(jsonEncode(summary), 200),
            '/api/auth/join' => join(req),
            '/api/auth/merge' => http.Response(jsonEncode({'userId': 'B', 'email': 'nouveau@exemple.fr', 'kind': 'attached', 'methods': ['email'], 'added': mergeAdded, 'purchaseFollowed': true, 'double': mergeDouble}), 200),
            _ => http.Response('{}', 404),
          };
        }),
        tokens: storage,
        keys: storage,
      ),
      ws: ws,
      storage: storage,
      copiesOnPhone: storage.copiesOnPhone,
    );
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    final pages = PagesProvider(audio: AudioService.silent())
      ..applyPages([for (var i = 0; i < trackers; i++) PageModel.fromJson(pageJson('p$i', title: 'T$i'))]);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: lang),
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: pages),
        ChangeNotifierProvider(create: (_) => PremiumProvider()),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => AccountExistsScreen(proof: proof, merge: merge, ready: () async {
                  readies++;
                  return ready;
                }),
              )),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    sent.clear();
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  List<String> paths() => sent.map((r) => r.url.path).toList();

  testWidgets('what is on each side and what will happen, after the queue left (the spec\'s screen)', (tester) async {
    await pump(tester);
    await open(tester);
    expect(readies, 1, reason: 'the queue leaves before the server judges');
    expect(find.text('Ce compte existe déjà'), findsOneWidget);
    expect(find.text('Sur ce téléphone'), findsOneWidget);
    expect(find.text('2 trackers · 14 points · Premium'), findsOneWidget);
    expect(find.text('Dans votre compte'), findsOneWidget);
    expect(find.text('3 trackers · 210 points'), findsOneWidget);
    expect(find.text("Les 2 trackers de ce téléphone seront ajoutés à votre compte. Rien n'est effacé."), findsOneWidget);
    expect(find.text('Votre Premium suit dans votre compte.'), findsOneWidget);
    expect(find.text('Continuer'), findsOneWidget);
    expect(find.text('Annuler'), findsOneWidget);
    expect(paths(), ['/api/auth/join/preview']);
  });

  testWidgets('the lines that depend on the situation', (tester) async {
    await pump(tester);
    summary = preview(phoneTrackers: 4, premium: false, added: 3, identical: 1, sameName: 1, overFree: true, settingsDiffer: true);
    await open(tester);
    expect(find.text('4 trackers · 14 points'), findsOneWidget);
    expect(find.text("3 trackers de ce téléphone seront ajoutés à votre compte. Rien n'est effacé."), findsOneWidget);
    expect(find.text("1 tracker, identique à un tracker de votre compte, n'est pas ajouté en double."), findsOneWidget);
    expect(find.text("1 tracker porte le nom d'un tracker de votre compte\u00A0: vous aurez les deux."), findsOneWidget);
    expect(find.text('Votre compte gratuit garde 3 trackers ouverts\u00A0: vous choisirez lesquels.'), findsOneWidget);
    expect(find.text("Le thème et la langue de votre compte s'appliqueront."), findsOneWidget);
    expect(find.text('Votre Premium suit dans votre compte.'), findsNothing);
  });

  testWidgets('a phone without a single point: nothing is added, and the screen says it', (tester) async {
    await pump(tester);
    summary = preview(phoneTrackers: 1, phonePoints: 0, premium: false, added: 0, emptyNotKept: true);
    await open(tester);
    expect(find.text('Le tracker commencé sur ce téléphone, encore vide, ne sera pas gardé.'), findsOneWidget);
    expect(find.textContaining('seront ajoutés'), findsNothing);
  });

  testWidgets('what waits cannot leave: « Connexion impossible, réessayez », nothing asked of the account', (tester) async {
    await pump(tester);
    ready = false;
    await open(tester);
    expect(find.text('Connexion impossible, réessayez'), findsOneWidget);
    expect(paths(), isEmpty);
    ready = true;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('2 trackers · 14 points · Premium'), findsOneWidget);
  });

  testWidgets('« Continuer »: the queue again, then the join; back to the app, on the account joined', (tester) async {
    await pump(tester);
    await open(tester);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(readies, 2, reason: 'again just before the join');
    expect(paths().last, '/api/auth/join');
    expect(find.text('open'), findsOneWidget, reason: 'the screens close');
    expect(auth.userId, 'A');
  });

  testWidgets('the answer lost: « Connexion impossible, réessayez », and the same request again (case 22)', (tester) async {
    await pump(tester);
    var lost = true;
    final ok = join;
    join = (req) {
      if (lost) {
        lost = false;
        throw http.ClientException('connection reset');
      }
      return ok(req);
    };
    await open(tester);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.text('Connexion impossible, réessayez'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    final joins = sent.where((r) => r.url.path == '/api/auth/join').map((r) => jsonDecode(r.body)['requestId']).toSet();
    expect(joins, hasLength(1), reason: 'one request number for both');
    expect(auth.userId, 'A');
  });

  testWidgets('merge mode never speaks of « ce téléphone » (review, M4)', (tester) async {
    await pump(tester, merge: true);
    summary = {...preview(phoneTrackers: 1, phonePoints: 0, added: 0, emptyNotKept: true), 'merge': true};
    await open(tester);
    expect(find.textContaining('ce téléphone'), findsNothing);
    expect(find.text('Réunir'), findsOneWidget);
  });

  testWidgets('« Réunir » that added nothing: no choice of the open trackers, even over the limit (review, M3)', (tester) async {
    await pump(tester, merge: true, trackers: 5);
    summary = {...preview(added: 0), 'merge': true};
    await open(tester);
    await tester.tap(find.text('Réunir'));
    await tester.pumpAndSettle();
    expect(find.byType(KeepTrackersDialog), findsNothing);
    expect(find.text('Adresse changée.'), findsOneWidget);
  });

  testWidgets('« Réunir » that left two purchases on the account: the one too many is said, with where to cancel it (case 26; review of lot 4, minor 10)', (tester) async {
    await pump(tester, merge: true);
    mergeDouble = {'store': 'apple', 'product': 'premium_monthly', 'cancelUrl': 'https://apps.apple.com/account/subscriptions'};
    summary = {...preview(added: 0), 'merge': true};
    await open(tester);
    await tester.tap(find.text('Réunir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK')); // « Adresse changée. »
    await tester.pumpAndSettle();
    expect(find.text("Votre compte a maintenant deux achats Premium. Un seul suffit : résiliez l'abonnement mensuel pris dans l'App Store."), findsOneWidget);
  });

  testWidgets('« Réunir » that went over the free limit: the choice of the open trackers (rule « Limite gratuite »)', (tester) async {
    await pump(tester, merge: true, trackers: 5);
    summary = {...preview(added: 2), 'merge': true};
    mergeAdded = 2;
    await open(tester);
    await tester.tap(find.text('Réunir'));
    await tester.pumpAndSettle();
    expect(find.text('Adresse changée. 2 trackers ajoutés à votre compte.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byType(KeepTrackersDialog), findsOneWidget);
  });

  testWidgets('a server error on « Continuer » (502): unanswered, the screen stays for the same request again (review, I1)', (tester) async {
    await pump(tester);
    join = (_) => http.Response('Bad gateway', 502);
    await open(tester);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.text('Connexion impossible, réessayez'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Continuer'), findsOneWidget, reason: 'still on the screen');
  });

  testWidgets('the answer lost, then the old session says `joined`: the phone lands on the account, the screen closes (review, I1)', (tester) async {
    await pump(tester);
    var lost = true;
    final ok = join;
    join = (req) {
      if (lost) {
        lost = false;
        throw http.ClientException('connection reset'); // done on the server, the answer lost
      }
      return req.headers['Authorization'] != null ? http.Response('{"error":"Session ended","code":"joined"}', 401) : ok(req);
    };
    await open(tester);
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(find.text('Connexion impossible, réessayez'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    ws.receive('session:ended', {'code': 'joined'}); // the network back: the old session says why it ended
    await tester.pumpAndSettle();
    expect(auth.userId, 'A');
    expect(auth.sessionEnded, isNull, reason: 'never « créé depuis un autre appareil »');
    expect(find.text('open'), findsOneWidget, reason: 'the screen closed');
  });

  testWidgets('« Annuler »: nothing changed anywhere (case 21)', (tester) async {
    await pump(tester);
    await open(tester);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(paths(), ['/api/auth/join/preview']);
    expect(auth.userId, 'B');
  });
}
