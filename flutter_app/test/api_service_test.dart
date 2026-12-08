import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/key_store.dart';
import 'package:dian_dian/services/keychain_keys.dart';
import 'package:dian_dian/services/restore_key.dart';
import 'package:dian_dian/services/token_store.dart';

import 'auth_fakes.dart' show FakeRestoreKey;

class FakeTokens implements TokenStore {
  String? refresh;
  String? userId;
  FakeTokens({this.refresh});

  /// When set, the next read of the refresh token waits for it (a slow keychain).
  Completer<void>? readGate;

  @override
  Future<String?> getRefreshToken() async {
    final gate = readGate;
    readGate = null;
    final read = refresh; // what the keychain held when the read began
    if (gate != null) await gate.future;
    return read;
  }
  @override
  Future<void> setRefreshToken(String token) async => refresh = token;
  @override
  Future<void> deleteRefreshToken() async => refresh = null;
  @override
  Future<String?> getUserId() async => userId;
  @override
  Future<void> setUserId(String id) async => userId = id;
  @override
  Future<void> deleteUserId() async => userId = null;
}

void main() {
  test('single-flight refresh: concurrent 401s trigger one refresh and every request is retried', () async {
    var refreshCalls = 0;
    var validToken = 'old';
    final client = MockClient((req) async {
      if (req.url.path == '/api/auth/refresh') {
        refreshCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        validToken = 'new';
        return http.Response(
          jsonEncode({'accessToken': 'new', 'refreshToken': 'r2', 'userId': 'u1'}),
          200,
        );
      }
      if (req.headers['Authorization'] != 'Bearer $validToken') {
        return http.Response('{"error":"expired"}', 401);
      }
      return http.Response('{"ok":true}', 200);
    });
    final api = ApiService.custom(client: client, tokens: FakeTokens(refresh: 'r1'));

    // No access token yet → every call 401s on its first attempt.
    final results = await Future.wait(List.generate(5, (_) => api.apiFetch('/api/pages')));

    expect(results.map((r) => r.statusCode), everyElement(200));
    expect(refreshCalls, 1);
  });

  test('every request names the device, with or without a session: a read, a renewal, the key (lot 5)', () async {
    final named = <String, String?>{};
    final keys = FakeKeys()..keys['u1'] = 'k';
    final tokens = FakeTokens(refresh: 'r1')..userId = 'u1';
    var refuseRenewal = false;
    final api = ApiService.custom(
      client: MockClient((req) async {
        named[req.url.path] = req.headers['X-Device'];
        if (req.url.path == '/api/auth/refresh') {
          if (refuseRenewal) return http.Response('{"error":"gone","code":"invalid"}', 401);
          return http.Response(jsonEncode({'accessToken': 'a', 'refreshToken': 'r2', 'userId': 'u1'}), 200);
        }
        if (req.url.path == '/api/auth/invisible' || req.url.path == '/api/auth/key') {
          return http.Response(jsonEncode({'accessToken': 'a', 'refreshToken': 'r3', 'userId': 'u1'}), 200);
        }
        return http.Response('{"ok":true}', req.headers['Authorization'] == 'Bearer a' ? 200 : 401);
      }),
      tokens: tokens,
      keys: keys,
    );
    ApiService.device = 'ipad';
    addTearDown(() => ApiService.device = null);
    await keys.markInvisibleCreated('u1');
    expect((await api.apiFetch('/api/pages')).statusCode, 200);
    expect(named, {'/api/pages': 'ipad', '/api/auth/refresh': 'ipad'});
    refuseRenewal = true;
    named.clear();
    expect((await api.tryRestoreSession()).outcome, RefreshOutcome.ok);
    expect(named, {'/api/auth/refresh': 'ipad', '/api/auth/key': 'ipad'});
    ApiService.device = null;
    named.clear();
    await api.apiFetch('/api/pages');
    expect(named, {'/api/pages': null}, reason: 'a size not known yet: no header');
  });

  group('what follows a key (chantier 9, lot 5)', () {
    const session = {'accessToken': 'a', 'refreshToken': 'r9'};
    late FakeKeys keys;
    late FakeTokens tokens;
    late List<String> asked;
    late Map<String, List<http.Response>> answers; // path → its answers, in turn (the last one repeats)
    late List<Map<String, dynamic>> copiesSent;

    ApiService build({bool created = true}) {
      keys = FakeKeys()..keys['u1'] = 'k1';
      if (created) keys.created.add('u1');
      tokens = FakeTokens(refresh: 'r1')..userId = 'u1';
      asked = [];
      copiesSent = [];
      return ApiService.custom(
        client: MockClient((req) async {
          asked.add(req.url.path);
          if (req.url.path == '/api/auth/copy') copiesSent.add(jsonDecode(req.body) as Map<String, dynamic>);
          final list = answers[req.url.path];
          if (list == null || list.isEmpty) return http.Response('{"error":"no route"}', 404);
          return list.length > 1 ? list.removeAt(0) : list.first;
        }),
        tokens: tokens,
        keys: keys,
      );
    }

    http.Response ok(String userId, [Map<String, dynamic> more = const {}]) => http.Response(jsonEncode({...session, 'userId': userId, ...more}), 200);
    http.Response refused(String code, [int status = 401]) => http.Response(jsonEncode({'error': code, 'code': code}), status);

    test('its account was joined by the key into another: the key opens the one that stays, and is filed under it', () async {
      answers = {'/api/auth/refresh': [refused('keys_merged')], '/api/auth/key': [ok('u2', {'moved': true})]};
      final api = build();
      final moves = <List<String>>[];
      api.onKeysMerged = (from, into) => moves.add([from, into]);
      expect((await api.tryRestoreSession()).outcome, RefreshOutcome.ok);
      expect([tokens.userId, keys.keys, keys.created.contains('u2')], ['u2', {'u2': 'k1'}, isTrue]);
      expect(moves, [['u1', 'u2']]);
    });

    test('a request written for the account that went is never sent to the one that stays; nor an old one to an account made again', () async {
      answers = {
        '/api/sync/mutations': [refused('keys_merged'), http.Response('{"results":[]}', 200)],
        '/api/auth/refresh': [refused('keys_merged')],
        '/api/auth/key': [ok('u2', {'moved': true})],
      };
      var api = build();
      await expectLater(api.apiFetch('/api/sync/mutations', method: 'POST', body: {'mutations': <Object>[]}), throwsA(isA<ApiUnreachable>()));
      expect(asked.where((p) => p == '/api/sync/mutations').length, 1, reason: 'not retried under the other account');
      expect((await api.apiFetch('/api/sync/mutations', method: 'POST', body: {'mutations': <Object>[]})).statusCode, 200, reason: 'the next one goes, on the new terms');

      answers = {
        '/api/sync/mutations': [refused('purged'), http.Response('{"results":[]}', 200)],
        '/api/auth/refresh': [refused('purged')],
        '/api/auth/copy': [ok('u1')],
      };
      api = build();
      api.copyOf = (userId) async => (body: {'pages': <Object>[]}, upTo: 0);
      await expectLater(api.apiFetch('/api/sync/mutations', method: 'POST', body: {'mutations': <Object>[]}), throwsA(isA<ApiUnreachable>()));
      expect(asked.where((p) => p == '/api/sync/mutations').length, 1);
    });

    test('joining by the key: both keys and the request\'s number, no session asked; the phone is then in the account that stays', () async {
      answers = {'/api/auth/keys/join': [ok('u2', {'added': 1})]};
      final api = build();
      final data = await api.keysJoin(intoId: 'u2', intoKey: 'k2', requestId: 'req-1', copy: true);
      expect(data['added'], 1);
      expect([tokens.userId, tokens.refresh], ['u2', 'r9']);
      expect(asked, ['/api/auth/keys/join']);
      keys.keys.clear();
      await expectLater(api.keysJoin(intoId: 'u2', intoKey: 'k2', requestId: 'req-2'), throwsA(isA<StateError>()), reason: 'a phone without its own key has nothing to join');
    });

    test('while its own join by the key is asked, the session ending `keys_merged` is that join: neither ended nor reopened by the key', () async {
      final held = Completer<http.Response>();
      keys = FakeKeys()..keys['u1'] = 'k1'..created.add('u1');
      tokens = FakeTokens(refresh: 'r1')..userId = 'u1';
      asked = [];
      final api = ApiService.custom(
        client: MockClient((req) async {
          asked.add(req.url.path);
          if (req.url.path == '/api/auth/keys/join') return held.future;
          return ok('u2', {'moved': true});
        }),
        tokens: tokens,
        keys: keys,
      );
      final ends = <SessionEnd>[];
      api.onSessionEnded = ends.add;
      final join = api.keysJoin(intoId: 'u2', intoKey: 'k2', requestId: 'req-1');
      await api.sessionEndedByServer('keys_merged'); // the live channel hears it first
      held.complete(ok('u2', {'added': 0}));
      await join;
      expect([ends, asked], [isEmpty, ['/api/auth/keys/join']], reason: 'the key was never asked: the join\'s own answer opens the account');
      expect(tokens.userId, 'u2');
    });

    test('…and a key it already holds for the account that stays is left as it is', () async {
      answers = {'/api/auth/refresh': [refused('keys_merged')], '/api/auth/key': [ok('u2', {'moved': true})]};
      final api = build();
      keys.keys['u2'] = 'k2';
      await api.tryRestoreSession();
      expect(keys.keys, {'u2': 'k2'});
    });

    test('an account merged before the phone knew it was born: its creation says so, its key then opens the one that stays', () async {
      answers = {'/api/auth/invisible': [refused('keys_merged')], '/api/auth/key': [ok('u2', {'moved': true})]};
      final api = build(created: false);
      expect((await api.tryRestoreSession()).outcome, RefreshOutcome.ok);
      expect(asked, ['/api/auth/invisible', '/api/auth/key']);
      expect(tokens.userId, 'u2');
    });

    test('erased by the server, the copy still here: the account comes back under its id and its key, unseen (cases 7, 61)', () async {
      answers = {'/api/auth/refresh': [refused('purged')], '/api/auth/copy': [http.Response(jsonEncode({...session, 'userId': 'u1', 'provisional': false}), 201)]};
      final api = build();
      final returned = <List<Object>>[];
      api.copyOf = (userId) async => (body: {'pages': [{'id': 'p1'}], 'settings': {'theme': 'ocean'}}, upTo: 7);
      api.onCopyReturned = (userId, upTo, {required made}) async => returned.add([userId, upTo, made]);
      SessionEnd? ended;
      api.onSessionEnded = (end) => ended = end;
      final result = await api.tryRestoreSession();
      expect([result.outcome, result.end, ended], [RefreshOutcome.ok, isNull, isNull]);
      expect(copiesSent, [{'id': 'u1', 'key': 'k1', 'origin': 'u1', 'pages': [{'id': 'p1'}], 'settings': {'theme': 'ocean'}}]);
      expect(returned, [['u1', 7, true]]);
      expect(tokens.refresh, 'r9');
    });

    test('…and when the account was already back (200: another phone\'s copy, or an earlier try), the phone is told the server took nothing of this one (review of lot 5, C2)', () async {
      answers = {'/api/auth/refresh': [refused('purged')], '/api/auth/copy': [ok('u1', {'provisional': false})]};
      final api = build();
      final returned = <List<Object>>[];
      api.copyOf = (userId) async => (body: {'pages': [{'id': 'p1'}]}, upTo: 7);
      api.onCopyReturned = (userId, upTo, {required made}) async => returned.add([userId, upTo, made]);
      expect((await api.tryRestoreSession()).outcome, RefreshOutcome.ok);
      expect(returned, [['u1', 7, false]]);
    });

    test('never known by the server (a database restored to before it), the copy still here: it comes back the same way', () async {
      answers = {'/api/auth/refresh': [refused('invalid')], '/api/auth/key': [refused('unknown')], '/api/auth/copy': [ok('u1')]};
      final api = build();
      api.copyOf = (userId) async => (body: {'pages': <Object>[], 'settings': <String, Object?>{}}, upTo: 0);
      expect((await api.tryRestoreSession()).outcome, RefreshOutcome.ok);
      expect(asked, ['/api/auth/refresh', '/api/auth/key', '/api/auth/copy']);
    });

    test('erased, and no copy on the phone: the session ends saying so; the key, useless now, goes', () async {
      answers = {'/api/auth/refresh': [refused('purged')]};
      final api = build();
      api.copyOf = (userId) async => null;
      final result = await api.tryRestoreSession();
      expect([result.outcome, result.end], [RefreshOutcome.purged, SessionEnd.purged]);
      expect([keys.keys, tokens.userId], [isEmpty, isNull]);
    });

    test('unknown, and no copy: case 7\'s last sentence — nothing is erased on the phone', () async {
      answers = {'/api/auth/refresh': [refused('invalid')], '/api/auth/key': [refused('unknown')]};
      final api = build();
      final result = await api.tryRestoreSession();
      expect([result.outcome, result.end], [RefreshOutcome.notFound, SessionEnd.notFound]);
      expect([keys.keys, tokens.userId], [{'u1': 'k1'}, 'u1']);
    });

    // Review of lot 5, C3: a refusal for good is never « kept for later »
    // at every launch, for ever. The key opens nothing: the phone is told
    // so, its key and its copy kept — the copy then goes on as one without
    // its key (AuthProvider).
    test('the copy refused for good (its account joined by the key then that one erased, its id taken, an id in use, a body the server cannot read): never « offline » for ever', () async {
      for (final failure in [refused('keys_merged'), refused('taken', 409), refused('ids_taken', 409), refused('invalid', 400)]) {
        answers = {'/api/auth/refresh': [refused('purged')], '/api/auth/copy': [failure]};
        final api = build();
        api.copyOf = (userId) async => (body: {'pages': <Object>[]}, upTo: 0);
        final result = await api.tryRestoreSession();
        expect([result.outcome, keys.keys, tokens.userId], [RefreshOutcome.notFound, {'u1': 'k1'}, 'u1'], reason: '${failure.statusCode} ${failure.body}');
      }
    });

    test('the copy could not go now (the server down, too many): kept for later, the session is not ended', () async {
      for (final failure in [http.Response('{"error":"down"}', 503), http.Response('{"error":"Too many","code":"too_many"}', 429)]) {
        answers = {'/api/auth/refresh': [refused('purged')], '/api/auth/copy': [failure]};
        final api = build();
        api.copyOf = (userId) async => (body: {'pages': <Object>[]}, upTo: 0);
        final result = await api.tryRestoreSession();
        expect([result.outcome, result.end, keys.keys], [RefreshOutcome.offline, isNull, {'u1': 'k1'}], reason: '${failure.statusCode}');
      }
    });

    test('a key the server refuses for good: no more « offline » for ever (case 7)', () async {
      answers = {'/api/auth/refresh': [refused('invalid')], '/api/auth/key': [refused('invalid')]};
      expect((await build().tryRestoreSession()).outcome, RefreshOutcome.notFound);
    });

    test('`taken` at its creation may be its own twin request: asked once more; taken twice is another account\'s id', () async {
      answers = {'/api/auth/invisible': [refused('taken', 409), ok('u1')]};
      var api = build(created: false);
      expect((await api.tryRestoreSession()).outcome, RefreshOutcome.ok);
      expect(asked, ['/api/auth/invisible', '/api/auth/invisible']);
      answers = {'/api/auth/invisible': [refused('taken', 409)]};
      api = build(created: false);
      expect((await api.tryRestoreSession()).outcome, RefreshOutcome.notFound);
      expect(asked.length, 2);
    });

    test('what became of the account a copy comes from; null when the server cannot be asked', () async {
      answers = {'/api/auth/copy/status': [http.Response('{"state":"invisible","id":"u7","idle":false}', 200)]};
      var api = build();
      expect(await api.copyStatus('u7'), {'state': 'invisible', 'id': 'u7', 'idle': false});
      answers = {'/api/auth/copy/status': [http.Response('{"error":"down"}', 503)]};
      api = build();
      expect(await api.copyStatus('u7'), isNull);
    });
  });

  test('verifyPurchase asks the server to check with RevenueCat; a budget spent is « not checked » (lot 4)', () async {
    final asked = <Object?>[];
    var answer = http.Response('{"checked":true,"premium":true,"found":[]}', 200);
    final api = ApiService.custom(
      client: MockClient((req) async {
        if (req.url.path == '/api/auth/refresh') return http.Response(jsonEncode({'accessToken': 'a', 'refreshToken': 'r2', 'userId': 'u1'}), 200);
        if (req.headers['Authorization'] != 'Bearer a') return http.Response('{"error":"expired"}', 401);
        asked.add([req.url.path, jsonDecode(req.body)]);
        return answer;
      }),
      tokens: FakeTokens(refresh: 'r1'),
    );
    expect(await api.verifyPurchase('restore'), {'checked': true, 'premium': true, 'found': []});
    expect(asked, [['/api/purchase/verify', {'path': 'restore'}]]);
    answer = http.Response('{"error":"Too many checks","code":"too_many_attempts"}', 429);
    expect(await api.verifyPurchase('arrival'), {'checked': false});
    answer = http.Response('{"error":"Server error"}', 500);
    expect(() => api.verifyPurchase('purchase'), throwsA(isA<ApiException>()));
  });

  test('a 401 seen after someone else already rotated the token just retries (no second refresh)', () async {
    var refreshCalls = 0;
    final client = MockClient((req) async {
      if (req.url.path == '/api/auth/refresh') {
        refreshCalls++;
        return http.Response(
          jsonEncode({'accessToken': 'fresh', 'refreshToken': 'r2', 'userId': 'u1'}),
          200,
        );
      }
      if (req.headers['Authorization'] != 'Bearer fresh') {
        return http.Response('{"error":"expired"}', 401);
      }
      return http.Response('{"ok":true}', 200);
    });
    final api = ApiService.custom(client: client, tokens: FakeTokens(refresh: 'r1'));
    // Prime the token through a restore, then a request issued with it succeeds
    // without any further refresh.
    final restore = await api.tryRestoreSession();
    expect(restore.outcome, RefreshOutcome.ok);
    final r = await api.apiFetch('/api/pages');
    expect(r.statusCode, 200);
    expect(refreshCalls, 1);
  });

  // A refused renewal ends the session but keeps the account id: the copy of
  // the phone and its queue wait, hidden, for a reconnection to that account
  // (offline sync, H25). Only a deleted account forgets it (H24).
  for (final (body, label) in [
    ('{"error":"x","code":"invalid"}', 'a spent or expired session'),
    ('{"error":"x","code":"session_expired"}', 'an expired session (a server before chantier 9)'),
    ('{"error":"bad"}', 'a refusal without a reason (an older server)'),
  ]) {
    test('$label: the session ends with "log in again", the account id is kept', () async {
      final client = MockClient((req) async {
        if (req.url.path == '/api/auth/refresh') return http.Response(body, 401);
        return http.Response('{}', 401);
      });
      final tokens = FakeTokens(refresh: 'r1')..userId = 'u1';
      final api = ApiService.custom(client: client, tokens: tokens);
      final ends = <SessionEnd>[];
      api.onSessionEnded = ends.add;

      final r = await api.apiFetch('/api/pages');

      expect(r.statusCode, 401);
      expect(ends, [SessionEnd.reconnect]);
      expect(tokens.refresh, isNull, reason: 'the refused token is gone');
      expect(tokens.userId, 'u1', reason: 'the account the copy belongs to is remembered');
    });
  }

  test('a deleted account ends the session and forgets the account (H24)', () async {
    final client = MockClient((req) async {
      if (req.url.path == '/api/auth/refresh') return http.Response('{"error":"x","code":"account_deleted"}', 401);
      return http.Response('{}', 401);
    });
    final tokens = FakeTokens(refresh: 'r1')..userId = 'u1';
    final api = ApiService.custom(client: client, tokens: tokens);
    final ends = <SessionEnd>[];
    api.onSessionEnded = ends.add;

    await api.apiFetch('/api/pages');

    expect(ends, [SessionEnd.accountDeleted]);
    expect(tokens.refresh, isNull);
    expect(tokens.userId, isNull);
  });

  test('at launch, a refused session is reported with its reason', () async {
    final client = MockClient((req) async => http.Response('{"error":"x","code":"account_deleted"}', 401));
    final tokens = FakeTokens(refresh: 'r1')..userId = 'u1';
    final api = ApiService.custom(client: client, tokens: tokens);

    final r = await api.tryRestoreSession();

    expect(r.outcome, RefreshOutcome.accountDeleted);
    expect(tokens.userId, isNull);
  });

  test('offline refresh keeps the stored session and does not expire it', () async {
    final client = MockClient((req) async {
      if (req.url.path == '/api/auth/refresh') throw http.ClientException('no network');
      return http.Response('{}', 401);
    });
    final tokens = FakeTokens(refresh: 'r1');
    final api = ApiService.custom(client: client, tokens: tokens);
    var expired = false;
    api.onSessionEnded = (_) => expired = true;

    final restore = await api.tryRestoreSession();
    expect(restore.outcome, RefreshOutcome.offline);
    expect(restore.profile, isNull);

    // The access token ran out and the renewal cannot reach the server: that
    // is no network, not a refused session (minor 10 of the review).
    await expectLater(api.apiFetch('/api/pages'), throwsA(isA<ApiUnreachable>()));
    expect(expired, isFalse);
    expect(tokens.refresh, 'r1');
  });

  test('a 5xx on refresh is transient, not a logout', () async {
    final client = MockClient((req) async {
      if (req.url.path == '/api/auth/refresh') return http.Response('oops', 503);
      return http.Response('{}', 401);
    });
    final tokens = FakeTokens(refresh: 'r1');
    final api = ApiService.custom(client: client, tokens: tokens);
    var expired = false;
    api.onSessionEnded = (_) => expired = true;

    final restore = await api.tryRestoreSession();
    expect(restore.outcome, RefreshOutcome.offline);
    expect(expired, isFalse);
    expect(tokens.refresh, 'r1');
  });

  test('tryRestoreSession returns the profile, stores the new tokens and the userId', () async {
    final client = MockClient((req) async => http.Response(
          jsonEncode({'accessToken': 'a', 'refreshToken': 'r2', 'userId': 'u1', 'vip': true}),
          200,
        ));
    final tokens = FakeTokens(refresh: 'r1');
    final api = ApiService.custom(client: client, tokens: tokens);
    Map<String, dynamic>? seen;
    api.onTokensRefreshed = (profile) => seen = profile;

    final restore = await api.tryRestoreSession();

    expect(restore.outcome, RefreshOutcome.ok);
    expect(restore.profile!['userId'], 'u1');
    expect(restore.profile!['vip'], isTrue);
    expect(tokens.refresh, 'r2');
    expect(tokens.userId, 'u1');
    expect(seen?['userId'], 'u1');
  });

  test('without a stored refresh token the session is invalid, not offline', () async {
    final client = MockClient((req) async => http.Response('{}', 200));
    final api = ApiService.custom(client: client, tokens: FakeTokens());
    final restore = await api.tryRestoreSession();
    expect(restore.outcome, RefreshOutcome.invalid);
  });

  // --- chantier 9, lot 1: a session that says why it ended, and the key ------

  test('a request refused with its reason ends the session at once, without renewing (cases 51, 52)', () async {
    for (final (code, end) in [('password_changed', SessionEnd.passwordChanged), ('session_revoked', SessionEnd.revoked), ('account_deleted', SessionEnd.accountDeleted)]) {
      final paths = <String>[];
      final client = MockClient((req) async {
        paths.add(req.url.path);
        return http.Response('{"error":"Session ended","code":"$code"}', 401);
      });
      final tokens = FakeTokens(refresh: 'r1')..userId = 'u1';
      final api = ApiService.custom(client: client, tokens: tokens);
      final ends = <SessionEnd>[];
      api.onSessionEnded = ends.add;
      await api.apiFetch('/api/pages');
      expect(ends, [end], reason: code);
      expect(paths, ['/api/pages'], reason: '$code: no renewal attempted');
    }
  });

  group('a deletion asked on this phone (cases 65 and 66)', () {
    late List<String> paths;
    late FakeKeys keys;
    late FakeTokens tokens;

    ApiService api(Future<http.Response> Function(http.Request) answer) {
      paths = [];
      return ApiService.custom(
        client: MockClient((req) async {
          paths.add('${req.method} ${req.url.path}');
          return answer(req);
        }),
        tokens: tokens,
        keys: keys,
      );
    }

    setUp(() {
      keys = FakeKeys();
      tokens = FakeTokens(refresh: 'r1')..userId = 'u1';
    });

    test('its answer lost: a later « account deleted » is this deletion, never « deleted on another device » (review, important 1)', () async {
      var deleted = false;
      final a = api((req) async {
        if (req.method == 'DELETE') {
          deleted = true; // done on the server…
          throw http.ClientException('connection reset'); // …and the answer lost
        }
        if (req.url.path == '/api/auth/refresh') return http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r2', 'userId': 'u1'}), 200);
        return deleted ? http.Response('{"error":"Session ended","code":"account_deleted"}', 401) : http.Response('{}', 200);
      });
      final ends = <SessionEnd>[];
      a.onSessionEnded = ends.add;
      expect(await a.deleteAccount(), isFalse, reason: 'the phone cannot know yet');
      expect(ends, isEmpty);
      await a.apiFetch('/api/sync?since=0'); // the sync's next request
      expect(ends, [SessionEnd.deletedHere]);
      expect(tokens.userId, isNull);
      expect(keys.asked, isEmpty, reason: 'forgotten with the account');
    });

    test('its answer lost, then the app closed: at the next launch too', () async {
      final first = api((req) async => req.method == 'DELETE'
          ? throw http.ClientException('connection reset')
          : http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r2', 'userId': 'u1'}), 200));
      await first.tryRestoreSession();
      expect(await first.deleteAccount(), isFalse);
      final relaunched = api((req) async => http.Response('{"error":"x","code":"account_deleted"}', 401));
      final r = await relaunched.tryRestoreSession();
      expect(r.end, SessionEnd.deletedHere);
    });

    test('refused because the session had already ended for another reason: that reason ends it, not « réessayez » (review, minor 4)', () async {
      final a = api((req) async => http.Response('{"error":"Session ended","code":"password_changed"}', 401));
      final ends = <SessionEnd>[];
      a.onSessionEnded = ends.add;
      expect(await a.deleteAccount(), isFalse);
      expect(ends, [SessionEnd.passwordChanged]);
    });

    test('an invisible account the server never had is deleted on the phone alone, without the network (review, minor 3)', () async {
      keys.keys['u1'] = 'k';
      tokens.refresh = null;
      final a = api((req) async => throw http.ClientException('no network'));
      final ends = <SessionEnd>[];
      a.onSessionEnded = ends.add;
      expect(await a.deletesOnPhoneOnly(), isTrue);
      expect(await a.deleteAccount(), isTrue);
      expect(paths, isEmpty);
      expect(ends, [SessionEnd.deletedHere]);
      expect(keys.keys, isEmpty);
    });
  });

  test('a session ends once, however many requests learn it at the same time (review, minor 5)', () async {
    final client = MockClient((req) async => http.Response('{"error":"Session ended","code":"session_revoked"}', 401));
    final api = ApiService.custom(client: client, tokens: FakeTokens(refresh: 'r1')..userId = 'u1');
    final ends = <SessionEnd>[];
    api.onSessionEnded = ends.add;
    await Future.wait([api.apiFetch('/api/pages'), api.apiFetch('/api/sync?since=0'), api.sessionEndedByServer('session_revoked')]);
    expect(ends, [SessionEnd.revoked]);
  });

  test('a refusal with its reason drops the access token even when the key cannot reach the server (review, minor 10)', () async {
    final keys = FakeKeys()..keys['u1'] = 'k'..created.add('u1');
    final api = ApiService.custom(
      client: MockClient((req) async => req.url.path == '/api/auth/key'
          ? throw http.ClientException('no network')
          : req.url.path == '/api/auth/refresh'
              ? http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r2', 'userId': 'u1'}), 200)
              : http.Response('{"error":"Session ended","code":"session_revoked"}', 401)),
      tokens: FakeTokens(refresh: 'r1')..userId = 'u1',
      keys: keys,
    );
    await api.tryRestoreSession();
    expect(api.accessToken, 'a1');
    await expectLater(api.apiFetch('/api/pages'), throwsA(isA<ApiUnreachable>()));
    expect(api.accessToken, isNull, reason: 'a dead token is not kept to be refused again');
  });

  // Review of lot 5, M12: the keychain may be unreadable (a phone locked)
  // at the moment a session ends or the person signs out.
  test('signing out never throws, even when the keychain cannot be read', () async {
    final keys = LockedKeys()..keys['u1'] = 'k'..created.add('u1');
    final tokens = FakeTokens(refresh: 'r1')..userId = 'u1';
    final api = ApiService.custom(client: MockClient((req) async => http.Response('{"ok":true}', 200)), tokens: tokens, keys: keys);
    keys.locked = true;
    await api.logout();
    expect([api.accessToken, tokens.refresh, tokens.userId], [null, null, null]);
  });

  test('a session that ends is told even when the keychain cannot be written', () async {
    final keys = LockedKeys()..keys['u1'] = 'k'..created.add('u1');
    final api = ApiService.custom(
      client: MockClient((req) async => http.Response('{"error":"Session ended","code":"account_deleted"}', 401)),
      tokens: FakeTokens(refresh: 'r1')..userId = 'u1',
      keys: keys,
    );
    final ends = <SessionEnd>[];
    api.onSessionEnded = ends.add;
    keys.locked = true;
    await api.apiFetch('/api/pages');
    expect(ends, [SessionEnd.accountDeleted]);
  });

  test('an invisible account the server does not have yet goes to /invisible, never through a stray refresh token (review, minor 1)', () async {
    final keys = FakeKeys()..keys['u1'] = 'k';
    final paths = <String>[];
    final api = ApiService.custom(
      client: MockClient((req) async {
        paths.add(req.url.path);
        return switch (req.url.path) {
          '/api/auth/refresh' => http.Response(jsonEncode({'accessToken': 'x', 'refreshToken': 'x', 'userId': 'someone-else'}), 200),
          '/api/auth/invisible' => http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r2', 'userId': 'u1'}), 201),
          _ => http.Response('{}', 404),
        };
      }),
      tokens: FakeTokens(refresh: 'stale')..userId = 'u1',
      keys: keys,
    );
    final r = await api.tryRestoreSession();
    expect(r.outcome, RefreshOutcome.ok);
    expect(paths, ['/api/auth/invisible']);
  });

  group('the key of an invisible account', () {
    const key = 'k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k';
    late List<http.Request> seen;

    ApiService api(Future<http.Response> Function(http.Request) answer, {String? refresh, FakeKeys? keys}) {
      seen = [];
      return ApiService.custom(
        client: MockClient((req) async {
          seen.add(req);
          return answer(req);
        }),
        tokens: FakeTokens(refresh: refresh)..userId = 'u1',
        keys: keys ?? (FakeKeys()..keys['u1'] = key..created.add('u1')),
      );
    }

    String session(String access) => jsonEncode({'accessToken': access, 'refreshToken': 'r-$access', 'userId': 'u1', 'kind': 'invisible', 'methods': []});

    test('case 6: its creation refused for the limit, the account is born with its proof, then opens by its key (review of lot 3, I2)', () async {
      final keys = FakeKeys()..keys['u1'] = key; // never created on the server
      final a = api((req) async => switch (req.url.path) {
            '/api/auth/invisible' => http.Response('{"error":"Too many","code":"too_many"}', 429),
            '/api/auth/identity/prove' => http.Response('{"token":"proof-token-0123456789abcdef","exists":false,"passwordNotice":false}', 200),
            '/api/auth/key' => http.Response(session('a2'), 200),
            _ => http.Response('{}', 401),
          }, keys: keys);
      final proof = await a.proveIdentity(email: 'moi@exemple.fr', code: '123456', requestId: 'r-1');
      expect(proof['token'], 'proof-token-0123456789abcdef');
      final asked = seen.firstWhere((q) => q.url.path == '/api/auth/identity/prove');
      expect(asked.headers['Authorization'], isNull);
      expect(jsonDecode(asked.body), {'email': 'moi@exemple.fr', 'code': '123456', 'requestId': 'r-1', 'id': 'u1', 'key': key});
      expect(keys.created, contains('u1'), reason: 'born on the server with its proof');
      expect(a.accessToken, 'a2', reason: 'its session, by the key');
    });

    // Chantier 9, lot 3: an identity given from another device, or the account
    // absorbed by another: the key no longer opens it, the copy is kept.
    // (`purged`, the invisible account erased by the server, has its own way on since lot 5: its copy goes
    // back to the server, or the session ends for a phone without one — « what follows a key », above.)
    for (final (code, end) in [('identity_added', SessionEnd.identityAdded), ('joined', SessionEnd.joined), ('merged', SessionEnd.merged)]) {
      test('a session ended with `$code`: never reopened by the key, the copy kept', () async {
        final a = api((req) async => switch (req.url.path) {
              '/api/auth/key' => http.Response(session('a2'), 200),
              _ => http.Response('{"error":"Session ended","code":"$code"}', 401),
            }, refresh: 'r1');
        final ends = <SessionEnd>[];
        a.onSessionEnded = ends.add;
        await a.apiFetch('/api/pages');
        expect(ends, [end]);
        expect(seen.map((q) => q.url.path), ['/api/pages'], reason: 'neither a renewal nor the key');
        expect(end.keepsCopy, isTrue, reason: 'the phone keeps what it had, and its queue (H25)');
      });

      test('the key says `$code` on a launch: the session ends with it, the copy kept', () async {
        final a = api((req) async => switch (req.url.path) {
              '/api/auth/refresh' => http.Response('{"error":"x","code":"invalid"}', 401),
              _ => http.Response('{"error":"x","code":"$code"}', 401),
            }, refresh: 'r1');
        final restored = await a.tryRestoreSession();
        expect(restored.end, end);
        expect(seen.map((q) => q.url.path), ['/api/auth/refresh', '/api/auth/key']);
      });
    }

    test('a renewal refused reopens the session with the key, unseen (principle 4)', () async {
      final a = api((req) async => switch (req.url.path) {
            '/api/auth/refresh' => http.Response('{"error":"x","code":"invalid"}', 401),
            '/api/auth/key' => http.Response(session('a2'), 200),
            _ => req.headers['Authorization'] == 'Bearer a2' ? http.Response('[]', 200) : http.Response('{}', 401),
          }, refresh: 'r1');
      final ends = <SessionEnd>[];
      a.onSessionEnded = ends.add;
      final r = await a.apiFetch('/api/pages');
      expect(r.statusCode, 200);
      expect(ends, isEmpty);
      expect(seen.map((q) => q.url.path), ['/api/pages', '/api/auth/refresh', '/api/auth/key', '/api/pages']);
    });

    // Review of lot 5, I5: each opening by the key is a new session. A
    // phone that still holds a token of the account (an app reinstalled:
    // the keychain kept it) names it, so that the server replaces that
    // session instead of leaving it open as « another device ».
    test('opening by the key names the session this phone still holds, when it holds one', () async {
      final a = api((req) async => http.Response(session('a2'), 200), refresh: 'r-old');
      await a.openFound(id: 'u1', key: key, found: 'device');
      expect(jsonDecode(seen.single.body), {'id': 'u1', 'key': key, 'found': 'device', 'previous': 'r-old'});
      final b = api((req) async => http.Response(session('a2'), 200));
      await b.openFound(id: 'u1', key: key, found: 'synced');
      expect(jsonDecode(seen.single.body), {'id': 'u1', 'key': key, 'found': 'synced'});
      final c = api((req) async => req.url.path == '/api/auth/key' ? http.Response(session('a2'), 200) : http.Response('{"error":"x","code":"invalid"}', 401), refresh: 'r1');
      await c.tryRestoreSession();
      expect(jsonDecode(seen.last.body), {'id': 'u1', 'key': key, 'previous': 'r1'});
    });

    // Review of lot 5, C1: a phone that signed in to the account its
    // invisible account became must not keep that account's old key — a
    // session closed on purpose would end as « an identity was added »,
    // with « Continuer sans compte avec les trackers de cet appareil ».
    test('a session closed from elsewhere stays closed for that reason: a key that turns out spent says nothing more', () async {
      for (final code in ['session_revoked', 'password_changed']) {
        final a = api((req) async => req.url.path == '/api/auth/key'
            ? http.Response('{"error":"x","code":"identity_added"}', 401)
            : http.Response('{"error":"Session ended","code":"$code"}', 401), refresh: 'r1');
        final ends = <SessionEnd>[];
        a.onSessionEnded = ends.add;
        await a.apiFetch('/api/pages');
        expect(ends, [code == 'session_revoked' ? SessionEnd.revoked : SessionEnd.passwordChanged], reason: code);
      }
    });

    test('a session stored for an account that has an identity forgets the key this phone kept for it', () async {
      final keys = FakeKeys()..keys['u1'] = key..created.add('u1');
      final a = api((req) async => http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r2', 'userId': 'u1', 'kind': 'attached', 'methods': ['apple'], 'email': null}), 200),
          refresh: 'r1', keys: keys);
      expect((await a.tryRestoreSession()).outcome, RefreshOutcome.ok);
      expect([keys.keys['u1'], keys.created.contains('u1')], [null, false]);
      // …and an invisible account keeps its own.
      final own = FakeKeys()..keys['u1'] = key..created.add('u1');
      final b = api((req) async => http.Response(session('a1'), 200), refresh: 'r1', keys: own);
      await b.tryRestoreSession();
      expect(own.keys['u1'], key);
    });

    test('without any token, the key creates the account once, then reopens it (case 5)', () async {
      final keys = FakeKeys()..keys['u1'] = key;
      final a = api((req) async => switch (req.url.path) {
            '/api/auth/invisible' => http.Response(session('a1'), 201),
            '/api/auth/key' => http.Response(session('a3'), 200),
            _ => req.headers['Authorization'] == null ? http.Response('{"error":"Missing token"}', 401) : http.Response('[]', 200),
          }, keys: keys);
      expect((await a.apiFetch('/api/pages')).statusCode, 200);
      expect(keys.created, {'u1'}, reason: 'created: the next reopening goes through /key');
      expect(jsonDecode(seen.firstWhere((q) => q.url.path == '/api/auth/invisible').body), {'id': 'u1', 'key': key});
    });

    test('a deleted account: the session ends as deleted, and the key is forgotten', () async {
      final keys = FakeKeys()..keys['u1'] = key..created.add('u1');
      final a = api((req) async => req.url.path == '/api/auth/key'
          ? http.Response('{"error":"x","code":"account_deleted"}', 401)
          : http.Response('{}', 401), keys: keys);
      final ends = <SessionEnd>[];
      a.onSessionEnded = ends.add;
      await a.apiFetch('/api/pages');
      expect(ends, [SessionEnd.accountDeleted]);
      expect(keys.keys, isEmpty);
    });

    test('no network on the way, or too many requests: no session end, the phone keeps its copy', () async {
      for (final answer in [
        (http.Request req) async => req.url.path == '/api/auth/key' ? throw http.ClientException('no network') : http.Response('{}', 401),
        (http.Request req) async => req.url.path == '/api/auth/key' ? http.Response('{"code":"too_many"}', 429) : http.Response('{}', 401),
        (http.Request req) async => req.url.path == '/api/auth/key' ? http.Response('{"error":"down"}', 503) : http.Response('{}', 401),
      ]) {
        final a = api(answer);
        final ends = <SessionEnd>[];
        a.onSessionEnded = ends.add;
        await expectLater(a.apiFetch('/api/pages'), throwsA(isA<ApiUnreachable>()));
        expect(ends, isEmpty);
      }
    });

    test('the key travels only to /invisible and /key, never with another request', () async {
      final a = api((req) async => switch (req.url.path) {
            '/api/auth/key' => http.Response(session('a2'), 200),
            _ => req.headers['Authorization'] == 'Bearer a2' ? http.Response('[]', 200) : http.Response('{}', 401),
          });
      await a.apiFetch('/api/pages');
      for (final q in seen.where((q) => q.url.path != '/api/auth/key')) {
        expect('${q.headers}${q.body}${q.url}'.contains(key), isFalse, reason: q.url.path);
      }
    });
  });

  group('the Android restore key: made on the server\'s word, erased with its session (chantier 9, lot 6)', () {
    const attached = {'accessToken': 'a1', 'refreshToken': 'r1', 'userId': 'u1', 'kind': 'attached', 'methods': ['email']};
    late FakeKeys keys;
    late FakeTokens tokens;
    late FakeRestoreKey phone;
    late List<http.Request> sent;
    late DateTime now;
    var logoutStatus = 200;
    var keepStatus = 200;

    /// A phone in the session `a1` of the account `u1`.
    Future<ApiService> signedIn({bool? invisible = false}) async {
      final api = ApiService.custom(
        client: MockClient((req) async {
          sent.add(req);
          switch (req.url.path) {
            case '/api/auth/login':
              return http.Response(jsonEncode(attached), 200);
            case '/api/auth/restore-key/options':
              return http.Response(jsonEncode({'options': {'challenge': 'c${sent.length}', 'rp': {'id': 'diandian.overridedev.com'}}}), 200);
            case '/api/auth/restore-key':
              return http.Response(keepStatus == 200 ? '{"ok":true}' : '{"error":"refused","code":"invalid"}', keepStatus);
            case '/api/auth/logout':
              if (logoutStatus == 0) throw http.ClientException('no network');
              return http.Response('{"ok":true}', logoutStatus);
            default:
              return http.Response('{"error":"Session ended","code":"session_revoked"}', 401);
          }
        }),
        tokens: tokens, keys: keys, restoreKey: phone, restoreInvisible: invisible, clock: () => now,
      );
      await api.login('moi@exemple.fr', 'x');
      sent.clear();
      return api;
    }

    List<String> paths() => [for (final r in sent) r.url.path];

    setUp(() {
      keys = FakeKeys();
      tokens = FakeTokens();
      phone = FakeRestoreKey();
      sent = [];
      now = DateTime(2026, 12, 7, 10);
      logoutStatus = 200;
      keepStatus = 200;
    });

    test('a session that has no key gets one: the server\'s challenge, the phone\'s key, its public half kept', () async {
      final api = await signedIn();
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      expect(paths(), ['/api/auth/restore-key/options', '/api/auth/restore-key']);
      expect(sent.map((r) => r.headers['Authorization']), everyElement('Bearer a1'), reason: 'both asked by the session');
      expect(jsonDecode(sent.last.body), {'response': {'id': 'key-1', 'made': 'c1'}, 'refreshToken': 'r1'}, reason: 'the answer of the phone, as an object — with the session\'s refresh token: an access token alone makes no key');
      expect([phone.calls, phone.held], [['create'], 'key-1']);
      expect(keys.notes, isEmpty, reason: 'made with the backup: nothing to do again');
    });

    test('a session that has its key, or that is told nothing, asks nothing of the phone', () async {
      final api = await signedIn();
      await api.keepRestoreKey({...attached, 'restoreKey': true});
      await api.keepRestoreKey(attached); // an iPhone, an older server, the lot switched off
      await api.keepRestoreKey({...attached, 'restoreKey': 'false'});
      expect([paths(), phone.calls], [isEmpty, isEmpty]);
    });

    test('a phone that cannot hold a key is asked nothing', () async {
      phone.supported = false;
      final api = await signedIn();
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      expect([api.restoreKeySupported, paths(), phone.calls], [false, isEmpty, isEmpty]);
    });

    test('an account without an identity gets none while the constant is off, one when it is on', () async {
      const invisible = {'accessToken': 'a1', 'refreshToken': 'r1', 'userId': 'u1', 'kind': 'invisible', 'methods': <String>[], 'restoreKey': false};
      var api = await signedIn();
      await api.keepRestoreKey(invisible);
      await api.keepRestoreKey({'userId': 'u1', 'restoreKey': false}); // its kind not said: never taken for an account with an identity
      expect([paths(), phone.calls], [isEmpty, isEmpty]);
      api = await signedIn(invisible: true);
      await api.keepRestoreKey(invisible);
      expect([paths().length, phone.held], [2, 'key-1']);
    });

    // Open points, 2026-12-08: on in this release; the server's switch (RESTORE_KEYS_INVISIBLE=off) says nothing, and none is made.
    test('the release\'s own setting: an account without an identity gets one — none when the server says nothing of it', () async {
      const invisible = {'accessToken': 'a1', 'refreshToken': 'r1', 'userId': 'u1', 'kind': 'invisible', 'methods': <String>[]};
      final api = await signedIn(invisible: null);
      await api.keepRestoreKey(invisible);
      expect([paths(), phone.calls], [isEmpty, isEmpty], reason: 'the switch off: no field');
      await api.keepRestoreKey({...invisible, 'restoreKey': false});
      expect([paths().length, phone.held], [2, 'key-1']);
    });

    test('two answers that say « no key » at once make one key', () async {
      final api = await signedIn();
      phone.creating = Completer<void>();
      final first = api.keepRestoreKey({...attached, 'restoreKey': false});
      final second = api.keepRestoreKey({...attached, 'restoreKey': false});
      phone.creating!.complete();
      await Future.wait([first, second]);
      expect([phone.calls, paths().length], [['create'], 2]);
    });

    test('a phone that says it cannot is not asked again for 30 days, launch after launch', () async {
      phone.failure = const RestoreKeyUnavailable();
      var api = await signedIn();
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      expect([paths(), phone.calls], [['/api/auth/restore-key/options'], ['create']]);
      expect(keys.notes['unsupported'], now.toIso8601String());

      phone.calls.clear();
      now = now.add(const Duration(days: 29));
      api = await signedIn(); // another launch
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      expect([paths(), phone.calls], [isEmpty, isEmpty], reason: 'not even the server is asked');

      now = now.add(const Duration(days: 2));
      phone.failure = null; // Google Play services were updated since
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      expect([phone.held, keys.notes.containsKey('unsupported')], ['key-1', false]);
    });

    test('a creation that fails is not tried again before the next launch — but another account is', () async {
      phone.failure = const RestoreKeyFailure('CreateCredentialUnknownException');
      final api = await signedIn();
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      expect(phone.calls, ['create'], reason: 'once in this launch');
      phone.failure = null;
      await api.keepRestoreKey({...attached, 'userId': 'u2', 'restoreKey': false});
      expect(phone.held, 'key-1');
      expect(keys.notes, isEmpty, reason: 'a failure of the moment is no « cannot »');
    });

    test('a key the server refuses is not made again at every launch: a day later (final review, M6)', () async {
      keepStatus = 400;
      var api = await signedIn();
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      expect(paths(), ['/api/auth/restore-key/options', '/api/auth/restore-key']);
      api = await signedIn(); // another launch
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      expect([paths(), phone.calls], [isEmpty, ['create']], reason: 'the phone\'s key is not replaced launch after launch');
      now = now.add(const Duration(days: 1, minutes: 1));
      keepStatus = 200;
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      expect([phone.held, keys.notes.containsKey('rejected')], ['key-2', false]);
    });

    test('a server that cannot answer now is no refusal: tried again at the next launch', () async {
      keepStatus = 503;
      var api = await signedIn();
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      expect(keys.notes.containsKey('rejected'), isFalse);
      keepStatus = 200;
      api = await signedIn();
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      expect(phone.held, 'key-2');
    });

    test('a key made without the backup is made again a week later, not before', () async {
      phone.cloud = false; // no backup, or no screen lock, that day
      final api = await signedIn();
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      expect([phone.held, keys.notes['local']], ['key-1', now.toIso8601String()]);

      now = now.add(const Duration(days: 6));
      await api.keepRestoreKey({...attached, 'restoreKey': true});
      expect(phone.held, 'key-1', reason: 'not yet');

      now = now.add(const Duration(days: 2));
      phone.cloud = true; // a screen lock was set since
      await api.keepRestoreKey({...attached, 'restoreKey': true});
      expect([phone.held, keys.notes.containsKey('local')], ['key-2', false], reason: 'made again, with the backup this time');
      now = now.add(const Duration(days: 30));
      await api.keepRestoreKey({...attached, 'restoreKey': true});
      expect(phone.held, 'key-2', reason: 'and that is the end of it');
    });

    test('a key made lifts the mark of a restore that was refused: a new key deserves a new try', () async {
      keys.notes['tried'] = now.toIso8601String();
      final api = await signedIn();
      await api.keepRestoreKey({...attached, 'restoreKey': false});
      expect(keys.notes.containsKey('tried'), isFalse);
    });

    test('signing out erases the key from the phone, and tells the server', () async {
      phone.held = 'key-1';
      final api = await signedIn();
      await api.logout();
      expect([phone.calls, phone.held], [['clear'], null]);
      expect(paths(), ['/api/auth/logout']);
      expect(keys.notes, isEmpty, reason: 'the server was told: nothing left to close');
    });

    test('signing out offline keeps the session\'s token: the server is told when the network returns', () async {
      phone.held = 'key-1';
      logoutStatus = 0;
      final api = await signedIn();
      await api.logout();
      expect([phone.held, tokens.refresh, api.accessToken], [null, null, null], reason: 'signed out on the phone all the same');
      expect(jsonDecode(keys.notes['close']!), ['r1']);

      sent.clear();
      await api.closeLeftSessions(); // still no network
      expect(jsonDecode(keys.notes['close']!), ['r1']);

      logoutStatus = 500;
      await api.closeLeftSessions(); // the server is down
      expect(jsonDecode(keys.notes['close']!), ['r1']);

      logoutStatus = 200;
      sent.clear();
      await api.closeLeftSessions();
      expect([paths(), jsonDecode(sent.single.body), sent.single.headers.containsKey('Authorization')], [['/api/auth/logout'], {'refreshToken': 'r1'}, false], reason: 'by the session\'s own token, no access token');
      expect(keys.notes.containsKey('close'), isFalse);
      sent.clear();
      await api.closeLeftSessions();
      expect(sent, isEmpty, reason: 'nothing left: nothing asked');
    });

    test('a session the server no longer knows is not asked again', () async {
      keys.notes['close'] = jsonEncode(['r-old', 'r-older']);
      logoutStatus = 401;
      final api = await signedIn();
      await api.closeLeftSessions();
      expect([sent.length, keys.notes.containsKey('close')], [2, false]);
    });

    test('a sign-out the server refuses for the moment (a renewal that cannot be made) keeps the token too', () async {
      logoutStatus = 429;
      final api = await signedIn();
      await api.logout();
      expect(jsonDecode(keys.notes['close']!), ['r1']);
    });

    test('a session the server closed erases the key from the phone; one it did not decide keeps it', () async {
      for (final (code, erased) in [('session_revoked', true), ('password_changed', true), ('account_deleted', true), ('invalid', false)]) {
        final device = FakeRestoreKey(held: 'key-1');
        final api = ApiService.custom(
          client: MockClient((req) async => http.Response(jsonEncode({'error': 'Session ended', 'code': code}), 401)),
          tokens: FakeTokens(refresh: 'r1')..userId = 'u1', keys: FakeKeys(), restoreKey: device,
        );
        await api.apiFetch('/api/pages');
        await Future<void>.delayed(Duration.zero);
        expect(device.held, erased ? null : 'key-1', reason: code);
      }
    });

    test('a phone that never answers the erasure does not keep the person signed in: the tokens go first (final review, I4)', () async {
      phone.held = 'key-1';
      phone.erasing = Completer<void>(); // never completed
      final api = await signedIn();
      unawaited(api.logout());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect([tokens.refresh, tokens.userId, api.accessToken], [null, null, null]);
    });

    test('an erasure asked before a creation never erases the key that creation makes', () async {
      phone.held = 'key-0';
      phone.erasing = Completer<void>(); // the erasure is slow
      final api = await signedIn();
      final out = api.logout();
      await Future<void>.delayed(Duration.zero);
      await api.login('moi@exemple.fr', 'x');
      final made = api.keepRestoreKey({...attached, 'restoreKey': false});
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(phone.calls, ['clear'], reason: 'the creation waits for the erasure asked before it');
      phone.erasing!.complete();
      await Future.wait([out, made]);
      expect([phone.calls, phone.held], [['clear', 'create'], 'key-1']);
    });
  });

  group('a phone opens by the restore key it holds (chantier 9, lot 6, case 89)', () {
    const opened = {'accessToken': 'a9', 'refreshToken': 'r9', 'userId': 'u1', 'kind': 'attached', 'methods': ['email'], 'email': 'moi@exemple.fr', 'restoreKey': false};
    late FakeKeys keys;
    late FakeTokens tokens;
    late FakeRestoreKey phone;
    late List<http.Request> sent;
    late Map<String, FutureOr<http.Response> Function(http.Request)> routes;
    late DateTime now;

    ApiService build({bool invisibleToo = true}) => ApiService.custom(
          client: MockClient((req) async {
            sent.add(req);
            final answer = routes[req.url.path];
            if (answer == null) return http.Response('{"error":"no route"}', 404);
            return answer(req);
          }),
          tokens: tokens, keys: keys, restoreKey: phone, restoreInvisible: invisibleToo, clock: () => now,
        );
    List<String> paths() => [for (final r in sent) r.url.path];
    Map<String, dynamic> body(http.Request r) => (jsonDecode(r.body) as Map).cast<String, dynamic>();
    http.Response refusal(int status, String code) => http.Response(jsonEncode({'error': 'refused', 'code': code}), status);

    setUp(() {
      keys = FakeKeys();
      tokens = FakeTokens();
      phone = FakeRestoreKey(held: 'key-1');
      sent = [];
      now = DateTime(2026, 12, 7, 10);
      routes = {
        '/api/auth/restore/options': (_) => http.Response(jsonEncode({'options': {'challenge': 'from-the-server', 'rpId': 'diandian.overridedev.com', 'allowCredentials': <String>[]}}), 200),
        '/api/auth/restore': (_) => http.Response(jsonEncode(opened), 200),
        '/api/auth/logout': (_) => http.Response('{"ok":true}', 200),
      };
    });

    test('a phone that holds no key knows it at once: nothing is asked of the server', () async {
      phone.held = null;
      final api = build();
      expect((await api.restoreByKey(holds: const [])).verdict, RestoreVerdict.none);
      expect(sent, isEmpty);
      expect(phone.asked.single['rpId'], RestoreKey.rpId, reason: 'asked under the name the keys are made with');
      expect(phone.asked.single['challenge'], matches(RegExp(r'^[A-Za-z0-9_-]{43}$')), reason: 'a challenge of the phone\'s own: only to know whether a key is there');
      expect((await api.restoreByKey(holds: const [])).verdict, RestoreVerdict.none);
      expect(phone.asked.last['challenge'], isNot(phone.asked.first['challenge']));
    });

    test('a phone that cannot hold a key, or an iPhone, asks nothing at all', () async {
      phone.failure = const RestoreKeyUnavailable();
      expect((await build().restoreByKey(holds: const [])).verdict, RestoreVerdict.none);
      phone
        ..failure = null
        ..supported = false
        ..calls.clear();
      expect((await build().restoreByKey(holds: const [])).verdict, RestoreVerdict.none);
      expect([sent, phone.calls], [isEmpty, isEmpty]);
    });

    test('a key that is there signs the server\'s challenge and opens a session — not kept yet', () async {
      final api = build();
      final answer = await api.restoreByKey(holds: const ['u1', 'u7']);
      expect([answer.verdict, answer.data], [RestoreVerdict.opened, opened]);
      expect(paths(), ['/api/auth/restore/options', '/api/auth/restore']);
      expect(sent.map((r) => r.headers.containsKey('Authorization')), everyElement(false), reason: 'no session yet');
      final asked = body(sent.last);
      expect(asked['response'], {'id': 'key-1', 'signed': 'from-the-server'}, reason: 'the server\'s challenge, signed, as an object');
      expect(asked['holds'], ['u1', 'u7']);
      expect([asked['requestId'], asked['key']], [matches(RegExp(r'^[0-9a-f-]{36}$')), matches(RegExp(r'^[A-Za-z0-9_-]{43}$'))]);
      expect(answer.accountKey, asked['key'], reason: 'the key that was sent comes back with the answer');
      expect([tokens.refresh, tokens.userId, api.accessToken], [null, null, null], reason: 'the caller decides whether to enter');

      await api.adoptRestored(answer.data!, accountKey: answer.accountKey);
      expect([tokens.refresh, tokens.userId, api.accessToken], ['r9', 'u1', 'a9']);
      expect(keys.keys, isEmpty, reason: 'an account that has an identity keeps no key');
      expect(keys.notes, isEmpty, reason: 'the request is over');
    });

    test('an account without an identity is entered with the key this phone drew for it, kept before the session', () async {
      routes['/api/auth/restore'] = (_) => http.Response(jsonEncode({...opened, 'kind': 'invisible', 'methods': <String>[], 'email': null}), 200);
      final api = build();
      final answer = await api.restoreByKey(holds: const ['u1']);
      final drawn = body(sent.last)['key'] as String;
      keys.notes.remove('pending'); // lost meanwhile: the key kept is the one that was SENT, never another (final review, M5)
      await api.adoptRestored(answer.data!, accountKey: answer.accountKey);
      expect([keys.keys['u1'], keys.created.contains('u1'), tokens.refresh], [drawn, true, 'r9']);
    });

    test('an account without an identity is never entered without the key that was sent for it', () async {
      routes['/api/auth/restore'] = (_) => http.Response(jsonEncode({...opened, 'kind': 'invisible'}), 200);
      final api = build();
      final answer = await api.restoreByKey(holds: const ['u1']);
      await expectLater(api.adoptRestored(answer.data!, accountKey: null), throwsA(anything));
      expect([tokens.refresh, keys.keys], [null, isEmpty]);
    });

    test('the phone names at most twenty accounts, the first ones first — and none, nor a key, where the lot leaves accounts without an identity out', () async {
      final many = [for (var i = 0; i < 30; i++) 'u$i'];
      await build().restoreByKey(holds: many);
      expect(body(sent.last)['holds'], many.sublist(0, 20));
      sent.clear();
      keys.notes.clear();
      final answer = await build(invisibleToo: false).restoreByKey(holds: many);
      expect([body(sent.last).containsKey('holds'), body(sent.last).containsKey('key'), answer.accountKey], [false, false, null]);
      expect(body(sent.last)['requestId'], matches(RegExp(r'^[0-9a-f-]{36}$')));
    });

    test('a phone that cannot keep that key does not enter', () async {
      routes['/api/auth/restore'] = (_) => http.Response(jsonEncode({...opened, 'kind': 'invisible'}), 200);
      final locked = LockedKeys();
      final api = ApiService.custom(client: MockClient((req) async => routes[req.url.path]!(req)), tokens: tokens, keys: locked, restoreKey: phone, restoreInvisible: true);
      final answer = await api.restoreByKey(holds: const ['u1']);
      locked.locked = true;
      await expectLater(api.adoptRestored(answer.data!, accountKey: answer.accountKey), throwsA(anything));
      expect([tokens.refresh, api.accessToken], [null, null]);
    });

    test('a request whose answer was lost is asked again under the same number, with the same key', () async {
      var down = true;
      routes['/api/auth/restore'] = (_) => down ? throw http.ClientException('lost') : http.Response(jsonEncode(opened), 200);
      final api = build();
      expect((await api.restoreByKey(holds: const [])).verdict, RestoreVerdict.later);
      final first = body(sent.last);
      down = false;
      final again = build(); // the app was started again
      expect((await again.restoreByKey(holds: const [])).verdict, RestoreVerdict.opened);
      expect([body(sent.last)['requestId'], body(sent.last)['key']], [first['requestId'], first['key']]);
    });

    test('a server that cannot answer now decides nothing', () async {
      for (final status in [429, 500, 503]) {
        routes['/api/auth/restore'] = (_) => http.Response('{"error":"later"}', status);
        expect((await build().restoreByKey(holds: const [])).verdict, RestoreVerdict.later, reason: '$status');
      }
      routes['/api/auth/restore/options'] = (_) => throw http.ClientException('no network');
      expect((await build().restoreByKey(holds: const [])).verdict, RestoreVerdict.later);
      expect(phone.held, 'key-1');
    });

    test('a key whose session was closed opens nothing and goes from the phone', () async {
      routes['/api/auth/restore'] = (_) => refusal(401, 'forgotten');
      final api = build();
      expect((await api.restoreByKey(holds: const [])).verdict, RestoreVerdict.none);
      expect([phone.held, keys.notes.containsKey('pending')], [null, false]);
      // Should the erasure have failed, the dead key is not presented again at every launch (final review, M7).
      expect(await api.mayRestore(), isFalse);
    });

    test('a key whose session was closed is NOT erased when the phone signed in meanwhile: the key it holds now is a new one', () async {
      final slow = Completer<void>();
      routes['/api/auth/restore'] = (_) async {
        await slow.future;
        return refusal(401, 'forgotten');
      };
      routes['/api/auth/login'] = (_) => http.Response(jsonEncode(opened), 200);
      final api = build();
      final asking = api.restoreByKey(holds: const []);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await api.login('moi@exemple.fr', 'x'); // signed in by hand while the answer was on its way
      phone.held = 'key-of-the-new-session';
      slow.complete();
      expect((await asking).verdict, RestoreVerdict.none);
      expect(phone.held, 'key-of-the-new-session', reason: 'final review, M2');
    });

    test('a key refused for another reason stays on the phone, and is asked again a day later: a setting of the server may be why', () async {
      for (final (status, code) in [(401, 'invalid'), (409, 'not_here'), (409, 'key_needed'), (400, 'bad_request'), (403, 'forbidden'), (404, 'off')]) {
        keys.notes.clear();
        routes['/api/auth/restore'] = (_) => refusal(status, code);
        final api = build();
        expect((await api.restoreByKey(holds: const [])).verdict, RestoreVerdict.refused, reason: code);
        expect([phone.held, keys.notes.containsKey('pending')], ['key-1', false], reason: code);
        expect(await api.mayRestore(), isFalse, reason: '$code: not at every launch');
      }
      now = now.add(const Duration(hours: 23));
      expect(await build().mayRestore(), isFalse);
      now = now.add(const Duration(hours: 2));
      expect(await build().mayRestore(), isTrue, reason: 'the server may have been put right since (final review, I5)');

      keys.notes.clear();
      routes['/api/auth/restore/options'] = (_) => refusal(404, 'off'); // the lot switched off on the server
      final off = build();
      expect((await off.restoreByKey(holds: const [])).verdict, RestoreVerdict.refused);
      expect(await off.mayRestore(), isFalse);
      now = now.add(const Duration(days: 1, minutes: 1));
      expect(await off.mayRestore(), isTrue, reason: 'switched back on, it reaches this phone the next day');
    });

    test('nothing is asked by the key while a sign-out is still to be told to the server', () async {
      keys.notes['close'] = jsonEncode(['r-left']);
      routes['/api/auth/logout'] = (_) => throw http.ClientException('no network');
      final api = build();
      expect(await api.mayRestore(), isFalse, reason: 'the server still holds the session the person left (final review, M3)');
      routes['/api/auth/logout'] = (_) => http.Response('{"ok":true}', 200);
      expect(await api.mayRestore(), isTrue);
      expect(paths().last, '/api/auth/logout');
    });


    test('a phone that fails to read its key is counted: three in a row, then the count starts again', () async {
      final api = build();
      phone.failures.addAll([null, const RestoreKeyFailure('GetCredentialInterruptedException')]); // the look passes, the reading fails
      expect((await api.restoreByKey(holds: const [])).verdict, RestoreVerdict.failed);
      expect(await api.restoreFailures(), 1);
      phone.failures.addAll([const RestoreKeyFailure('x'), const RestoreKeyFailure('x')]); // the look fails too: the server is asked all the same
      expect((await api.restoreByKey(holds: const [])).verdict, RestoreVerdict.failed);
      expect(await api.restoreFailures(), 2);
      expect((await api.restoreByKey(holds: const [])).verdict, RestoreVerdict.opened);
      expect(await api.restoreFailures(), 0);
    });

    test('three failed readings in a row, and the phone is left alone for a day', () async {
      final api = build();
      phone.failure = const RestoreKeyFailure('timeout');
      for (var i = 0; i < 2; i++) {
        expect((await api.restoreByKey(holds: const [])).verdict, RestoreVerdict.failed);
        expect(await api.mayRestore(), isTrue, reason: 'try ${i + 1}');
      }
      expect((await api.restoreByKey(holds: const [])).verdict, RestoreVerdict.refused, reason: 'the third: as a key that opens nothing for now');
      expect(await api.mayRestore(), isFalse);
      now = now.add(const Duration(days: 1, minutes: 1));
      expect(await api.mayRestore(), isTrue);
    });

    test('a session opened that the app does not enter is closed by its own token — now, or when the network returns', () async {
      final api = build();
      await api.closeSession('r9');
      expect([paths(), body(sent.single)], [['/api/auth/logout'], {'refreshToken': 'r9'}]);
      expect(keys.notes.containsKey('close'), isFalse);
      routes['/api/auth/logout'] = (_) => throw http.ClientException('no network');
      await api.closeSession('r10');
      expect(jsonDecode(keys.notes['close']!), ['r10']);
    });
  });

  // After the review of lot 6 (2026-12-07), what it set aside as « older than the lot »: a session
  // nobody entered must not stay open on the server, and an answer that arrives after a sign-out
  // must not bring the person back.
  group('a session opened and not entered, an answer that arrives after a sign-out', () {
    const opened = {'accessToken': 'a1', 'refreshToken': 'r1', 'userId': 'u1', 'kind': 'attached', 'methods': ['email'], 'created': false, 'passwordNotice': true};
    late FakeKeys keys;
    late FakeTokens tokens;
    late List<http.Request> sent;
    var online = true;

    ApiService build() => ApiService.custom(
          client: MockClient((req) async {
            sent.add(req);
            if (!online) throw http.ClientException('no network');
            if (req.url.path == '/api/auth/email/verify') return http.Response(jsonEncode(opened), 200);
            if (req.url.path == '/api/auth/logout') return http.Response('{"ok":true}', 200);
            return http.Response('{"error":"no route"}', 404);
          }),
          tokens: tokens, keys: keys,
        );
    Future<ApiService> pending() async {
      final api = build();
      await api.verifyEmailCode(email: 'moi@exemple.fr', code: '123456', requestId: 'r-1');
      sent.clear();
      return api;
    }

    /// Every session the phone keeps to close: the ones signed out, then the ones a code opened and nobody entered.
    List<String> left() => [
          for (final name in ['close', 'close_code']) ...[for (final t in jsonDecode(keys.notes[name] ?? '[]') as List) t as String],
        ];

    setUp(() {
      keys = FakeKeys();
      tokens = FakeTokens();
      sent = [];
      online = true;
    });

    test('a session a code opened is to be closed, until the app opens on it', () async {
      final api = await pending();
      expect(left(), ['r1'], reason: 'kept on the phone at once: the app may be killed on the next screen');
      await api.commitPending();
      expect([left(), tokens.refresh], [isEmpty, 'r1'], reason: 'entered: it is the phone\'s session now');
      await api.closeLeftSessions();
      expect(sent, isEmpty);
    });

    test('the app killed before it opened on that session: the next launch closes it on the server', () async {
      await pending();
      final relaunched = build(); // nothing in memory any more
      await relaunched.closeLeftSessions();
      expect([sent.single.url.path, jsonDecode(sent.single.body), sent.single.headers.containsKey('Authorization')], ['/api/auth/logout', {'refreshToken': 'r1'}, false]);
      expect(left(), isEmpty);
    });

    test('while the person is still deciding, the session held is not closed under them', () async {
      final api = await pending();
      await api.closeLeftSessions(); // the network came back, the app is on the notice of case 70
      expect([sent, left()], [isEmpty, ['r1']]);
      await api.commitPending();
      expect(tokens.refresh, 'r1');
    });

    test('the person leaves instead: the session is closed now — or, offline, when the network returns', () async {
      var api = await pending();
      await api.abandonPending();
      expect([sent.single.url.path, left(), api.accessToken], ['/api/auth/logout', isEmpty, null]);

      keys.notes.clear();
      api = await pending();
      online = false;
      await api.abandonPending();
      expect([left(), api.accessToken, tokens.refresh], [['r1'], null, null], reason: 'not told: kept to close later');
      online = true;
      sent.clear();
      await api.closeLeftSessions();
      expect([jsonDecode(sent.single.body), left()], [{'refreshToken': 'r1'}, isEmpty]);
    });

    test('a person who leaves after the access token ran out still closes the session: by its refresh token (review, I3)', () async {
      final api = ApiService.custom(
        client: MockClient((req) async {
          sent.add(req);
          if (req.url.path == '/api/auth/email/verify') return http.Response(jsonEncode(opened), 200);
          // Its access token lived 15 minutes: by that one alone, the server no longer knows it.
          if (req.url.path == '/api/auth/logout') {
            final body = req.body.isEmpty ? const {} : jsonDecode(req.body) as Map;
            return body['refreshToken'] == 'r1' ? http.Response('{"ok":true}', 200) : http.Response('{"error":"Invalid or expired token"}', 401);
          }
          return http.Response('{"error":"no route"}', 404);
        }),
        tokens: tokens, keys: keys,
      );
      await api.verifyEmailCode(email: 'moi@exemple.fr', code: '123456', requestId: 'r-1');
      sent.clear();
      await api.abandonPending();
      expect([sent.single.url.path, jsonDecode(sent.single.body), sent.single.headers.containsKey('Authorization')], ['/api/auth/logout', {'refreshToken': 'r1'}, false]);
      expect(left(), isEmpty);
    });

    test('a session an identity link opened and nobody entered is to be closed too (review, M4)', () async {
      final api = ApiService.custom(
        client: MockClient((req) async => req.url.path == '/api/auth/oauth/link' ? http.Response(jsonEncode(opened), 200) : http.Response('{"ok":true}', 200)),
        tokens: tokens, keys: keys,
      );
      await api.linkProvider(provider: 'apple', identityToken: 'id-token', code: '123456');
      expect(left(), ['r1']);
      await api.commitPending();
      expect(left(), isEmpty);
    });

    test('sessions a code opened never push out a sign-out the server was not told of (review, M6)', () async {
      keys.notes['close'] = jsonEncode(['s1', 's2', 's3', 's4', 's5']); // five sign-outs, offline
      final api = build();
      for (var i = 0; i < 6; i++) {
        await api.verifyEmailCode(email: 'moi@exemple.fr', code: '123456', requestId: 'r-$i');
      }
      expect(left().take(5), ['s1', 's2', 's3', 's4', 's5']);
    });

    test('a session whose note cannot be removed is not entered: never closed later under the phone that kept it (review, M5)', () async {
      final api = await pending();
      keys.failNotes = true;
      await expectLater(api.commitPending(), throwsA(isA<StateError>()));
      expect(tokens.refresh, isNull, reason: 'not kept on the phone');
      keys.failNotes = false;
      await api.commitPending(); // the person tries again
      expect([tokens.refresh, left()], ['r1', isEmpty]);
    });

    test('a renewal that answers after the sign-out does not bring the session back', () async {
      final slow = Completer<void>();
      final store = FakeTokens(refresh: 'r1')..userId = 'u1';
      final api = ApiService.custom(
        client: MockClient((req) async {
          if (req.url.path == '/api/auth/refresh') {
            await slow.future;
            return http.Response(jsonEncode({'accessToken': 'a2', 'refreshToken': 'r2', 'userId': 'u1', 'kind': 'attached'}), 200);
          }
          if (req.url.path == '/api/auth/logout') return http.Response('{"ok":true}', 200);
          return http.Response('{"error":"expired"}', 401);
        }),
        tokens: store, keys: FakeKeys(),
      );
      final reading = api.apiFetch('/api/pages').then<Object?>((r) => r, onError: (Object e) => e); // its token ran out: a renewal starts
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final out = api.logout();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      slow.complete(); // the renewal's answer arrives now
      await out;
      expect(await reading, isA<ApiUnreachable>(), reason: 'the request it was for is not sent again');
      expect([store.refresh, store.userId, api.accessToken], [null, null, null], reason: 'signed out stays signed out');
    });

    test('a sign-out that starts while the renewal reads its token still wins (review, M1)', () async {
      final slow = Completer<void>();
      final store = FakeTokens(refresh: 'r1')..userId = 'u1';
      final api = ApiService.custom(
        client: MockClient((req) async {
          if (req.url.path == '/api/auth/refresh') return http.Response(jsonEncode({'accessToken': 'a2', 'refreshToken': 'r2', 'userId': 'u1', 'kind': 'attached'}), 200);
          if (req.url.path == '/api/auth/logout') return http.Response('{"ok":true}', 200);
          return http.Response('{"error":"expired"}', 401);
        }),
        tokens: store, keys: keys,
      );
      store.readGate = slow; // the keychain is slow to give the token
      final reading = api.apiFetch('/api/pages').then<Object?>((r) => r, onError: (Object e) => e);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final out = api.logout();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      slow.complete();
      await out;
      await reading;
      expect([store.refresh, api.accessToken], [null, null]);
    });

    test('a sign-out that starts while the account is being made from its key still wins (review, M1)', () async {
      final slow = Completer<void>();
      final store = FakeTokens()..userId = 'u1';
      keys.keys['u1'] = 'k'; // an account the server has not made yet: the sign-out tells it nothing
      final api = ApiService.custom(
        client: MockClient((req) async {
          if (req.url.path == '/api/auth/key' || req.url.path == '/api/auth/invisible') return http.Response(jsonEncode({'accessToken': 'a2', 'refreshToken': 'r2', 'userId': 'u1', 'kind': 'invisible'}), 200);
          if (req.url.path == '/api/auth/logout') return http.Response('{"ok":true}', 200);
          return http.Response('{"error":"expired"}', 401);
        }),
        tokens: store, keys: keys,
      );
      keys
        ..readGate = slow
        ..gateSkips = 1; // the read that asks whether the server has the account passes; the opening's own waits
      final reading = api.apiFetch('/api/pages').then<Object?>((r) => r, onError: (Object e) => e);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final out = api.logout();
      await Future<void>.delayed(const Duration(milliseconds: 50)); // the sign-out is done while the keychain still answers
      slow.complete();
      await out;
      await reading;
      expect([store.refresh, api.accessToken], [null, null]);
    });

    test('the session a late renewal or key opening made is closed on the server, not left open (review, M2)', () async {
      final slow = Completer<void>();
      final store = FakeTokens()..userId = 'u1';
      keys
        ..keys['u1'] = 'k'
        ..created.add('u1');
      final closed = <Object?>[];
      final api = ApiService.custom(
        client: MockClient((req) async {
          if (req.url.path == '/api/auth/key') {
            await slow.future;
            return http.Response(jsonEncode({'accessToken': 'a2', 'refreshToken': 'r2', 'userId': 'u1', 'kind': 'invisible'}), 200);
          }
          if (req.url.path == '/api/auth/logout') {
            closed.add(req.body.isEmpty ? null : jsonDecode(req.body));
            return http.Response('{"ok":true}', 200);
          }
          return http.Response('{"error":"expired"}', 401);
        }),
        tokens: store, keys: keys,
      );
      final reading = api.apiFetch('/api/pages').then<Object?>((r) => r, onError: (Object e) => e);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final out = api.logout();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      slow.complete();
      await out;
      await reading;
      await api.closeLeftSessions();
      expect(closed, contains(equals({'refreshToken': 'r2'})), reason: 'the session the key opened after the sign-out is closed on the server');
      expect([store.refresh, left()], [null, isEmpty]);
    });

    test('a refusal that arrives after a sign-out and a new sign-in does not end the new session (review, M3)', () async {
      final slow = Completer<void>();
      final store = FakeTokens(refresh: 'r1')..userId = 'u1';
      final api = ApiService.custom(
        client: MockClient((req) async {
          if (req.url.path == '/api/auth/refresh') {
            await slow.future;
            return http.Response('{"error":"Invalid or expired refresh token","code":"session_revoked"}', 401);
          }
          if (req.url.path == '/api/auth/logout') return http.Response('{"ok":true}', 200);
          if (req.url.path == '/api/auth/email/verify') return http.Response(jsonEncode({...opened, 'userId': 'u2', 'accessToken': 'b1', 'refreshToken': 'q1'}), 200);
          return http.Response('{"error":"expired"}', 401);
        }),
        tokens: store, keys: keys,
      );
      final reading = api.apiFetch('/api/pages').then<Object?>((r) => r, onError: (Object e) => e); // A's renewal on its way
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await api.logout();
      await api.verifyEmailCode(email: 'autre@exemple.fr', code: '123456', requestId: 'r-b');
      await api.commitPending(); // signed in to B
      slow.complete(); // A's refusal arrives now
      await reading;
      expect([store.refresh, store.userId, api.accessToken], ['q1', 'u2', 'b1'], reason: 'B stays signed in');
    });

    test('an account key that reopens the session after the sign-out began does not either', () async {
      final slow = Completer<void>();
      final store = FakeTokens()..userId = 'u1';
      final held = FakeKeys()
        ..keys['u1'] = 'k'
        ..created.add('u1');
      final api = ApiService.custom(
        client: MockClient((req) async {
          if (req.url.path == '/api/auth/key') {
            await slow.future;
            return http.Response(jsonEncode({'accessToken': 'a2', 'refreshToken': 'r2', 'userId': 'u1', 'kind': 'invisible'}), 200);
          }
          if (req.url.path == '/api/auth/logout') return http.Response('{"ok":true}', 200);
          return http.Response('{"error":"expired"}', 401);
        }),
        tokens: store, keys: held,
      );
      final reading = api.apiFetch('/api/pages').then<Object?>((r) => r, onError: (Object e) => e);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final out = api.logout();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      slow.complete();
      await out;
      await reading;
      expect([store.refresh, api.accessToken], [null, null]);
    });
  });

  group('the e-mail by code (chantier 9, lot 2)', () {
    tearDown(() => ApiService.acceptLanguage = null);

    test('every request says the app\'s language, so that e-mails come in it', () async {
      ApiService.acceptLanguage = 'fr';
      final seen = <String?>[];
      final api = ApiService.custom(
        client: MockClient((req) async {
          seen.add(req.headers['Accept-Language']);
          return http.Response('{"ok":true}', 200);
        }),
        tokens: FakeTokens(),
      );
      await api.requestEmailCode('moi@exemple.fr');
      await api.apiFetch('/api/pages');
      expect(seen, ['fr', 'fr']);
    });

    test('a refusal carries its code and its fields; the app never shows the server\'s text', () async {
      final api = ApiService.custom(
        client: MockClient((req) async => http.Response('{"error":"Too many codes requested","code":"too_many_codes","retryAfter":900}', 429)),
        tokens: FakeTokens(),
      );
      await expectLater(
        api.requestEmailCode('moi@exemple.fr'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', 'too_many_codes').having((e) => e.data['retryAfter'], 'retryAfter', 900)),
      );
    });

    test('a code that opens an account holds its session, kept on the phone only when the app opens (review, M8)', () async {
      final tokens = FakeTokens();
      final api = ApiService.custom(
        client: MockClient((req) async {
          expect(jsonDecode(req.body), {'email': 'moi@exemple.fr', 'code': '123456', 'requestId': 'r-1'});
          return http.Response(jsonEncode({'accessToken': 'a1', 'refreshToken': 'r1', 'userId': 'u1', 'created': true, 'passwordNotice': false}), 201);
        }),
        tokens: tokens,
      );
      final data = await api.verifyEmailCode(email: 'moi@exemple.fr', code: '123456', requestId: 'r-1');
      expect([data['created'], data['passwordNotice']], [true, false]);
      expect([tokens.refresh, tokens.userId, api.accessToken], [null, null, 'a1'], reason: 'held in memory meanwhile');
      await api.commitPending();
      expect([tokens.refresh, tokens.userId, api.accessToken], ['r1', 'u1', 'a1']);
    });
  });

}

/// A keychain that cannot be read or written (the phone is locked).
class LockedKeys extends FakeKeys {
  bool locked = false;
  @override
  Future<String?> invisibleKey(String userId) async => locked ? throw const KeychainUnavailable() : super.invisibleKey(userId);
  @override
  Future<void> forgetAccount(String userId) async => locked ? throw const KeychainUnavailable() : super.forgetAccount(userId);
  @override
  Future<bool> deletionAsked(String userId) async => locked ? throw const KeychainUnavailable() : super.deletionAsked(userId);
}

class FakeKeys implements KeyStore {
  final keys = <String, String>{};
  final synced = <String, String>{};
  final created = <String>{};
  @override
  Future<List<KeyEntry>> keysOnPhone() async => [
        for (final id in {...keys.keys, ...synced.keys})
          KeyEntry(userId: id, key: keys[id] ?? synced[id]!, device: keys.containsKey(id), synced: synced.containsKey(id)),
      ];
  @override
  Future<void> writeSynced(String userId, String key) async => synced[userId] = key;
  @override
  Future<void> dropSynced(String userId) async => synced.remove(userId);
  /// When set, a read of a key waits for it (a slow keychain): the next
  /// one, or the one after [gateSkips] more.
  Completer<void>? readGate;
  int gateSkips = 0;
  @override
  Future<String?> invisibleKey(String userId) async {
    if (gateSkips > 0 && readGate != null) {
      gateSkips--;
      return keys[userId];
    }
    final gate = readGate;
    readGate = null;
    final read = keys[userId]; // what the keychain held when the read began
    if (gate != null) await gate.future;
    return read;
  }

  @override
  Future<void> setInvisibleKey(String userId, String key) async => keys[userId] = key;
  final asked = <String>{};
  @override
  Future<void> forgetAccount(String userId) async {
    keys.remove(userId);
    synced.remove(userId);
    created.remove(userId);
    asked.remove(userId);
  }

  @override
  Future<bool> invisibleCreated(String userId) async => created.contains(userId);
  @override
  Future<void> markInvisibleCreated(String userId) async => created.add(userId);
  @override
  Future<bool> deletionAsked(String userId) async => asked.contains(userId);
  @override
  Future<void> markDeletionAsked(String userId) async => asked.add(userId);

  final notes = <String, String>{};
  /// A keychain that refuses to write.
  bool failNotes = false;
  @override
  Future<String?> restoreNote(String name) async => notes[name];
  @override
  Future<void> setRestoreNote(String name, String? value) async {
    if (failNotes) throw StateError('keychain locked');
    value == null ? notes.remove(name) : notes[name] = value;
  }
}
