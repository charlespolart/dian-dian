import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/auth_provider.dart';
import 'package:dian_dian/services/api_service.dart';

import 'auth_fakes.dart';
import 'sync_fakes.dart';

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a launch lands at once only on a session still held: an account id and its renewal token (review, minor 1)', () {
    expect(AuthProvider.landsAtOnce(storedUserId: 'u1', refreshToken: 'r'), isTrue);
    expect(AuthProvider.landsAtOnce(storedUserId: 'u1', refreshToken: null), isFalse,
        reason: 'a session the server closed keeps the account id for the reconnection (H25), not a session: no flash of the trackers, no message again');
    expect(AuthProvider.landsAtOnce(storedUserId: null, refreshToken: 'r'), isFalse);
    expect(AuthProvider.landsAtOnce(storedUserId: 'u1', refreshToken: null, hasKey: true), isTrue,
        reason: 'an invisible account lands at once on its key, even before the server has it (case 5)');
  });

  late ApiService api;
  AuthProvider build(Future<http.Response> Function(http.Request) answer, FakeStorage storage, {FakeWs? ws}) {
    api = ApiService.custom(client: MockClient(answer), tokens: storage, keys: storage);
    return AuthProvider.custom(api: api, ws: ws ?? FakeWs(), storage: storage);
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

  test('a deletion (elsewhere or here) ends with the copy forgotten; every other end keeps it for the reconnection', () {
    expect(SessionEnd.values.where((e) => !e.keepsCopy), [SessionEnd.accountDeleted, SessionEnd.deletedHere]);
  });
}
