import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/found_keys.dart';
import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/services/keychain_keys.dart';
import 'package:dian_dian/providers/auth_provider.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/restore_key.dart';

import 'auth_fakes.dart';
import 'sync_fakes.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

/// What the preferences keep from one launch of a test to the next.
Map<String, Object> kept = {};
Future<Map<String, Object>> prefsNow() async => kept;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late ApiService api;
  /// [copies]: the accounts whose copy is on the phone; by default the one the secure storage names.
  /// [restoreKey]: the phone's restore key (lot 6) — none by default, as on an iPhone.
  AuthProvider build(Future<http.Response> Function(http.Request) answer, FakeStorage storage,
      {FakeWs? ws, Set<String>? copies, FakeRestoreKey? restoreKey, bool restoreInvisible = false, FakeNetwork? network}) {
    api = ApiService.custom(client: MockClient(answer), tokens: storage, keys: storage, restoreKey: restoreKey, restoreInvisible: restoreInvisible);
    return AuthProvider.custom(
      api: api, ws: ws ?? FakeWs(), storage: storage,
      copiesOnPhone: () async => copies ?? await storage.copiesOnPhone(),
      network: network,
    );
  }

  test('« Continuer sans compte » offline: the app is usable at once, under the id the phone chose (case 5)', () async {
    final storage = FakeStorage()..values['refresh'] = 'stale-from-1.2';
    final auth = build((req) async => throw http.ClientException('no network'), storage);
    await settle();
    expect(auth.isAuthenticated, isFalse);

    await auth.continueWithoutAccount();

    expect(auth.isAuthenticated, isTrue);
    expect(auth.userId, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(storage.values['user'], auth.userId);
    expect(storage.values['key:${auth.userId}'], matches(RegExp(r'^[A-Za-z0-9_-]{43}$')), reason: '32 bytes, base64url');
    expect(auth.kind, isNull, reason: 'the server has not said yet (principle 5)');
    expect(auth.email, isNull);
    expect(auth.isNewAccount, isTrue, reason: 'its copy starts whole and empty');
    expect(storage.values['refresh'], isNull, reason: 'a stray refresh token is gone with the new account (review, minor 1)');
  });

  test('too many accounts from this network (429, case 6): the app lets in all the same, and tries again later', () async {
    final storage = FakeStorage();
    var tries = 0;
    final auth = build((req) async {
      if (req.url.path == '/api/auth/invisible') {
        tries++;
        return http.Response('{"error":"Too many","code":"too_many"}', 429);
      }
      return http.Response('{"error":"Missing token"}', 401);
    }, storage);
    await settle();
    await auth.continueWithoutAccount();
    await settle();
    expect(auth.isAuthenticated, isTrue);
    expect(auth.isOffline, isTrue);
    expect(tries, 1);
    await expectLater(api.apiFetch('/api/sync?since=0'), throwsA(isA<ApiUnreachable>()), reason: 'a later request: kept, not ended');
    expect(tries, 2);
    expect(auth.isAuthenticated, isTrue);
  });

  test('« Continuer sans compte » online: the account is born, and the server says it is invisible', () async {
    final storage = FakeStorage();
    final sent = <String>[];
    final auth = build((req) async {
      sent.add(req.url.path);
      if (req.url.path == '/api/auth/invisible') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r1', 'userId': body['id'], 'email': null, 'kind': 'invisible', 'methods': []}), 201);
      }
      return http.Response('{}', 401);
    }, storage);
    await settle();
    await auth.continueWithoutAccount();
    await settle();
    expect(sent, contains('/api/auth/invisible'));
    expect(auth.kind, 'invisible');
    expect(auth.methods, isEmpty);
    expect(auth.isOffline, isFalse);
    expect(storage.values['created:${auth.userId}'], 'yes');
  });

  test('the account\'s creation date is kept, on the phone too: an offline launch still knows it (chantier 4)', () async {
    final storage = FakeStorage();
    final auth = build((req) async {
      if (req.url.path == '/api/auth/invisible') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r1', 'userId': body['id'], 'email': null, 'kind': 'invisible', 'methods': [],
            'createdAt': '2026-12-01T22:30:00.000Z'}), 201);
      }
      return http.Response('{}', 401);
    }, storage);
    await settle();
    await auth.continueWithoutAccount();
    await settle();
    expect(auth.accountCreatedAt, DateTime.utc(2026, 12, 1, 22, 30));
    expect(await AuthProvider.accountCreatedAtOf(auth.userId!), DateTime.utc(2026, 12, 1, 22, 30), reason: 'kept per account for a launch without network');
    expect(await AuthProvider.accountCreatedAtOf('someone-else'), isNull);
  });

  test('an account born offline knows its birth at once; the server\'s later date does not move it (reminders, choices review)', () async {
    final storage = FakeStorage();
    var online = false;
    final auth = build((req) async {
      if (!online) throw http.ClientException('no network');
      if (req.url.path == '/api/auth/me' || req.url.path == '/api/auth/refresh' || req.url.path == '/api/auth/invisible' || req.url.path == '/api/auth/key') {
        return http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r1', 'userId': storage.values['user'], 'email': null, 'kind': 'invisible', 'methods': [],
            'createdAt': '2099-01-02T08:00:00.000Z'}), 200);
      }
      return http.Response('{}', 404);
    }, storage);
    await settle();
    final before = DateTime.now();
    await auth.continueWithoutAccount();
    await settle();
    final born = auth.accountCreatedAt;
    expect(born, isNotNull, reason: 'the phone saw it born');
    expect(born!.difference(before).inSeconds.abs(), lessThan(5));
    expect(await AuthProvider.accountCreatedAtOf(auth.userId!), born);
    online = true;
    await auth.onForeground();
    await settle();
    expect(auth.accountCreatedAt, born, reason: 'the earlier of the two: the server only saw it later');
    expect(await AuthProvider.accountCreatedAtOf(auth.userId!), born);
  });

  test('M13: a deleted account takes the birth date the phone kept; another end leaves it', () async {
    for (final code in ['session_revoked', 'account_deleted']) {
      SharedPreferences.setMockInitialValues({'account_created_at_u1': '2026-12-01T08:00:00.000Z', for (final k in tipKeys('u1')) k: '{}'});
      final storage = FakeStorage()
        ..values['user'] = 'u1'
        ..values['refresh'] = 'r1';
      final auth = build((req) async {
        if (req.url.path == '/api/auth/refresh') {
          return http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r2', 'userId': 'u1', 'email': null, 'kind': 'invisible', 'methods': []}), 200);
        }
        return http.Response(jsonEncode({'error': 'Session ended', 'code': code}), 401);
      }, storage);
      await settle();
      await api.apiFetch('/api/pages');
      await settle();
      expect(auth.isAuthenticated, isFalse, reason: code);
      expect(await AuthProvider.accountCreatedAtOf('u1'), code == 'account_deleted' ? isNull : isNotNull, reason: code);
      final kept = (await SharedPreferences.getInstance()).getKeys();
      expect(tipKeys('u1').where(kept.contains), code == 'account_deleted' ? isEmpty : hasLength(4), reason: '$code: the tips\' record');
    }
  });

  test('a session end, whatever it is, forgets the address kept on the phone (case 68)', () async {
    for (final code in ['password_changed', 'session_revoked', 'account_deleted']) {
      final storage = FakeStorage()
        ..values['user'] = 'u1'
        ..values['refresh'] = 'r1'
        ..values['email'] = 'old@example.com';
      final auth = build((req) async {
        if (req.url.path == '/api/auth/refresh') {
          return http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r2', 'userId': 'u1', 'email': 'old@example.com', 'kind': 'attached', 'methods': ['email', 'password']}), 200);
        }
        return http.Response(jsonEncode({'error': 'Session ended', 'code': code}), 401);
      }, storage);
      await settle();
      expect(auth.kind, 'attached');
      expect(auth.methods, ['email', 'password']);
      await api.apiFetch('/api/pages');
      await settle();
      expect(auth.isAuthenticated, isFalse, reason: code);
      expect(storage.values['email'], isNull, reason: code);
      expect(auth.email, isNull);
    }
  });

  test('the address is the one the server sends, never one kept from before (ruling 11)', () async {
    final storage = FakeStorage()
      ..values['user'] = 'u1'
      ..values['refresh'] = 'r1'
      ..values['email'] = 'stale@example.com';
    final auth = build((req) async => http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r2', 'userId': 'u1', 'email': null, 'kind': 'invisible', 'methods': []}), 200), storage);
    await settle();
    expect(auth.email, isNull);
    expect(storage.values['email'], isNull);
  });

  test('« Continuer sans compte » forgets a stray refresh token: the new account is never pulled into an old one (review, minor 1)', () async {
    final storage = FakeStorage()..values['refresh'] = 'stale-from-1.2';
    final sent = <String>[];
    final auth = build((req) async {
      sent.add(req.url.path);
      if (req.url.path == '/api/auth/invisible') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r1', 'userId': body['id'], 'email': null, 'kind': 'invisible', 'methods': []}), 201);
      }
      return http.Response(jsonEncode({'accessToken': 'x', 'refreshToken': 'x', 'userId': 'old-account', 'email': 'old@example.com', 'kind': 'attached', 'methods': ['email']}), 200);
    }, storage);
    await settle();
    sent.clear();
    await auth.continueWithoutAccount();
    await settle();
    final id = auth.userId;
    expect(sent, ['/api/auth/invisible']);
    expect(storage.values['user'], id);
    expect(auth.kind, 'invisible');
  });

  test('signing out of an account born here before the server has it: forgotten on the phone, nothing asked of the server (review, minor 2)', () async {
    final storage = FakeStorage();
    final sent = <String>[];
    final auth = build((req) async {
      sent.add(req.url.path);
      throw http.ClientException('no network');
    }, storage);
    await settle();
    await auth.continueWithoutAccount();
    await settle();
    final id = auth.userId!;
    sent.clear();
    await auth.logout(); // the H25 « go back » after « Continuer sans compte »
    expect(sent, isEmpty);
    expect(auth.isAuthenticated, isFalse);
    expect(storage.values['user'], isNull);
    expect(storage.values['key:$id'], isNull, reason: 'no key left behind');
  });

  test('signing out offline never throws: the session is dropped on the phone all the same', () async {
    final storage = FakeStorage()
      ..values['user'] = 'u1'
      ..values['refresh'] = 'r1';
    final auth = build((req) async => throw http.ClientException('no network'), storage);
    await settle();
    await auth.logout();
    expect(auth.isAuthenticated, isFalse);
    expect(storage.values['refresh'], isNull);
  });

  test('the live channel saying the session ended ends it like a refused request (ruling 21)', () async {
    final storage = FakeStorage()
      ..values['user'] = 'u1'
      ..values['refresh'] = 'r1';
    final ws = FakeWs();
    final auth = build((req) async {
      if (req.url.path == '/api/auth/refresh' && storage.values['refresh'] == 'r1') {
        return http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r2', 'userId': 'u1', 'email': 'a@b.fr', 'kind': 'attached', 'methods': ['email']}), 200);
      }
      return http.Response('{"code":"session_revoked"}', 401);
    }, storage, ws: ws);
    await settle();
    expect(auth.isAuthenticated, isTrue);
    ws.receive('session:ended', {'code': 'session_revoked'});
    await settle();
    expect(auth.isAuthenticated, isFalse);
    expect(auth.sessionEnded, SessionEnd.revoked);
  });

  // --- chantier 9, lot 3: joining an account ---------------------------------

  group('joining an account (case 18)', () {
    const key = 'k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k';
    final joinedSession = jsonEncode({'accessToken': 'aA', 'refreshToken': 'rA', 'userId': 'A', 'email': 'moi@exemple.fr', 'kind': 'attached', 'methods': ['email'], 'added': 2});
    FakeStorage invisible() => FakeStorage()
      ..values['user'] = 'B'
      ..values['refresh'] = 'rB'
      ..values['key:B'] = key
      ..values['created:B'] = 'yes';
    http.Response sessionB() => http.Response(jsonEncode({'accessToken': 'aB', 'refreshToken': 'rB2', 'userId': 'B', 'email': null, 'kind': 'invisible', 'methods': []}), 200);

    test('the phone lands on the account it joined; its own session ending `joined` meanwhile is no news; the key goes', () async {
      final storage = invisible();
      final joins = <http.Request>[];
      final auth = build((req) async {
        switch (req.url.path) {
          case '/api/auth/refresh':
            return sessionB();
          case '/api/auth/join':
            joins.add(req);
            // A sync of the old account, refused meanwhile: the join itself.
            await api.apiFetch('/api/sync?since=0');
            return http.Response(joinedSession, 200);
          default:
            return http.Response('{"error":"Session ended","code":"joined"}', 401);
        }
      }, storage);
      await settle();
      final result = await auth.join('proof-token-0123456789abcdef', requestId: 'req-1');
      expect(result.added, 2);
      expect(jsonDecode(joins.single.body), {'token': 'proof-token-0123456789abcdef', 'requestId': 'req-1', 'key': key});
      expect(joins.single.headers['Authorization'], 'Bearer aB');
      expect([auth.isAuthenticated, auth.userId, auth.kind, auth.sessionEnded], [true, 'A', 'attached', null]);
      expect([storage.values['user'], storage.values['refresh'], storage.values['key:B']], ['A', 'rA', null]);
      expect(auth.takeJoinLanding()?.added, 2, reason: 'said once the account it joined has landed');
      expect(auth.takeJoinLanding(), isNull);
    });

    test('its answer lost: asked again, its session gone, it proves itself by the key, with the same number (case 22)', () async {
      final storage = invisible();
      final joins = <http.Request>[];
      var lost = true;
      final auth = build((req) async {
        if (req.url.path == '/api/auth/refresh') return sessionB();
        if (req.url.path != '/api/auth/join') return http.Response('{}', 404);
        joins.add(req);
        if (lost) {
          lost = false;
          throw http.ClientException('connection reset'); // done on the server, the answer lost
        }
        return req.headers['Authorization'] != null
            ? http.Response('{"error":"Session ended","code":"joined"}', 401)
            : http.Response(joinedSession, 200);
      }, storage);
      await settle();
      await expectLater(auth.join('proof-token-0123456789abcdef', requestId: 'req-1'), throwsA(isA<http.ClientException>()));
      expect(auth.userId, 'B', reason: 'nothing changed on the phone yet');
      final result = await auth.join('proof-token-0123456789abcdef', requestId: 'req-1');
      expect(result.added, 2);
      expect(jsonDecode(joins.last.body), {'id': 'B', 'requestId': 'req-1', 'key': key});
      expect(joins.last.headers['Authorization'], isNull);
      expect(auth.userId, 'A');
    });

    test('its answer lost while the app runs: the session that then says `joined` is this join — the phone lands, never the welcome screen (review, I1)', () async {
      final storage = invisible();
      var lost = true;
      final ws = FakeWs();
      final auth = build((req) async {
        if (req.url.path == '/api/auth/refresh') return lost ? sessionB() : http.Response('{"error":"x","code":"joined"}', 401);
        if (req.url.path == '/api/auth/join') {
          if (lost) {
            lost = false;
            throw http.ClientException('connection reset'); // done on the server, the answer lost
          }
          return req.headers['Authorization'] != null ? http.Response('{"error":"Session ended","code":"joined"}', 401) : http.Response(joinedSession, 200);
        }
        return http.Response('{"error":"Session ended","code":"joined"}', 401);
      }, storage, ws: ws);
      await settle();
      await expectLater(auth.join('proof-token-0123456789abcdef', requestId: 'req-1'), throwsA(isA<http.ClientException>()));
      ws.receive('session:ended', {'code': 'joined'}); // the network back: the old session says why it ended
      await settle();
      expect([auth.isAuthenticated, auth.userId, auth.sessionEnded], [true, 'A', null]);
      expect(storage.values['key:B'], isNull);
      expect(auth.takeJoinLanding()?.added, 2);
    });

    test('a server error (502) on « Continuer » is no refusal: the request stays, to ask again (review, I1)', () async {
      final storage = invisible();
      final auth = build((req) async => switch (req.url.path) {
            '/api/auth/refresh' => sessionB(),
            '/api/auth/join' => http.Response('Bad gateway', 502),
            _ => http.Response('{}', 404),
          }, storage);
      await settle();
      await expectLater(auth.join('proof-token-0123456789abcdef', requestId: 'req-1'), throwsA(isA<ApiException>()));
      expect((await SharedPreferences.getInstance()).getString('join_pending'), isNotNull);
    });

    test('the app closed before the answer came: the next launch asks again by the key and lands on the account joined', () async {
      final storage = invisible();
      SharedPreferences.setMockInitialValues({'join_pending': jsonEncode({'userId': 'B', 'requestId': 'req-1'})});
      final auth = build((req) async => switch (req.url.path) {
            '/api/auth/join' => http.Response(joinedSession, 200),
            _ => http.Response('{"error":"x","code":"joined"}', 401),
          }, storage);
      await settle();
      expect([auth.isAuthenticated, auth.userId, auth.sessionEnded], [true, 'A', null]);
      expect(storage.values['key:B'], isNull);
      expect((await SharedPreferences.getInstance()).getString('join_pending'), isNull);
    });
  });

  test('a deletion (elsewhere, here, or of the data a restored copy held) and an erasure with no copy left end with the copy forgotten; every other end keeps it', () {
    expect(SessionEnd.values.where((e) => !e.keepsCopy), [SessionEnd.accountDeleted, SessionEnd.deletedHere, SessionEnd.purged, SessionEnd.copyDeleted]);
  });

  group('the launch follows what the phone holds (chantier 9, lot 5)', () {
    const key = 'KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK';
    String profile(String userId, {String kind = 'invisible', String? copyOf}) =>
        jsonEncode({'accessToken': 'a', 'refreshToken': 'r2', 'userId': userId, 'kind': kind, 'methods': <String>[], 'email': null, 'copyOf': copyOf});
    late List<String> asked;
    Future<http.Response> Function(http.Request) server(Map<String, http.Response> routes) => (req) async {
          asked.add(req.url.path);
          return routes[req.url.path] ?? http.Response('{"error":"no route"}', 404);
        };
    setUp(() => asked = []);

    test('case 87, an app reinstalled: the key is still in the keychain, the copy is not — offered, never entered', () async {
      final storage = FakeStorage()..values.addAll({'user': 'u1', 'refresh': 'r1', 'key:u1': key});
      final auth = build(server({'/api/auth/refresh': http.Response(profile('u1'), 200)}), storage, copies: {});
      await settle();
      expect([auth.isLoading, auth.isAuthenticated, auth.userId], [false, false, null]);
      expect(auth.foundKeys.map((k) => [k.userId, k.device, k.synced]), [['u1', true, false]]);
      expect(asked, isEmpty, reason: 'nothing is opened without the person asking (principle 7)');
    });

    test('case 67, an update from 1.4.0: a token, no copy yet — it enters as before', () async {
      final storage = FakeStorage()..values.addAll({'user': 'u1', 'refresh': 'r1'});
      final auth = build(server({'/api/auth/refresh': http.Response(profile('u1', kind: 'attached'), 200)}), storage, copies: {});
      await settle();
      expect([auth.isAuthenticated, auth.userId, auth.kind], [true, 'u1', 'attached']);
    });

    test('case 84 by the keychain: the copy came with a backup and the key from another device — the same account goes on', () async {
      SharedPreferences.setMockInitialValues({'current_account': 'u9'});
      final storage = FakeStorage()..values.addAll({'synced:u9': key});
      final auth = build(server({'/api/auth/key': http.Response(profile('u9'), 200)}), storage, copies: {'u9'});
      await settle();
      expect([auth.isAuthenticated, auth.userId, auth.isInvisible], [true, 'u9', true]);
      expect([storage.values['user'], storage.values['key:u9']], ['u9', key], reason: 'the key is now in this phone\'s entry too');
      expect(asked, ['/api/auth/key'], reason: 'the server has the account: opened by the key, never created');
    });

    test('a keychain that cannot be read decides nothing; once it can, the launch goes on', () async {
      SharedPreferences.setMockInitialValues({'current_account': 'u1'});
      final storage = FakeStorage()..values.addAll({'user': 'u1', 'refresh': 'r1', 'key:u1': key})..locked = true;
      final auth = build(server({'/api/auth/refresh': http.Response(profile('u1'), 200)}), storage);
      await settle();
      expect([auth.isLoading, auth.isAuthenticated, auth.undecided], [true, false, true]);
      expect(asked, isEmpty);
      storage.locked = false;
      await auth.onForeground();
      await settle();
      expect([auth.isLoading, auth.isAuthenticated, auth.undecided, auth.userId], [false, true, false, 'u1']);
    });

    // Review of lot 5, M11: the account's key is on the phone only in the
    // entry Apple synchronizes (this device's was lost). The session is
    // reopened by this device's entry: it gets the key back.
    test('the stored account\'s key is only in the synchronized entry: it is written to this device\'s too', () async {
      SharedPreferences.setMockInitialValues({'current_account': 'u1'});
      final storage = FakeStorage()..values.addAll({'user': 'u1', 'refresh': 'r1', 'synced:u1': key, 'created:u1': 'yes'});
      final auth = build(server({'/api/auth/refresh': http.Response(profile('u1'), 200)}), storage);
      await settle();
      expect([auth.isAuthenticated, storage.values['key:u1']], [true, key]);
    });

    test('a provider disposed leaves none of its hooks on the service (review of lot 5, M12)', () async {
      final auth = build(server({}), FakeStorage());
      await settle();
      expect([api.onKeysMerged, api.onOwnJoin, api.onOwnKeysJoin, api.onSessionEnded, api.onTokensRefreshed].every((h) => h != null), isTrue);
      auth.dispose();
      expect([api.onKeysMerged, api.onOwnJoin, api.onOwnKeysJoin, api.onSessionEnded, api.onTokensRefreshed], everyElement(isNull));
    });

    test('an end that is final is remembered: the next launch opens on the welcome screen with it, without showing the copy again', () async {
      SharedPreferences.setMockInitialValues({'current_account': 'u1'});
      final storage = FakeStorage()..values.addAll({'user': 'u1', 'refresh': 'r1', 'key:u1': key, 'created:u1': 'yes'});
      final refused = server({'/api/auth/refresh': http.Response('{"error":"x","code":"identity_added"}', 401)});
      var auth = build(refused, storage);
      await settle();
      expect([auth.isAuthenticated, auth.sessionEnded, auth.endedUserId], [false, SessionEnd.identityAdded, 'u1']);
      expect((await SharedPreferences.getInstance()).getString('account_end_u1'), 'identityAdded');
      expect(storage.values['key:u1'], key, reason: 'the copy and its key wait for the person\'s choice');

      asked.clear();
      auth = build(refused, storage);
      await settle();
      expect([auth.isLoading, auth.isAuthenticated, auth.sessionEnded, auth.endedUserId], [false, false, SessionEnd.identityAdded, 'u1']);
      expect(asked, isEmpty, reason: 'no copy shown then taken away');
      expect(auth.foundKeys, isEmpty, reason: 'its own key is not offered again');
    });

    // Review of lot 5, C1: « Continuer sans compte avec les trackers de cet
    // appareil » belongs to a phone that was in the account without an
    // identity — never to a session of the account that has one.
    test('going on apart is offered to a phone that was in the invisible account, and remembered with the end', () async {
      SharedPreferences.setMockInitialValues({'current_account': 'u1'});
      final storage = FakeStorage()..values.addAll({'user': 'u1', 'refresh': 'r1', 'key:u1': key, 'created:u1': 'yes'});
      final refused = server({'/api/auth/refresh': http.Response('{"error":"x","code":"identity_added"}', 401)});
      var auth = build(refused, storage);
      await settle();
      expect([auth.sessionEnded, auth.canContinueApart], [SessionEnd.identityAdded, true]);
      auth = build(refused, storage);
      await settle();
      expect([auth.sessionEnded, auth.canContinueApart], [SessionEnd.identityAdded, true], reason: 'at the next launches too');
    });

    test('…never to a session of an account that has an identity, whatever its end is called', () async {
      SharedPreferences.setMockInitialValues({'current_account': 'u1'});
      final storage = FakeStorage()..values.addAll({'user': 'u1', 'refresh': 'r1'});
      var live = true;
      var auth = build((req) async {
        asked.add(req.url.path);
        if (req.url.path == '/api/auth/refresh' && live) return http.Response(profile('u1', kind: 'attached'), 200);
        return http.Response('{"error":"x","code":"identity_added"}', 401);
      }, storage);
      await settle();
      expect([auth.isAuthenticated, auth.isInvisible], [true, false]);
      live = false;
      await api.apiFetch('/api/pages');
      await settle();
      expect([auth.isAuthenticated, auth.sessionEnded, auth.canContinueApart], [false, SessionEnd.identityAdded, false]);
      await expectLater(auth.continueWithCopy(), throwsStateError);
      auth = build((req) async => http.Response('{"error":"x","code":"identity_added"}', 401), storage);
      await settle();
      expect(auth.canContinueApart, isFalse, reason: 'nor at the next launch');
    });

    test('…and forgotten once the person enters an account', () async {
      SharedPreferences.setMockInitialValues({'account_end_u1': 'identityAdded', 'current_account': 'u1'});
      final storage = FakeStorage()..values.addAll({'user': 'u1', 'key:u1': key});
      final auth = build(server({'/api/auth/login': http.Response(profile('u1', kind: 'attached'), 200)}), storage);
      await settle();
      await auth.login('a@example.com', 'password');
      final prefs = await SharedPreferences.getInstance();
      expect([auth.isAuthenticated, prefs.getString('account_end_u1'), prefs.getString('current_account')], [true, null, 'u1']);
    });

    test('the mark of the current account: set on entering, kept when the server closes the session, gone on signing out', () async {
      final storage = FakeStorage();
      var auth = build(server({'/api/auth/invisible': http.Response(profile('ignored'), 201)}), storage, copies: {});
      await settle();
      await auth.continueWithoutAccount();
      final id = auth.userId!;
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('current_account'), id);
      await auth.logout();
      expect(prefs.getString('current_account'), isNull);

      SharedPreferences.setMockInitialValues({'current_account': 'u1'});
      final attached = FakeStorage()..values.addAll({'user': 'u1', 'refresh': 'r1'});
      auth = build(server({'/api/auth/refresh': http.Response('{"error":"x","code":"session_revoked"}', 401)}), attached);
      await settle();
      expect([auth.isAuthenticated, (await SharedPreferences.getInstance()).getString('current_account')], [false, 'u1'], reason: 'its copy waits for the reconnection (H25)');
    });

    group('the synchronized entry is written only on the server\'s word, at this launch', () {
      Future<FakeStorage> launched(Map<String, http.Response> routes, {bool created = true}) async {
        SharedPreferences.setMockInitialValues({'current_account': 'u1'});
        final storage = FakeStorage()..values.addAll({'user': 'u1', 'refresh': 'r1', 'key:u1': key});
        if (created) storage.values['created:u1'] = 'yes';
        build(server(routes), storage);
        await settle();
        return storage;
      }

      test('an invisible account the server has: written', () async {
        final storage = await launched({'/api/auth/refresh': http.Response(profile('u1'), 200)});
        expect(storage.values['synced:u1'], key);
      });

      test('an account with an identity: never', () async {
        final storage = await launched({'/api/auth/refresh': http.Response(profile('u1', kind: 'attached'), 200)});
        expect(storage.values.containsKey('synced:u1'), isFalse);
      });

      test('not while the server could not be reached (the account may have gone elsewhere)', () async {
        final storage = await launched({});
        expect(storage.values.containsKey('synced:u1'), isFalse);
      });

      test('a provisional account (a copy of an invisible account still in use): not written', () async {
        final storage = await launched({
          '/api/auth/refresh': http.Response(profile('u1', copyOf: 'origin'), 200),
          '/api/auth/copy/status': http.Response('{"state":"invisible","id":"origin","idle":false}', 200),
        });
        expect(storage.values.containsKey('synced:u1'), isFalse);
        expect(asked, contains('/api/auth/copy/status'));
      });

      test('a copy whose original is idle, attached or gone is an ordinary account: written', () async {
        for (final fate in ['{"state":"invisible","id":"origin","idle":true}', '{"state":"attached"}', '{"state":"purged"}', '{"state":"unknown"}']) {
          final storage = await launched({
            '/api/auth/refresh': http.Response(profile('u1', copyOf: 'origin'), 200),
            '/api/auth/copy/status': http.Response(fate, 200),
          });
          expect(storage.values['synced:u1'], key, reason: fate);
        }
      });

      test('a copy whose original\'s fate cannot be asked: nothing written on a guess', () async {
        final storage = await launched({'/api/auth/refresh': http.Response(profile('u1', copyOf: 'origin'), 200)});
        expect(storage.values.containsKey('synced:u1'), isFalse);
      });

      // Review of lot 5, M1: « once per launch » was one flag for every
      // account. One entered later in the same launch had no synchronized
      // entry until the app was started again.
      test('each account its own: one entered later in the same launch (found by its key) gets its entry too', () async {
        const other = 'k9k9k9k9k9k9k9k9k9k9k9k9k9k9k9k9k9k9k9k9k9k';
        SharedPreferences.setMockInitialValues({'current_account': 'u1'});
        final storage = FakeStorage()..values.addAll({'user': 'u1', 'refresh': 'r1', 'key:u1': key, 'created:u1': 'yes', 'key:u2': other});
        final auth = build(server({'/api/auth/refresh': http.Response(profile('u1'), 200), '/api/auth/key': http.Response(profile('u2'), 200)}), storage);
        await settle();
        expect(storage.values['synced:u1'], key);
        await auth.enterFound(const FoundAccount(entry: KeyEntry(userId: 'u2', key: other, device: true, synced: false), state: 'invisible', accountId: 'u2', trackers: 1, points: 1));
        await settle();
        expect([auth.userId, storage.values['synced:u2']], ['u2', other]);
      });

      // Review of lot 5, M2: the key is read before the server is asked
      // about the original, and written after. Meanwhile the account may
      // have got an identity here: nothing is written for it then.
      test('the account got an identity while the server was asked: its key is not written back, on any device', () async {
        SharedPreferences.setMockInitialValues({'current_account': 'u1'});
        final storage = FakeStorage()..values.addAll({'user': 'u1', 'refresh': 'r1', 'key:u1': key, 'created:u1': 'yes'});
        final answer = Completer<http.Response>();
        final auth = build((req) async {
          asked.add(req.url.path);
          return switch (req.url.path) {
            '/api/auth/refresh' => http.Response(profile('u1', copyOf: 'origin'), 200),
            '/api/auth/copy/status' => answer.future,
            '/api/auth/attach' => http.Response(jsonEncode({'userId': 'u1', 'email': 'a@b.fr', 'kind': 'attached', 'methods': ['email']}), 200),
            _ => http.Response('{}', 404),
          };
        }, storage);
        await settle();
        await auth.attach('proof-token');
        expect(storage.values['key:u1'], isNull);
        answer.complete(http.Response('{"state":"purged"}', 200));
        await settle();
        expect(storage.values.containsKey('synced:u1'), isFalse);
      });

      // Review of lot 5, M10: an account made from a copy that gets an
      // identity is no copy of anything any more (the server forgets its
      // original too): the original's copy, kept hidden for a return that
      // will not happen, leaves the phone.
      test('an account made from a copy gets an identity: its original\'s copy leaves the phone', () async {
        SharedPreferences.setMockInitialValues({'current_account': 'u1'});
        final storage = FakeStorage()..values.addAll({'user': 'u1', 'refresh': 'r1', 'key:u1': key, 'created:u1': 'yes'});
        final auth = build(server({
          '/api/auth/refresh': http.Response(profile('u1', copyOf: 'origin'), 200),
          '/api/auth/copy/status': http.Response('{"state":"invisible","id":"origin","idle":false}', 200),
          '/api/auth/attach': http.Response(jsonEncode({'userId': 'u1', 'email': 'a@b.fr', 'kind': 'attached', 'methods': ['email']}), 200),
        }), storage);
        final gone = <String>[];
        api.onOriginGone = (id) async => gone.add(id);
        await settle();
        expect(gone, isEmpty, reason: 'provisional: its original\'s copy waits for the return');
        await auth.attach('proof-token');
        expect(gone, ['u1']);
      });
    });

    test('its account joined by the key into another: the phone goes on, on the one that stays, and it is said once', () async {
      SharedPreferences.setMockInitialValues({'current_account': 'u1'});
      final storage = FakeStorage()..values.addAll({'user': 'u1', 'refresh': 'r1', 'key:u1': key, 'created:u1': 'yes'});
      final auth = build(server({
        '/api/auth/refresh': http.Response('{"error":"x","code":"keys_merged"}', 401),
        '/api/auth/key': http.Response(jsonEncode({...jsonDecode(profile('u2')) as Map, 'moved': true}), 200),
      }), storage);
      await settle();
      expect([auth.isAuthenticated, auth.userId, auth.sessionEnded], [true, 'u2', null]);
      expect([storage.values['user'], storage.values['key:u2'], storage.values['key:u1']], ['u2', key, null]);
      expect((await SharedPreferences.getInstance()).getString('current_account'), 'u2');
      expect([auth.takeKeysMerged(), auth.takeKeysMerged()], [true, false]);
    });
  });

  group('a copy restored without its key (chantier 9, lot 5, case 85)', () {
    const origin = 'aaaaaaaa-0000-4000-8000-00000000000a';
    final uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    late List<http.Request> asked;
    late List<Map<String, dynamic>> copies; // the bodies POST /api/auth/copy received
    late List<Map<String, Object?>> clones;
    var cloneFails = false;
    var cloned = <String>{}; // copies already on the phone when the app starts
    Completer<void>? holdStatus; // the server's answer about the account, held back
    late Map<String, List<http.Response>> answers; // path → answers in turn (the last repeats); none: no network
    late FakeStorage storage;

    Map<String, dynamic> export({List<String> pages = const ['p1']}) => {
          'pages': [
            for (final id in pages)
              {'id': id, 'title': 'T-$id', 'palette': null, 'keepFree': false, 'legends': [{'id': 'l-$id', 'color': '#AAAAAA', 'label': 'Oui'}], 'cells': [[2026, 3, 1, '#AAAAAA', null, 5]]},
          ],
          'settings': {'theme': 'ocean'},
        };

    http.Response session(Map<String, dynamic> body, {int status = 201, String? copyOf = origin, bool provisional = true}) => http.Response(
        jsonEncode({'accessToken': 'a', 'refreshToken': 'r', 'userId': body['id'], 'kind': 'invisible', 'methods': <String>[], 'email': null, 'copyOf': copyOf, 'provisional': provisional}), status);

    /// The app starts on a phone that holds the copy of [origin], its mark, and nothing in its secure storage.
    Future<AuthProvider> launch({bool synced = false, int upTo = 4, bool fullCopy = true}) async {
      SharedPreferences.setMockInitialValues({'current_account': origin, ...await prefsNow()});
      storage.usesSynced = synced;
      asked = [];
      api = ApiService.custom(
        client: MockClient((req) async {
          asked.add(req);
          if (req.url.path == '/api/auth/copy/status' && holdStatus != null) await holdStatus!.future;
          final list = answers[req.url.path];
          if (list == null) throw http.ClientException('no network');
          final answer = list.length > 1 ? list.removeAt(0) : list.first;
          if (req.url.path == '/api/auth/copy') {
            final body = jsonDecode(req.body) as Map<String, dynamic>;
            copies.add(body);
            if (answer.statusCode == 299) return session(body); // « made as sent »
            if (answer.statusCode == 298) return session(body, status: 200); // « it existed already »
            if (answer.statusCode == 297) return session(body, copyOf: null, provisional: false);
          }
          if (answer.statusCode == 599) throw http.ClientException('answer lost');
          return answer;
        }),
        tokens: storage,
        keys: storage,
      );
      api.copyOf = (userId) async => userId == origin && fullCopy ? (body: export(), upTo: upTo) : null;
      api.cloneCopy = ({required source, required newUserId, required ids, required upTo, required keepOrigin}) async {
        if (cloneFails) throw StateError('disk full');
        clones.add({'source': source, 'newUserId': newUserId, 'pages': Map.of(ids.pages), 'upTo': upTo, 'keepOrigin': keepOrigin});
        return DateTime(2026, 3, 12);
      };
      final auth = AuthProvider.custom(api: api, ws: FakeWs(), storage: storage, copiesOnPhone: () async => {origin, ...clones.map((c) => c['newUserId'] as String), ...cloned});
      await settle();
      return auth;
    }

    setUp(() {
      storage = FakeStorage();
      copies = [];
      clones = [];
      cloneFails = false;
      cloned = {};
      holdStatus = null;
      answers = {};
      kept = {};
    });
    final made = http.Response('', 299);
    final existed = http.Response('', 298);
    final madeFresh = http.Response('', 297);
    final lost = http.Response('', 599);
    http.Response fate(Map<String, dynamic> f) => http.Response(jsonEncode(f), 200);

    // Review of lot 5, I2 and C3 (plan, choice 10): a key the server
    // refuses for good, with the account's whole copy still on the phone,
    // is a copy without its key — never the door.
    group('a key refused for good', () {
      const key = 'k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k';
      http.Response no(String code, [int status = 401]) => http.Response('{"error":"x","code":"$code"}', status);
      setUp(() => storage.values.addAll({'user': origin, 'key:$origin': key, 'created:$origin': 'yes'}));

      test('at launch: the app goes on, on the copy, and what became of its account decides', () async {
        answers = {'/api/auth/key': [no('invalid')], '/api/auth/copy/status': [fate({'state': 'purged'})], '/api/auth/copy': [madeFresh]};
        final auth = await launch();
        expect(asked.map((r) => r.url.path), ['/api/auth/key', '/api/auth/copy/status', '/api/auth/copy']);
        expect([auth.isAuthenticated, auth.copyOnly, auth.userId, auth.sessionEnded], [true, false, copies.single['id'], null]);
        expect([storage.values['key:$origin'], copies.single['origin'], copies.single['id'] != origin], [null, origin, true]);
      });

      test('its return refused for good (joined by the key, then that account erased): the same — never « offline » for ever', () async {
        answers = {
          '/api/auth/key': [no('purged')],
          '/api/auth/copy': [no('keys_merged'), madeFresh],
          '/api/auth/copy/status': [fate({'state': 'purged'})],
        };
        final auth = await launch();
        expect(copies.map((c) => c['id'] == origin), [true, false], reason: 'under its id first, then as a copy without its key');
        expect([auth.isAuthenticated, auth.copyOnly, auth.userId], [true, false, copies.last['id']]);
      });

      test('in the middle of a session: the app stays open on the copy', () async {
        storage.values['refresh'] = 'r1';
        answers = {
          '/api/auth/refresh': [session({'id': origin}, status: 200, copyOf: null, provisional: false), no('invalid')],
          '/api/pages': [no('invalid')],
          '/api/auth/key': [no('invalid')],
          '/api/auth/copy/status': [fate({'state': 'invisible', 'id': origin, 'idle': false})],
        };
        final auth = await launch();
        expect([auth.isAuthenticated, auth.copyOnly], [true, false]);
        await api.apiFetch('/api/pages');
        await settle();
        expect([auth.isAuthenticated, auth.copyOnly, auth.userId, auth.sessionEnded], [true, true, origin, null]);
        expect(storage.values['key:$origin'], isNull, reason: 'a key that opens nothing is not kept');
      });

      test('without the whole copy on the phone: case 7\'s last sentence, as before', () async {
        answers = {'/api/auth/key': [no('invalid')]};
        final auth = await launch(fullCopy: false);
        expect([auth.isAuthenticated, auth.copyOnly, auth.sessionEnded], [false, false, SessionEnd.notFound]);
      });
    });

    test('the app opens on the copy, without a session: nothing is renewed, requests wait as offline', () async {
      final auth = await launch();
      expect([auth.isAuthenticated, auth.userId, auth.copyOnly, auth.isOffline, auth.isInvisible], [true, origin, true, true, true]);
      expect(asked.map((r) => r.url.path), ['/api/auth/copy/status'], reason: 'only what became of its account is asked');
      await expectLater(api.apiFetch('/api/sync?since=0'), throwsA(isA<ApiUnreachable>()));
      expect(asked.length, 1, reason: 'no request leaves without a session');
    });

    test('its account still exists, invisible: a provisional account is made of the copy — new ids, the original remembered — and it is said once', () async {
      answers = {'/api/auth/copy/status': [fate({'state': 'invisible', 'id': origin, 'idle': false})], '/api/auth/copy': [made]};
      final auth = await launch();
      final sent = copies.single;
      expect([sent['origin'], sent['id'] != origin, uuid.hasMatch(sent['id'] as String), (sent['key'] as String).length], [origin, true, true, 43]);
      final page = (sent['pages'] as List).single as Map;
      expect([page['origin'], page['id'] != 'p1', (page['legends'] as List).single['id'] != 'l-p1', page['title']], ['p1', true, true, 'T-p1']);
      expect([auth.isAuthenticated, auth.userId, auth.copyOnly, auth.isOffline], [true, sent['id'], false, false]);
      expect([storage.values['user'], storage.values['key:${sent['id']}'], storage.values['created:${sent['id']}']], [sent['id'], sent['key'], 'yes']);
      expect(clones, [{'source': origin, 'newUserId': sent['id'], 'pages': {'p1': page['id']}, 'upTo': 4, 'keepOrigin': true}]);
      final prefs = await SharedPreferences.getInstance();
      expect([prefs.getString('current_account'), prefs.getString('copy_pending')], [sent['id'], null]);
      expect(storage.values.keys.where((k) => k.startsWith('synced:')), isEmpty, reason: 'a provisional account has no synchronized entry');
      final notice = auth.takeCopyNotice();
      expect([notice?.at, auth.takeCopyNotice()], [DateTime(2026, 3, 12), null], reason: '« à jour au 12 mars », once');
    });

    test('its account has an identity now: the copy is not shown — sign in; remembered for the next launches', () async {
      answers = {'/api/auth/copy/status': [fate({'state': 'attached'})]};
      var auth = await launch();
      expect([auth.isAuthenticated, auth.copyOnly, auth.sessionEnded, auth.endedUserId], [false, false, SessionEnd.copyOfAccount, origin]);
      expect([copies, SessionEnd.copyOfAccount.keepsCopy], [isEmpty, true], reason: 'the copy waits for that sign-in, hidden');
      kept = {'account_end_$origin': 'copyOfAccount'};
      answers = {};
      auth = await launch();
      expect([auth.isAuthenticated, auth.sessionEnded, auth.endedUserId], [false, SessionEnd.copyOfAccount, origin]);
      expect(asked, isEmpty, reason: 'not shown again, not asked again');
    });

    test('case 86: its data was deleted on request — never brought back; the copy is erased and the date said', () async {
      answers = {'/api/auth/copy/status': [fate({'state': 'deleted', 'at': '2026-03-03T10:00:00.000Z'})]};
      final auth = await launch();
      expect([auth.isAuthenticated, auth.sessionEnded, SessionEnd.copyDeleted.keepsCopy], [false, SessionEnd.copyDeleted, false]);
      expect(auth.copyDeletedAt, DateTime.utc(2026, 3, 3, 10));
      expect(jsonDecode(asked.single.body), {'id': origin, 'copy': true}, reason: 'asked as a copy: the server counts the one it refuses (review of lot 5, I8)');
      expect([auth.takeCopyDeleted(), auth.takeCopyDeleted()], [true, false], reason: 'to be said once, wherever the app is then (review of lot 5, I9)');
      expect([copies, (await SharedPreferences.getInstance()).getString('current_account')], [isEmpty, null]);
    });

    test('its account was erased by the server, or never known: the copy becomes an account again, without a word', () async {
      for (final state in ['purged', 'unknown']) {
        copies.clear();
        clones.clear();
        answers = {'/api/auth/copy/status': [fate({'state': state})], '/api/auth/copy': [madeFresh]};
        storage = FakeStorage();
        final auth = await launch();
        expect([auth.isAuthenticated, auth.copyOnly, auth.userId], [true, false, copies.single['id']], reason: state);
        expect([clones.single['keepOrigin'], auth.takeCopyNotice()], [false, null], reason: 'nothing of the old account stays, nothing is said (case 7)');
      }
    });

    // Review of lot 5, I3: between the server's answer and the copy made
    // on the phone, nothing of the new account is kept — its session would
    // send one account's queue to the other.
    group('between the server\'s answer and the phone\'s copy', () {
      const pendingId = '99999999-9999-4999-8999-999999999999';
      const pendingKey = 'p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p';

      test('the copy cannot be made on the phone: no session is kept, the app stays on the old copy; the next try finishes', () async {
        answers = {'/api/auth/copy/status': [fate({'state': 'invisible', 'id': origin, 'idle': false})], '/api/auth/copy': [made, existed]};
        cloneFails = true;
        final auth = await launch();
        expect([auth.isAuthenticated, auth.copyOnly, auth.userId, api.withoutSession], [true, true, origin, true]);
        expect([storage.values['user'], storage.values['refresh'], api.accessToken], [null, null, null], reason: 'nothing of the new account opens anything yet');
        await expectLater(api.apiFetch('/api/sync?since=0'), throwsA(isA<ApiUnreachable>()));
        cloneFails = false;
        await auth.settleCopy();
        expect([auth.copyOnly, auth.userId, storage.values['user']], [false, copies.first['id'], copies.first['id']]);
        expect(copies.map((c) => c['id']).toSet().length, 1, reason: 'the same copy, the same account');
      });

      test('an app killed there (its id kept, no copy of it): the launch goes back to the copy and finishes — never the welcome screen offering its own trackers', () async {
        kept = {'copy_pending': jsonEncode({'origin': origin, 'id': pendingId, 'ids': {'pages': {'p1': 'n1'}, 'legends': {'l-p1': 'nl1'}}, 'said': true, 'asked': false, 'firstUpTo': 4})};
        storage.values.addAll({'user': pendingId, 'refresh': 'r-new', 'key:$pendingId': pendingKey});
        answers = {'/api/auth/copy': [existed]};
        final auth = await launch();
        expect(asked.map((r) => r.url.path), ['/api/auth/copy'], reason: 'neither a renewal for an account that has no copy here, nor a new account');
        expect([copies.single['id'], copies.single['key']], [pendingId, pendingKey]);
        expect([auth.isAuthenticated, auth.copyOnly, auth.userId], [true, false, pendingId]);
        expect(clones.single['newUserId'], pendingId);
        expect(auth.takeCopyNotice(), isNotNull, reason: '« Ces trackers viennent d\'une sauvegarde… », still said once');
      });

      test('the key of the account being made is never offered as trackers found', () async {
        kept = {'copy_pending': jsonEncode({'origin': origin, 'id': pendingId, 'ids': <String, dynamic>{}, 'said': true, 'asked': false, 'firstUpTo': 4})};
        storage.values['key:$pendingId'] = pendingKey;
        final auth = await launch(); // no network: the copy stays open
        expect([auth.copyOnly, auth.foundKeys], [true, isEmpty]);
        await auth.onForeground();
        expect(auth.foundKeys, isEmpty);
        expect(await auth.newlyFound(), isNull);
      });

      test('an app killed once the session was kept: the launch enters the new account, the copy pending is forgotten, the notice still said once', () async {
        kept = {'copy_pending': jsonEncode({'origin': origin, 'id': pendingId, 'ids': <String, dynamic>{}, 'said': true, 'asked': false, 'firstUpTo': 4})};
        storage.values.addAll({'user': pendingId, 'refresh': 'r-new', 'key:$pendingId': pendingKey, 'created:$pendingId': 'yes'});
        cloned = {pendingId};
        answers = {'/api/auth/refresh': [session({'id': pendingId}, status: 200)]};
        final auth = await launch();
        final prefs = await SharedPreferences.getInstance();
        expect([auth.isAuthenticated, auth.copyOnly, auth.userId], [true, false, pendingId]);
        expect([prefs.getString('copy_pending'), prefs.getString('current_account')], [null, pendingId]);
        expect([auth.takeCopyNotice() != null, auth.takeCopyNotice()], [true, null]);
      });
    });

    test('without a network nothing is decided: the copy stays open; once the server answers, the account is made', () async {
      final auth = await launch();
      expect([auth.copyOnly, copies], [true, isEmpty]);
      answers = {'/api/auth/copy/status': [fate({'state': 'invisible', 'id': origin, 'idle': false})], '/api/auth/copy': [made]};
      await auth.settleCopy();
      expect([auth.copyOnly, copies.length], [false, 1]);
    });

    test('an answer lost: the same copy again — same account, same key, same ids — never an empty account in its place', () async {
      answers = {'/api/auth/copy/status': [fate({'state': 'invisible', 'id': origin, 'idle': false})], '/api/auth/copy': [lost, existed]};
      final auth = await launch(upTo: 4);
      expect([auth.copyOnly, copies.length], [true, 1], reason: 'not answered: still on the copy');
      expect(asked.map((r) => r.url.path), isNot(contains('/api/auth/invisible')));
      api.copyOf = (userId) async => (body: export(pages: ['p1', 'p2']), upTo: 9); // a tracker made meanwhile
      await auth.settleCopy();
      expect(copies.length, 2);
      expect([copies[1]['id'], copies[1]['key']], [copies[0]['id'], copies[0]['key']]);
      expect(((copies[1]['pages'] as List).first as Map)['id'], ((copies[0]['pages'] as List).first as Map)['id'], reason: 'a tracker keeps the id it was first given');
      expect([auth.copyOnly, auth.userId, clones.single['upTo']], [false, copies[0]['id'], 4],
          reason: 'the account existed already: every gesture made since the first try follows');
      expect(asked.where((r) => r.url.path == '/api/auth/copy/status').length, 1, reason: 'a copy already sent is not asked about again');
    });

    test('on an iPhone the key most often arrives just after a restore: the provisional account waits 10 minutes for it', () async {
      answers = {'/api/auth/copy/status': [fate({'state': 'invisible', 'id': origin, 'idle': false})], '/api/auth/copy': [made]};
      final auth = await launch(synced: true);
      expect([auth.copyOnly, copies], [true, isEmpty], reason: 'not yet');
      await auth.settleCopy();
      expect(copies, isEmpty, reason: 'still within its 10 minutes');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('copy_waiting_$origin', DateTime.now().millisecondsSinceEpoch - 11 * 60 * 1000);
      await auth.settleCopy();
      expect([auth.copyOnly, copies.length], [false, 1]);
    });

    // The reviewer of lot 5 on the ruling « 10 minutes at most »: nothing
    // made the ten minutes end by themselves — an app left open stayed on
    // the copy, « hors ligne », until it went to the background and back.
    test('…and when the ten minutes are over the account is made, the app left open: no return to the foreground is needed', () async {
      kept = {'copy_waiting_$origin': DateTime.now().millisecondsSinceEpoch - (10 * 60 * 1000 - 300)};
      answers = {'/api/auth/copy/status': [fate({'state': 'invisible', 'id': origin, 'idle': false})], '/api/auth/copy': [made]};
      final auth = await launch(synced: true);
      expect([auth.copyOnly, copies], [true, isEmpty], reason: 'three tenths of a second left');
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      expect([auth.copyOnly, copies.length], [false, 1]);
    });

    test('…unless a gesture needs an account on the server now', () async {
      answers = {'/api/auth/copy/status': [fate({'state': 'invisible', 'id': origin, 'idle': false})], '/api/auth/copy': [made]};
      final auth = await launch(synced: true);
      await auth.settleCopy(now: true);
      expect([auth.copyOnly, copies.length], [false, 1]);
    });

    // Review of lot 5, M5: the copy is being settled (the app just came
    // back to the foreground) when a gesture asks for it now — told to wait
    // behind the first, it would hear « Il faut une connexion » while online.
    test('…even while the copy is already being settled: the gesture waits for it, then asks once more', () async {
      answers = {'/api/auth/copy/status': [fate({'state': 'invisible', 'id': origin, 'idle': false})], '/api/auth/copy': [made]};
      final auth = await launch(synced: true); // the ten minutes have just begun
      holdStatus = Completer<void>();
      final first = auth.settleCopy();
      final gesture = auth.settleCopy(now: true);
      holdStatus!.complete();
      await Future.wait([first, gesture]);
      expect([auth.copyOnly, copies.length], [false, 1]);
    });

    // Review of lot 5, M7: the copy had been sent (its answer lost) when
    // the key of its account arrives after all. The account it was to
    // become is not wanted any more: its pending mark and its key go — that
    // key must never be offered later as « trackers of another device ».
    test('the key arrives after the copy was sent: what was kept for the account it was to become goes', () async {
      const pendingId = '99999999-9999-4999-8999-999999999999';
      kept = {'copy_pending': jsonEncode({'origin': origin, 'id': pendingId, 'ids': <String, dynamic>{}, 'said': true, 'asked': false, 'firstUpTo': 4})};
      storage.values['key:$pendingId'] = 'p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p0p';
      answers = {
        '/api/auth/key': [http.Response(jsonEncode({'accessToken': 'a', 'refreshToken': 'r', 'userId': origin, 'kind': 'invisible', 'methods': <String>[], 'email': null, 'copyOf': null}), 200)],
      };
      final auth = await launch(); // the copy cannot go again: no answer to /copy
      expect(auth.copyOnly, isTrue);
      storage.values['synced:$origin'] = 'KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK';
      await auth.onForeground();
      await settle();
      final prefs = await SharedPreferences.getInstance();
      expect([auth.copyOnly, auth.userId, prefs.getString('copy_pending'), storage.values['key:$pendingId']], [false, origin, null, null]);
      expect(auth.foundKeys, isEmpty);
      expect(auth.takeCopyNotice(), isNull, reason: 'the same account goes on: nothing came from a backup to say');
    });

    // Review of lot 5, M6: a copy that was on its way for ANOTHER account
    // (left by an earlier state of the phone) made the first try fail.
    test('a copy pending that is another account\'s is dropped, and this copy goes at the first try', () async {
      kept = {'copy_pending': jsonEncode({'origin': 'someone-else', 'id': 'stale-id', 'ids': <String, dynamic>{}, 'said': false, 'asked': false})};
      storage.values['key:stale-id'] = 'SSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSS';
      answers = {'/api/auth/copy/status': [fate({'state': 'purged'})], '/api/auth/copy': [madeFresh]};
      final auth = await launch();
      expect([auth.copyOnly, copies.length, copies.single['origin'], copies.single['id'] != 'stale-id'], [false, 1, origin, true]);
      expect(storage.values['key:stale-id'], isNull, reason: 'the key kept for the account that was never made goes');
    });

    test('the key arrives meanwhile (the keychain copied it): the same account goes on, no provisional one (case 84)', () async {
      answers = {
        '/api/auth/copy/status': [fate({'state': 'invisible', 'id': origin, 'idle': false})],
        '/api/auth/key': [http.Response(jsonEncode({'accessToken': 'a', 'refreshToken': 'r', 'userId': origin, 'kind': 'invisible', 'methods': <String>[], 'email': null, 'copyOf': null}), 200)],
      };
      final auth = await launch(synced: true);
      storage.values['synced:$origin'] = 'KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK';
      await auth.onForeground();
      await settle();
      expect([auth.isAuthenticated, auth.copyOnly, auth.userId, auth.isOffline], [true, false, origin, false]);
      expect([copies, storage.values['user'], storage.values['key:$origin']], [isEmpty, origin, 'KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK']);
    });

    test('the server refuses the copy after all: deleted meanwhile, or attached; an id in use is given again', () async {
      answers = {'/api/auth/copy/status': [fate({'state': 'invisible', 'id': origin, 'idle': false})], '/api/auth/copy': [http.Response('{"error":"x","code":"deleted","at":"2026-03-03T10:00:00.000Z"}', 409)]};
      var auth = await launch();
      expect([auth.sessionEnded, auth.copyDeletedAt], [SessionEnd.copyDeleted, DateTime.utc(2026, 3, 3, 10)]);
      expect(storage.values.keys.where((k) => k.startsWith('key:')), isEmpty, reason: 'the key made for it is not kept');

      storage = FakeStorage();
      copies.clear();
      answers = {'/api/auth/copy/status': [fate({'state': 'invisible', 'id': origin, 'idle': false})], '/api/auth/copy': [http.Response('{"error":"x","code":"attached"}', 409)]};
      auth = await launch();
      expect(auth.sessionEnded, SessionEnd.copyOfAccount);

      storage = FakeStorage();
      copies.clear();
      answers = {'/api/auth/copy/status': [fate({'state': 'invisible', 'id': origin, 'idle': false})], '/api/auth/copy': [http.Response('{"error":"x","code":"ids_taken"}', 409), made]};
      auth = await launch();
      expect(auth.copyOnly, isTrue);
      await auth.settleCopy();
      expect([auth.copyOnly, copies.length], [false, 2]);
      expect(((copies[1]['pages'] as List).first as Map)['id'], isNot(((copies[0]['pages'] as List).first as Map)['id']), reason: 'new ids for its trackers');
      expect(copies[1]['id'], copies[0]['id'], reason: 'the same account');
    });
  });

  group('two invisible accounts joined by the key (chantier 9, lot 5, cases 81 and 82)', () {
    const kB = 'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';
    const kY = 'YYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYY';
    const found = FoundAccount(entry: KeyEntry(userId: 'Y', key: kY, device: false, synced: true), state: 'invisible', accountId: 'Y', trackers: 3, points: 210);
    String profile(String userId, [Map<String, dynamic> more = const {}]) =>
        jsonEncode({'accessToken': 'a$userId', 'refreshToken': 'r$userId', 'userId': userId, 'kind': 'invisible', 'methods': <String>[], 'email': null, 'copyOf': null, ...more});
    late List<http.Request> asked;
    late Map<String, List<http.Response>> answers; // path → answers in turn (the last repeats); 599: the answer is lost
    late FakeStorage storage;

    /// This phone is in the invisible account B, and holds the key of Y (the keychain copied it).
    Future<AuthProvider> launch() async {
      SharedPreferences.setMockInitialValues({'current_account': 'B', ...kept});
      storage = FakeStorage()..values.addAll({'user': 'B', 'refresh': 'rB', 'key:B': kB, 'synced:B': kB, 'created:B': 'yes', 'synced:Y': kY});
      asked = [];
      final auth = build((req) async {
        asked.add(req);
        final list = answers[req.url.path];
        if (list == null) return http.Response('{"error":"no route"}', 404);
        final answer = list.length > 1 ? list.removeAt(0) : list.first;
        if (answer.statusCode == 599) throw http.ClientException('answer lost');
        return answer;
      }, storage);
      await settle();
      return auth;
    }

    setUp(() => kept = {});
    final lost = http.Response('', 599);
    final joined = http.Response(profile('Y', {'added': 2, 'purchaseFollowed': true, 'double': null}), 200);
    Map<String, dynamic> body(String path) => jsonDecode(asked.lastWhere((r) => r.url.path == path).body) as Map<String, dynamic>;

    test('« Continuer »: the phone\'s account goes into the one whose key it found, and the phone lands there', () async {
      answers = {'/api/auth/refresh': [http.Response(profile('B'), 200)], '/api/auth/keys/join': [joined]};
      final auth = await launch();
      expect(auth.foundKeys.map((k) => k.userId), ['Y']);
      final landing = await auth.keysJoin(found, requestId: 'req-1');
      expect(body('/api/auth/keys/join'), {'from': {'id': 'B', 'key': kB}, 'into': {'id': 'Y', 'key': kY}, 'requestId': 'req-1'});
      expect([landing.added, auth.isAuthenticated, auth.userId, auth.isInvisible], [2, true, 'Y', true]);
      expect([storage.values['user'], storage.values['key:Y'], storage.values['created:Y']], ['Y', kY, 'yes'], reason: 'the key found is this phone\'s now');
      expect(storage.values.keys.where((k) => k.endsWith(':B')), isEmpty, reason: 'both entries of the account that went are erased — for every device');
      final prefs = await SharedPreferences.getInstance();
      expect([prefs.getString('keys_join_pending'), prefs.getString('current_account')], [null, 'Y']);
      expect([auth.foundKeys, auth.takeKeysMerged()], [isEmpty, false], reason: 'this phone did it: nothing to announce from « another device »');
    });

    test('its answer lost: the session then says `keys_merged` — it is this join, asked again with the same number', () async {
      answers = {'/api/auth/refresh': [http.Response(profile('B'), 200)], '/api/auth/keys/join': [lost, joined]};
      final auth = await launch();
      await expectLater(auth.keysJoin(found, requestId: 'req-1'), throwsA(isA<http.ClientException>()));
      expect((await SharedPreferences.getInstance()).getString('keys_join_pending'), isNotNull);
      expect(auth.userId, 'B', reason: 'not landed: the request stays to ask again');
      answers['/api/auth/refresh'] = [http.Response('{"error":"x","code":"keys_merged"}', 401)];
      answers['/api/sync'] = [http.Response('{"error":"x","code":"keys_merged"}', 401)];
      await expectLater(api.apiFetch('/api/sync?since=0'), throwsA(isA<ApiUnreachable>()), reason: 'written for B: never sent to Y');
      await settle();
      expect([auth.isAuthenticated, auth.userId, auth.sessionEnded], [true, 'Y', null]);
      expect(asked.where((r) => r.url.path == '/api/auth/keys/join').map((r) => (jsonDecode(r.body) as Map)['requestId']), ['req-1', 'req-1']);
      expect(asked.map((r) => r.url.path), isNot(contains('/api/auth/key')), reason: 'its own join, not a merge from elsewhere');
      expect([auth.takeKeysMerged(), auth.hasJoinLanding, storage.values['key:Y']], [false, true, kY]);
      expect((await SharedPreferences.getInstance()).getString('keys_join_pending'), isNull);
    });

    test('the app closed before the answer came: the next launch asks again and lands', () async {
      kept = {'keys_join_pending': jsonEncode({'from': 'B', 'into': 'Y', 'requestId': 'req-1', 'copy': true})};
      answers = {'/api/auth/refresh': [http.Response('{"error":"x","code":"keys_merged"}', 401)], '/api/auth/keys/join': [joined]};
      final auth = await launch();
      expect([auth.isAuthenticated, auth.userId], [true, 'Y']);
      expect(body('/api/auth/keys/join'), {'from': {'id': 'B', 'key': kB}, 'into': {'id': 'Y', 'key': kY}, 'requestId': 'req-1', 'copy': true});
    });

    test('refused: nothing was done — the request is forgotten, the phone stays in its account', () async {
      answers = {'/api/auth/refresh': [http.Response(profile('B'), 200)], '/api/auth/keys/join': [http.Response('{"error":"x","code":"same"}', 409)]};
      final auth = await launch();
      await expectLater(auth.keysJoin(found, requestId: 'req-1'), throwsA(isA<ApiException>()));
      expect([auth.userId, (await SharedPreferences.getInstance()).getString('keys_join_pending'), storage.values['key:B']], ['B', null, kB]);
    });

    test('case 82: a key that arrives while the app is open is offered once; the server not asked, nothing is said yet', () async {
      answers = {'/api/auth/refresh': [http.Response(profile('B'), 200)]};
      final auth = await launch();
      expect(await auth.newlyFound(), isNull, reason: 'the server cannot say what the key opens');
      answers['/api/auth/keys/peek'] = [http.Response(jsonEncode({'keys': [{'state': 'invisible', 'id': 'Y', 'trackers': 3, 'points': 210, 'lastSeenAt': '2026-06-09T20:00:00.000Z', 'lastDevice': 'iphone'}]}), 200)];
      final first = await auth.newlyFound();
      expect([first?.accountId, first?.trackers, first?.entry.synced], ['Y', 3, true]);
      expect(await auth.newlyFound(), isNull, reason: 'said once');
      expect((await auth.othersFound()).map((a) => a.accountId), ['Y'], reason: 'it stays offered in « Mes données » (case 81)');
    });

    // Review of lot 5, M3: two keys that arrive together were both marked
    // as said, and only the first was.
    test('two keys arrive together: each is offered, one after the other', () async {
      const kZ = 'zZzZzZzZzZzZzZzZzZzZzZzZzZzZzZzZzZzZzZzZzZz';
      Map<String, Object?> of(String id, int trackers) => {'state': 'invisible', 'id': id, 'trackers': trackers, 'points': 5, 'lastSeenAt': '2026-06-09T20:00:00.000Z', 'lastDevice': 'iphone'};
      answers = {
        '/api/auth/refresh': [http.Response(profile('B'), 200)],
        '/api/auth/keys/peek': [http.Response(jsonEncode({'keys': [of('Y', 3), of('Z', 1)]}), 200)],
      };
      final auth = await launch();
      storage.values['synced:Z'] = kZ; // the keychain brought a second one
      await auth.onForeground();
      expect(auth.foundKeys.map((k) => k.userId).toSet(), {'Y', 'Z'});
      final said = [(await auth.newlyFound())?.accountId, (await auth.newlyFound())?.accountId, (await auth.newlyFound())?.accountId];
      expect(said.take(2).toSet(), {'Y', 'Z'});
      expect(said.last, isNull, reason: 'each once');
    });

    test('a key the welcome screen already offered is not announced as just arrived', () async {
      SharedPreferences.setMockInitialValues({});
      storage = FakeStorage()..values['synced:Y'] = kY;
      asked = [];
      final auth = build((req) async {
        asked.add(req);
        return req.url.path == '/api/auth/invisible' ? http.Response(profile('new'), 201) : http.Response('{"error":"no route"}', 404);
      }, storage, copies: {});
      await settle();
      expect(auth.foundKeys.map((k) => k.userId), ['Y']);
      await auth.continueWithoutAccount(); // « Je préfère commencer à part » (case 81)
      await settle();
      expect(await auth.newlyFound(), isNull);
      expect(asked.map((r) => r.url.path), isNot(contains('/api/auth/keys/peek')));
    });
  });

  group('the Android restore key is made for the session, and a sign-out left untold is told (chantier 9, lot 6)', () {
    String session(String token, {bool? restoreKey, String kind = 'attached'}) => jsonEncode({
          'accessToken': 'a-$token', 'refreshToken': token, 'userId': 'u1', 'email': kind == 'attached' ? 'moi@exemple.fr' : null,
          'kind': kind, 'methods': kind == 'attached' ? ['email'] : <String>[], 'restoreKey': ?restoreKey,
        });
    late List<http.Request> sent;
    late FakeRestoreKey phone;

    /// A server that keeps the keys it is given; [answers] first, by path.
    Future<http.Response> Function(http.Request) server(Map<String, String> answers) => (req) async {
          sent.add(req);
          final path = req.url.path;
          if (answers.containsKey(path)) return http.Response(answers[path]!, 200);
          if (path == '/api/auth/restore-key/options') return http.Response(jsonEncode({'options': {'challenge': 'c1'}}), 200);
          if (path == '/api/auth/restore-key' || path == '/api/auth/logout') return http.Response('{"ok":true}', 200);
          return http.Response('{"error":"no route"}', 404);
        };
    List<String> paths() => [for (final r in sent) r.url.path];

    setUp(() {
      sent = [];
      phone = FakeRestoreKey();
    });

    test('signing in on an Android whose session has no key makes it', () async {
      final auth = build(server({'/api/auth/login': session('r1', restoreKey: false)}), FakeStorage(), restoreKey: phone);
      await settle();
      await auth.login('moi@exemple.fr', 'x');
      await settle();
      expect(phone.held, 'key-1');
      expect(paths(), containsAllInOrder(['/api/auth/login', '/api/auth/restore-key/options', '/api/auth/restore-key']));
    });

    test('a launch in a session that has no key yet makes it (an app updated, a phone just restored)', () async {
      final storage = FakeStorage()
        ..values['user'] = 'u1'
        ..values['refresh'] = 'r0';
      build(server({'/api/auth/refresh': session('r1', restoreKey: false)}), storage, restoreKey: phone);
      await settle();
      expect(phone.held, 'key-1');
    });

    test('a launch in a session that has its key, or on an iPhone, asks nothing', () async {
      for (final restoreKey in [true, null]) {
        sent = [];
        final storage = FakeStorage()
          ..values['user'] = 'u1'
          ..values['refresh'] = 'r0';
        build(server({'/api/auth/refresh': session('r1', restoreKey: restoreKey)}), storage, restoreKey: phone);
        await settle();
        expect([phone.calls, paths()], [isEmpty, ['/api/auth/refresh']], reason: '$restoreKey');
      }
    });

    test('a session reopened in the middle of a run (its token refused, its account key reopens it) gets a key too', () async {
      final storage = FakeStorage()
        ..values['user'] = 'u1'
        ..values['refresh'] = 'r0'
        ..values['key:u1'] = 'k'
        ..values['created:u1'] = 'yes';
      SharedPreferences.setMockInitialValues({'current_account': 'u1'});
      var refused = false;
      final answer = server({'/api/auth/key': session('r2', restoreKey: false, kind: 'invisible')});
      build((req) async {
        if (req.url.path == '/api/auth/refresh') {
          sent.add(req);
          return refused ? http.Response('{"error":"gone","code":"invalid"}', 401) : http.Response(session('r1', restoreKey: true, kind: 'invisible'), 200);
        }
        if (req.url.path == '/api/sync') return http.Response('{"error":"expired"}', 401);
        return answer(req);
      }, storage, restoreKey: phone, restoreInvisible: true);
      await settle();
      expect(phone.calls, isEmpty, reason: 'its session had its key');
      refused = true;
      await api.apiFetch('/api/sync');
      await settle();
      expect([paths().contains('/api/auth/key'), phone.held], [true, 'key-1'], reason: 'the new session had none');
    });

    test('an account without an identity gets no key while the lot leaves it out', () async {
      final storage = FakeStorage()
        ..values['user'] = 'u1'
        ..values['refresh'] = 'r0'
        ..values['key:u1'] = 'k'
        ..values['created:u1'] = 'yes';
      SharedPreferences.setMockInitialValues({'current_account': 'u1'});
      build(server({'/api/auth/refresh': session('r1', restoreKey: false, kind: 'invisible')}), storage, restoreKey: phone);
      await settle();
      expect(phone.calls, isEmpty);
    });

    test('a sign-out the server never heard of is told at the next launch, and when the network returns', () async {
      final storage = FakeStorage()..values['note:close'] = jsonEncode(['r-left']);
      final network = FakeNetwork();
      var online = false;
      final answer = server({});
      build((req) async => online ? answer(req) : throw http.ClientException('no network'), storage, restoreKey: phone, network: network);
      await settle();
      expect(storage.values['note:close'], jsonEncode(['r-left']), reason: 'no network at this launch: kept');
      online = true;
      network.comeBack();
      await settle();
      expect([paths(), jsonDecode(sent.single.body)], [['/api/auth/logout'], {'refreshToken': 'r-left'}]);
      expect(storage.values.containsKey('note:close'), isFalse);
    });

    test('signing out erases the key from the phone', () async {
      final storage = FakeStorage()
        ..values['user'] = 'u1'
        ..values['refresh'] = 'r0';
      phone.held = 'key-0';
      final auth = build(server({'/api/auth/refresh': session('r1', restoreKey: true)}), storage, restoreKey: phone);
      await settle();
      await auth.logout();
      expect([phone.held, auth.isAuthenticated], [null, false]);
    });
  });

  group('an Android restored or copied opens in the person\'s account by its restore key (chantier 9, lot 6, case 89)', () {
    const kNew = 'u1'; // the account the key opens
    Map<String, dynamic> account({String id = kNew, String kind = 'attached', String token = 'r9'}) => {
          'accessToken': 'a-$token', 'refreshToken': token, 'userId': id, 'email': kind == 'attached' ? 'moi@exemple.fr' : null,
          'kind': kind, 'methods': kind == 'attached' ? ['email'] : <String>[], 'restoreKey': false,
        };
    http.Response json(Object body, [int status = 200]) => http.Response(jsonEncode(body), status);
    http.Response no(String code, [int status = 401]) => json({'error': 'refused', 'code': code}, status);

    late List<http.Request> sent;
    late FakeRestoreKey phone;
    late FakeStorage storage;
    late Map<String, FutureOr<http.Response> Function(http.Request)> routes;
    late FakeNetwork network;
    late List<String> seen; // what the app showed, at each change

    List<String> paths() => [for (final r in sent) r.url.path];
    Map<String, dynamic> body(http.Request r) => (jsonDecode(r.body) as Map).cast<String, dynamic>();
    http.Request the(String path) => sent.lastWhere((r) => r.url.path == path);

    /// The app starts. [copies]: the accounts whose copy is on the phone; the
    /// preferences (the mark of the current account) are those a backup brought.
    Future<AuthProvider> launch({Set<String> copies = const {}, Map<String, Object> prefs = const {}, bool invisibleToo = false, Duration budget = const Duration(seconds: 5), bool phoneHasKey = true}) async {
      SharedPreferences.setMockInitialValues({...prefs});
      if (!phoneHasKey) phone.held = null;
      api = ApiService.custom(
        client: MockClient((req) async {
          sent.add(req);
          final answer = routes[req.url.path];
          if (answer == null) throw http.ClientException('no network');
          return answer(req);
        }),
        tokens: storage, keys: storage, restoreKey: phone, restoreInvisible: invisibleToo,
      );
      api.copyOf = (userId) async => copies.contains(userId) ? (body: {'pages': <Object>[], 'settings': <String, Object>{}}, upTo: 3) : null;
      final auth = AuthProvider.custom(api: api, ws: FakeWs(), storage: storage, copiesOnPhone: () async => copies, network: network, restoreBudget: budget);
      seen.add(auth.isLoading ? 'loading' : auth.isAuthenticated ? 'in' : 'welcome');
      auth.addListener(() => seen.add(auth.isLoading ? 'loading' : auth.isAuthenticated ? 'in' : 'welcome'));
      await settle();
      return auth;
    }

    setUp(() {
      sent = [];
      seen = [];
      phone = FakeRestoreKey(held: 'key-old'); // the key Google carried from the last phone
      storage = FakeStorage();
      network = FakeNetwork();
      kept = {};
      routes = {
        '/api/auth/restore/options': (_) => json({'options': {'challenge': 'c', 'rpId': 'diandian.overridedev.com', 'allowCredentials': <String>[]}}),
        '/api/auth/restore': (_) => json(account()),
        '/api/auth/restore-key/options': (_) => json({'options': {'challenge': 'c2'}}),
        '/api/auth/restore-key': (_) => json({'ok': true}),
        '/api/auth/logout': (_) => json({'ok': true}),
      };
    });

    group('at a launch without a session', () {
      test('no key on the phone: the welcome screen, and the server was asked nothing', () async {
        final auth = await launch(phoneHasKey: false);
        expect([auth.isAuthenticated, auth.isLoading, sent, storage.values], [false, false, isEmpty, isEmpty]);
      });

      test('an iPhone asks nothing, of the phone or of the server', () async {
        phone.supported = false;
        final auth = await launch();
        expect([auth.isAuthenticated, sent, phone.calls], [false, isEmpty, isEmpty]);
      });

      test('the key opens the account: the app is in it, without the welcome screen ever shown', () async {
        final auth = await launch();
        expect([auth.isAuthenticated, auth.userId, auth.kind, auth.email, auth.isOffline, auth.isLoading], [true, 'u1', 'attached', 'moi@exemple.fr', false, false]);
        expect(seen, isNot(contains('welcome')), reason: 'sans rien me demander');
        expect([storage.values['user'], storage.values['refresh']], ['u1', 'r9']);
        expect((await SharedPreferences.getInstance()).getString('current_account'), 'u1', reason: 'the account the app is in');
        expect(auth.sessionEnded, isNull);
        expect(storage.values.containsKey('note:tried'), isFalse);
      });

      test('the phone then makes a key of its own, for the session it just opened', () async {
        await launch();
        expect(paths(), containsAllInOrder(['/api/auth/restore/options', '/api/auth/restore', '/api/auth/restore-key/options', '/api/auth/restore-key']));
        expect(phone.held, 'key-1', reason: 'in place of the one that came from the last phone');
        expect(the('/api/auth/restore-key').headers['Authorization'], 'Bearer a-r9');
      });

      test('the phone says which accounts it holds: the mark a backup brought, and the copies', () async {
        await launch(prefs: {'current_account': 'm1'}, copies: {'c2'}, invisibleToo: true);
        expect(body(the('/api/auth/restore'))['holds'], ['m1', 'c2'], reason: 'the mark first');
        sent.clear();
        storage = FakeStorage();
        phone = FakeRestoreKey(held: 'key-old');
        await launch(prefs: {'current_account': 'm1'}, copies: {'c2'});
        expect(body(the('/api/auth/restore')).containsKey('holds'), isFalse, reason: 'nothing to name where accounts without an identity are left out');
      });

      test('no network: the welcome screen, nothing decided, asked again at the next launch', () async {
        routes.remove('/api/auth/restore/options');
        final auth = await launch();
        expect([auth.isAuthenticated, auth.isLoading, phone.held, storage.values.containsKey('note:tried')], [false, false, 'key-old', false]);
        routes['/api/auth/restore/options'] = (_) => json({'options': {'challenge': 'c'}});
        final again = await launch();
        expect([again.isAuthenticated, again.userId], [true, 'u1']);
      });

      test('a key whose session was closed: erased from the phone, the welcome screen as before the lot', () async {
        routes['/api/auth/restore'] = (_) => no('forgotten');
        final auth = await launch();
        expect([auth.isAuthenticated, auth.isLoading, phone.held], [false, false, null]);
        sent.clear();
        await launch();
        expect(sent, isEmpty, reason: 'nothing left to ask');
      });

      test('a key the server refuses and that stays on the phone is not presented at every launch', () async {
        for (final refusal in [no('invalid'), no('not_here', 409)]) {
          storage = FakeStorage();
          routes['/api/auth/restore'] = (_) => refusal;
          final auth = await launch();
          expect([auth.isAuthenticated, phone.held, DateTime.tryParse(storage.values['note:tried'] ?? '') != null], [false, 'key-old', true]);
          sent.clear();
          phone.calls.clear();
          await launch();
          expect([sent, phone.calls], [isEmpty, isEmpty]);
        }
      });

      test('three failed readings in a row, launch after launch, and the phone is left alone', () async {
        phone.failure = const RestoreKeyFailure('timeout');
        for (var i = 0; i < 3; i++) {
          final auth = await launch();
          expect([auth.isAuthenticated, auth.isLoading], [false, false], reason: 'launch ${i + 1}');
        }
        sent.clear();
        phone.calls.clear();
        await launch();
        expect([sent, phone.calls], [isEmpty, isEmpty]);
      });

      test('a secure storage that fails in the middle never leaves the launch on its splash', () async {
        storage = _FailsOnTheSecondUserId();
        final auth = await launch();
        expect(auth.isLoading, isFalse, reason: 'final review, M1');
      });

      test('a sign-out the server has not heard of is told before the key is asked; while it cannot be told, the key is not asked', () async {
        storage.values['note:close'] = jsonEncode(['r-left']);
        routes['/api/auth/restore'] = (_) => no('forgotten');
        await launch();
        expect(paths().first, '/api/auth/logout', reason: 'the session the person left is closed first (final review, M3)');
        expect(paths(), contains('/api/auth/restore'));

        sent.clear();
        storage = FakeStorage()..values['note:close'] = jsonEncode(['r-left']);
        phone = FakeRestoreKey(held: 'key-old');
        routes.remove('/api/auth/logout');
        final auth = await launch();
        expect([auth.isAuthenticated, paths().where((p) => p.startsWith('/api/auth/restore')), phone.calls], [false, isEmpty, isEmpty]);
      });

      test('a phone on the welcome screen with an end still to say is opened by its key all the same, and the end is no longer said', () async {
        storage.values['user'] = 'u1';
        final auth = await launch(prefs: {'current_account': 'u1', 'account_end_u1': 'identityAdded'});
        expect([auth.isAuthenticated, auth.userId, auth.sessionEnded], [true, 'u1', null]);
        expect((await SharedPreferences.getInstance()).getString('account_end_u1'), isNull);
      });

      test('a server slower than the wait: the welcome screen is shown, and the session opened too late is closed, never entered', () async {
        final slow = Completer<void>();
        routes['/api/auth/restore'] = (_) async {
          await slow.future;
          return json(account());
        };
        final auth = await launch(budget: const Duration(milliseconds: 5));
        expect([auth.isAuthenticated, auth.isLoading], [false, false]);
        slow.complete();
        await settle();
        expect([auth.isAuthenticated, storage.values['refresh']], [false, null], reason: 'nothing enters under the person\'s eyes');
        expect([paths().last, body(sent.last)], ['/api/auth/logout', {'refreshToken': 'r9'}]);
        expect(storage.values.containsKey('note:tried'), isFalse, reason: 'asked again at the next launch');
      });

      test('an account without an identity is entered with the key this phone drew for it', () async {
        routes['/api/auth/restore'] = (_) => json(account(kind: 'invisible'));
        final auth = await launch(prefs: {'current_account': 'u1'}, invisibleToo: true);
        expect([auth.isAuthenticated, auth.isInvisible, auth.userId], [true, true, 'u1']);
        expect([storage.values['key:u1'], storage.values['created:u1']], [body(the('/api/auth/restore'))['key'], 'yes']);
      });

      test('a phone that cannot keep that key does not enter: the session is closed', () async {
        routes['/api/auth/restore'] = (req) {
          storage.locked = true; // the keychain locks before the answer is kept
          return json(account(kind: 'invisible'));
        };
        final auth = await launch(prefs: {'current_account': 'u1'});
        storage.locked = false;
        await settle();
        expect([auth.isAuthenticated, auth.isLoading, storage.values['refresh']], [false, false, null]);
        expect(paths(), contains('/api/auth/logout'));
      });
    });

    group('on a copy restored without its key', () {
      const backup = {'current_account': 'u1'};
      setUp(() {
        routes['/api/auth/copy/status'] = (_) => json({'state': 'attached'});
      });

      test('the key opens the copy\'s own account: the app goes on, on the copy, and the copy is never sent', () async {
        final auth = await launch(prefs: backup, copies: {'u1'});
        expect([auth.isAuthenticated, auth.copyOnly, auth.userId, auth.kind, auth.isOffline], [true, false, 'u1', 'attached', false]);
        expect(paths(), isNot(anyOf(contains('/api/auth/copy/status'), contains('/api/auth/copy'))));
        expect([auth.takeCopyNotice(), auth.sessionEnded, api.withoutSession], [null, null, false], reason: 'no message: the same account goes on (case 84)');
        expect(seen, isNot(contains('welcome')));
        expect([storage.values['user'], storage.values['refresh']], ['u1', 'r9']);
      });

      test('the copy is shown at once, before the server has answered', () async {
        final slow = Completer<void>();
        routes['/api/auth/restore/options'] = (_) async {
          await slow.future;
          return json({'options': {'challenge': 'c'}});
        };
        final auth = await launch(prefs: backup, copies: {'u1'});
        expect([auth.isAuthenticated, auth.copyOnly, auth.isLoading], [true, true, false]);
        slow.complete();
        await settle();
        expect(auth.copyOnly, isFalse);
      });

      test('an account without an identity goes on with a key of its own: a token refused later reopens by it', () async {
        routes['/api/auth/restore'] = (_) => json(account(kind: 'invisible'));
        final auth = await launch(prefs: backup, copies: {'u1'}, invisibleToo: true);
        final drawn = body(the('/api/auth/restore'))['key'];
        expect([auth.copyOnly, auth.isInvisible, storage.values['key:u1'], storage.values['created:u1']], [false, true, drawn, 'yes']);
        routes['/api/sync'] = (_) => json({'error': 'expired'}, 401);
        routes['/api/auth/refresh'] = (_) => no('invalid');
        routes['/api/auth/key'] = (_) => json(account(kind: 'invisible', token: 'r10'));
        await expectLater(api.apiFetch('/api/sync'), completes);
        expect([body(the('/api/auth/key'))['key'], storage.values['refresh'], auth.isAuthenticated], [drawn, 'r10', true], reason: 'principle 4');
      });

      test('the key opens ANOTHER account than the copy\'s: that session is closed, and the copy goes its own way', () async {
        routes['/api/auth/restore'] = (_) => json(account(id: 'u2'));
        final auth = await launch(prefs: backup, copies: {'u1'});
        expect(paths(), containsAllInOrder(['/api/auth/restore', '/api/auth/logout', '/api/auth/copy/status']));
        expect(body(the('/api/auth/logout')), {'refreshToken': 'r9'});
        expect([auth.isAuthenticated, auth.sessionEnded, storage.values['refresh']], [false, SessionEnd.copyOfAccount, null], reason: 'the sentence of case 85, never another account\'s trackers in place of these');
        expect(storage.values.containsKey('note:tried'), isFalse, reason: 'asked again from the welcome screen, at the next launch');
      });

      test('no answer: nothing is made of the copy, which stays open; asked again when the network returns', () async {
        routes.remove('/api/auth/restore');
        final auth = await launch(prefs: backup, copies: {'u1'});
        expect([auth.copyOnly, auth.isAuthenticated], [true, true]);
        expect(paths(), isNot(contains('/api/auth/copy/status')), reason: 'never a provisional account while the key may still say which account this was');
        routes['/api/auth/restore'] = (_) => json(account());
        network.comeBack();
        await settle();
        expect([auth.copyOnly, auth.userId, auth.kind], [false, 'u1', 'attached']);
      });

      test('a phone that fails to read its key three times in a row goes on as one that has none', () async {
        phone.failure = const RestoreKeyFailure('GetCredentialInterruptedException');
        final auth = await launch(prefs: backup, copies: {'u1'});
        expect(paths(), isNot(contains('/api/auth/copy/status')));
        await auth.settleCopy();
        expect(paths(), isNot(contains('/api/auth/copy/status')), reason: 'twice: still nothing decided');
        await auth.settleCopy();
        expect(paths(), contains('/api/auth/copy/status'), reason: 'never a phone left on its copy for ever');
        expect(DateTime.tryParse(storage.values['note:tried'] ?? ''), isNotNull);
      });

      test('the app left the copy while the key\'s answer was on its way: the session it opens is closed, not entered', () async {
        final slow = Completer<void>();
        routes['/api/auth/restore'] = (_) async {
          await slow.future;
          return json(account());
        };
        final auth = await launch(prefs: backup, copies: {'u1'});
        expect(auth.copyOnly, isTrue);
        await auth.logout(); // the person left meanwhile
        slow.complete();
        await settle();
        expect([auth.isAuthenticated, storage.values['refresh']], [false, null]);
        expect(body(the('/api/auth/logout')), {'refreshToken': 'r9'}, reason: 'final review, M18');
      });

      test('no key on the phone: what the copy did before the lot', () async {
        final auth = await launch(prefs: backup, copies: {'u1'}, phoneHasKey: false);
        expect(paths(), ['/api/auth/copy/status']);
        expect(auth.sessionEnded, SessionEnd.copyOfAccount);
      });

      test('a copy already sent to become an account does not ask for the key', () async {
        routes['/api/auth/copy'] = (_) => no('later', 503);
        await launch(prefs: {...backup, 'copy_pending': jsonEncode({'origin': 'u1', 'id': 'p1', 'ids': {'pages': <String, String>{}, 'legends': <String, String>{}}, 'said': true})}, copies: {'u1'});
        expect(paths(), isNot(contains('/api/auth/restore/options')));
        expect(phone.calls, isEmpty);
      });

      test('a phone never restored, whose account key is refused, reopens its account by its own restore key', () async {
        storage.values.addAll({'user': 'u1', 'refresh': 'r0', 'key:u1': 'k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k', 'created:u1': 'yes'});
        routes['/api/auth/refresh'] = (_) => no('invalid');
        routes['/api/auth/key'] = (_) => no('invalid');
        routes['/api/auth/restore'] = (_) => json(account(kind: 'invisible'));
        final auth = await launch(prefs: backup, copies: {'u1'}, invisibleToo: true);
        expect([auth.isAuthenticated, auth.copyOnly, auth.userId, storage.values['refresh']], [true, false, 'u1', 'r9']);
        expect(storage.values['key:u1'], body(the('/api/auth/restore'))['key'], reason: 'the key that opens it now, not the one refused (principle 4)');
        expect(paths(), isNot(contains('/api/auth/copy/status')));
      });
    });
  });

  test('the Premium pop-up (chantier 6): the block from the profile; the claim and the answer keep the block they bring back; offline, false', () async {
    final storage = FakeStorage();
    final sent = <(String, Object?)>[];
    Map<String, Object?> block({List<String> shown = const [], bool on = true}) => {
          'on': on, 'from': '2026-12-01T00:00:00.000Z', 'shown': shown, 'triggers': ['trackers', 'stats_ready', 'link_found', 'year_end'],
          'trackers': {'days': 5, 'window': 14}, 'yearEnd': {'days': 30, 'from': 2027},
        };
    var network = true;
    var refuse = false, down = false;
    final auth = build((req) async {
      if (!network) throw http.ClientException('no network');
      if (req.url.path == '/api/auth/invisible') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r1', 'userId': body['id'], 'email': null, 'kind': 'invisible', 'methods': [],
            'upsell': block()}), 201);
      }
      if (req.url.path == '/api/auth/upsell') {
        sent.add(('claim', jsonDecode(req.body)));
        return http.Response(jsonEncode({'claimed': true, 'upsell': block(shown: ['trackers'])}), 200);
      }
      if (req.url.path == '/api/auth/upsell/answer') {
        sent.add(('answer', jsonDecode(req.body)));
        if (refuse) return http.Response('{"error":"Unknown trigger"}', 400);
        if (down) return http.Response('Bad Gateway', 502);
        return http.Response(jsonEncode({'upsell': block(shown: ['trackers'], on: false)}), 200);
      }
      return http.Response('{}', 401);
    }, storage);
    await settle();
    expect(auth.upsell, isNull, reason: 'nothing known before a profile');
    await auth.continueWithoutAccount();
    await settle();
    expect([auth.upsell?.on, auth.upsell?.shown], [true, <String>{}]);
    expect(await auth.claimUpsell('trackers'), isTrue);
    expect(auth.upsell!.shown, {'trackers'});
    expect(await auth.answerUpsell('trackers', false), isTrue);
    expect(auth.upsell!.on, isFalse);
    expect([for (final (what, body) in sent) [what, body]], [['claim', {'trigger': 'trackers'}], ['answer', {'trigger': 'trackers', 'tapped': false}]]);
    refuse = true;
    expect(await auth.answerUpsell('other', true), isTrue, reason: 'the server answered: nothing to keep for later');
    refuse = false;
    down = true;
    expect(await auth.answerUpsell('trackers', false), isFalse, reason: 'the server restarting (5xx): kept for later, a refusal never lost');
    down = false;
    network = false;
    expect(await auth.claimUpsell('link_found'), isFalse);
    expect(await auth.answerUpsell('trackers', true), isFalse, reason: 'no network: the proposer keeps it');
    expect(auth.upsell!.shown, {'trackers'});
  });
}

/// A secure storage that fails the second time the account id is written.
class _FailsOnTheSecondUserId extends FakeStorage {
  int _writes = 0;
  @override
  Future<void> setUserId(String id) async {
    if (++_writes == 2) throw const KeychainUnavailable();
    return super.setUserId(id);
  }
}
