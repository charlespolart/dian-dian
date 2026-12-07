import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/services/restore_key.dart';

/// The Android restore key's native channel (chantier 9, lot 6, case 89):
/// what the phone answers, as the app reads it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.mydiandian/restore_key');
  const device = ChannelRestoreKey();
  final calls = <MethodCall>[];
  Object? Function(MethodCall call)? answer;

  setUp(() {
    calls.clear();
    answer = null;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer?.call(call);
    });
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test('a key made: the answer to send to the server, and whether it could go to the backup', () async {
    answer = (_) => {'response': '{"id":"abc"}', 'cloud': false};
    final made = await device.create('{"challenge":"c"}');
    expect([made.response, made.cloud], ['{"id":"abc"}', false]);
    expect([calls.single.method, calls.single.arguments], ['create', {'requestJson': '{"challenge":"c"}'}]);
  });

  test('a key read: its signed answer; no key on the phone is null, not a failure', () async {
    answer = (_) => '{"id":"abc","response":{}}';
    expect(await device.get('{"challenge":"c"}'), '{"id":"abc","response":{}}');
    expect([calls.single.method, calls.single.arguments], ['get', {'requestJson': '{"challenge":"c"}'}]);
    answer = (_) => null;
    expect(await device.get('{"challenge":"c"}'), isNull);
  });

  test('the key is erased by its own call', () async {
    await device.clear();
    expect(calls.single.method, 'clear');
  });

  test('a phone that cannot hold a key says so: a frank answer, not a failure of the moment', () async {
    answer = (_) => throw PlatformException(code: 'unsupported', message: 'GetCredentialProviderConfigurationException');
    await expectLater(device.get('{}'), throwsA(isA<RestoreKeyUnavailable>()));
    await expectLater(device.create('{}'), throwsA(isA<RestoreKeyUnavailable>()));
  });

  test('an app built without the channel cannot either', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    await expectLater(device.get('{}'), throwsA(isA<RestoreKeyUnavailable>()));
    await expectLater(device.create('{}'), throwsA(isA<RestoreKeyUnavailable>()));
    await device.clear(); // nothing to erase, nothing thrown
  });

  test('any other failure is one of the moment, and says nothing of the request', () async {
    const request = '{"challenge":"a-secret-challenge"}';
    answer = (_) => throw PlatformException(code: 'failed', message: 'GetCredentialInterruptedException');
    await expectLater(device.get(request), throwsA(isA<RestoreKeyFailure>().having((e) => e.toString(), 'text', 'RestoreKeyFailure(GetCredentialInterruptedException)')));
    // Whatever the phone writes in its message, only a class name is kept.
    answer = (_) => throw PlatformException(code: 'failed', message: 'bad request: $request', details: request);
    for (final call in [() => device.get(request), () => device.create(request)]) {
      await expectLater(call(), throwsA(isA<RestoreKeyFailure>().having((e) => e.toString(), 'text', allOf(isNot(contains('a-secret-challenge')), 'RestoreKeyFailure(failed)'))));
    }
    answer = (_) => 42; // not what a key is
    await expectLater(device.get(request), throwsA(isA<RestoreKeyFailure>()));
    await expectLater(device.create(request), throwsA(isA<RestoreKeyFailure>()));
  });

  // Final review, I4: nothing native has run yet. A call that never comes back must not hold the
  // app: it is a failure of the moment, after a bound.
  test('a phone that never answers is a failure of the moment, not a wait without end', () async {
    const impatient = ChannelRestoreKey(within: Duration(milliseconds: 30));
    final never = Completer<Object?>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) {
      calls.add(call);
      return never.future;
    });
    await expectLater(impatient.get('{}'), throwsA(isA<RestoreKeyFailure>().having((e) => e.what, 'what', 'timeout')));
    await expectLater(impatient.create('{}'), throwsA(isA<RestoreKeyFailure>().having((e) => e.what, 'what', 'timeout')));
    await impatient.clear(); // returns all the same
    expect(calls.map((c) => c.method), ['get', 'create', 'clear']);
  });

  test('an erasure that fails is not thrown: the server has forgotten the key anyway', () async {
    answer = (_) => throw PlatformException(code: 'failed', message: 'ClearCredentialUnknownException');
    await device.clear();
    expect(calls.single.method, 'clear');
  });

  test('anywhere but on an Android, nothing is asked of the phone', () async {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS]) {
      debugDefaultTargetPlatformOverride = platform;
      expect(device.supported, isFalse);
      await expectLater(device.get('{}'), throwsA(isA<RestoreKeyUnavailable>()));
      await expectLater(device.create('{}'), throwsA(isA<RestoreKeyUnavailable>()));
      await device.clear();
    }
    expect(calls, isEmpty);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(device.supported, isTrue);
  });
}
