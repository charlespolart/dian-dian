import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/found_keys.dart';
import 'package:dian_dian/providers/auth_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/screens/account_exists_screen.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/widgets/keep_trackers_dialog.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/keychain_keys.dart';
import 'package:dian_dian/widgets/dotted_background.dart';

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

  late FakeStorage storage;
  late int replays;

  /// Whether the difference can be written on the original's copy.
  var canReplay = true;

  /// How many devices have the phone's account open.
  var devices = 1;

  /// [found]: the screen is opened by a key found on the phone (cases 81, 82) instead of a proof.
  /// [isCopy]: the phone's account was made from a copy whose original still exists (case 85).
  Future<void> pump(WidgetTester tester, {bool merge = false, int trackers = 2, FoundAccount? found, bool isCopy = false}) async {
    replays = 0;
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
    storage = FakeStorage()
      ..values['user'] = 'B'
      ..values['synced:B'] = key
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
            '/api/auth/keys/preview' => http.Response(jsonEncode(summary), 200),
            '/api/auth/devices' => http.Response(jsonEncode({'devices': [for (var i = 0; i < devices; i++) {'current': i == 0, 'device': 'iphone', 'lastSeenAt': '2026-06-10T10:00:00.000Z'}]}), 200),
            '/api/auth/keys/join' => http.Response(jsonEncode({'accessToken': 'aY', 'refreshToken': 'rY', 'userId': 'Y', 'email': null, 'kind': 'invisible', 'methods': <String>[], 'added': 2, 'purchaseFollowed': true, 'double': null}), 200),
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
                builder: (_) => AccountExistsScreen(
                  proof: found == null ? proof : null,
                  found: found,
                  merge: merge,
                  ready: () async {
                    readies++;
                    return ready;
                  },
                  isCopy: () async => isCopy,
                  replay: () async => canReplay ? replays++ : null,
                ),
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

  testWidgets('the dotted paper, as every screen (2.0.1)', (tester) async {
    await pump(tester);
    await open(tester);
    expect(find.descendant(of: find.byType(AccountExistsScreen), matching: find.byType(DottedBackground)), findsOneWidget);
  });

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
    expect(paths(), ['/api/auth/join/preview', '/api/auth/devices'], reason: 'two reads: nothing is changed anywhere');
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
    expect(find.text("Votre compte a maintenant deux achats Premium. Un seul suffit\u00A0: résiliez l'abonnement mensuel pris dans l'App Store."), findsOneWidget);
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
    expect(paths(), ['/api/auth/join/preview', '/api/auth/devices'], reason: 'two reads: nothing is changed anywhere');
    expect(auth.userId, 'B');
  });

  group('by a key found on the phone, and for a copy returning to its original (chantier 9, lot 5)', () {
    const foundKey = 'f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f';
    const found = FoundAccount(entry: KeyEntry(userId: 'Y', key: foundKey, device: false, synced: true), state: 'invisible', accountId: 'Y', trackers: 3, points: 210);
    Map<String, dynamic> bodyOf(String path) => jsonDecode(sent.lastWhere((r) => r.url.path == path).body) as Map<String, dynamic>;

    testWidgets('cases 81 and 82: the same screen, asked with the key; « Continuer » joins by both keys and lands on the account found', (tester) async {
      await pump(tester, found: found);
      await open(tester);
      expect(find.text('Ce compte existe déjà'), findsOneWidget);
      expect(bodyOf('/api/auth/keys/preview'), {'id': 'Y', 'key': foundKey});
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      final asked = bodyOf('/api/auth/keys/join');
      expect([asked['from'], asked['into'], asked.containsKey('copy')], [{'id': 'B', 'key': key}, {'id': 'Y', 'key': foundKey}, false]);
      expect([auth.isAuthenticated, auth.userId, auth.isInvisible], [true, 'Y', true]);
      expect([storage.values['user'], storage.values['key:Y'], storage.values['key:B'], storage.values['synced:B']], ['Y', foundKey, null, null],
          reason: 'the key found is this phone\'s now; both entries of the account that went are erased');
      expect((await SharedPreferences.getInstance()).getString('keys_join_pending'), isNull);
      expect(replays, 0);
    });

    testWidgets('case 85: a copy returning to its original — its trackers are said to be there already, and replayed before the join', (tester) async {
      await pump(tester, found: found, isCopy: true);
      summary = {...preview(added: 1, phoneTrackers: 3), 'replayed': 2};
      await open(tester);
      expect(bodyOf('/api/auth/keys/preview'), {'id': 'Y', 'key': foundKey, 'copy': true});
      expect(find.text('2 trackers de cet appareil sont déjà dans ce compte\u00A0: ce que vous y avez changé depuis y sera reporté.'), findsOneWidget);
      expect(find.textContaining('identique'), findsNothing, reason: 'replayed trackers are never counted as identical');
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(replays, 1, reason: 'what was done since is written on the original\'s copy first');
      expect(bodyOf('/api/auth/keys/join')['copy'], true);
      expect(auth.userId, 'Y');
    });

    // Review of lot 5, I6: `copy` tells the server to leave the trackers
    // that have an original out of the join. Said without their difference
    // written first, everything done on them since would be lost.
    testWidgets('the difference cannot be written (the original\'s copy is not on the phone any more): an ordinary join, never `copy`', (tester) async {
      canReplay = false;
      addTearDown(() => canReplay = true);
      await pump(tester, found: found, isCopy: true);
      summary = {...preview(added: 1, phoneTrackers: 3), 'replayed': 2};
      await open(tester);
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(bodyOf('/api/auth/keys/join').containsKey('copy'), isFalse, reason: 'its trackers are added — doubled, perhaps, but not lost');
      expect(auth.userId, 'Y');
    });

    testWidgets('the account found is not the copy\'s original: an ordinary join — nothing replayed, no `copy`', (tester) async {
      await pump(tester, found: found, isCopy: true);
      summary = {...preview(), 'replayed': 0};
      await open(tester);
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect([replays, bodyOf('/api/auth/keys/join').containsKey('copy')], [0, false]);
    });

    testWidgets('case 55: the phone\'s account is open on another device — said before it joins an account; not for a join by the key', (tester) async {
      devices = 2;
      addTearDown(() => devices = 1);
      await pump(tester);
      await open(tester);
      expect(find.text('Votre autre appareil devra se connecter à ce compte, ou continuera à part avec ses trackers.'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      await pump(tester, found: found);
      await open(tester);
      expect(find.textContaining('Votre autre appareil'), findsNothing, reason: 'joined by the key, its other devices go on, on the account that stays');
    });

    testWidgets('« J\'ai déjà un compte » from a copy whose original got an identity: the same, by the proof', (tester) async {
      await pump(tester, isCopy: true);
      summary = {...preview(added: 0, phoneTrackers: 1), 'replayed': 1};
      await open(tester);
      expect(bodyOf('/api/auth/join/preview'), {'token': proof.token, 'copy': true});
      expect(find.text('1 tracker de cet appareil est déjà dans ce compte\u00A0: ce que vous y avez changé depuis y sera reporté.'), findsOneWidget);
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect([replays, bodyOf('/api/auth/join')['copy']], [1, true]);
    });
  });
}
