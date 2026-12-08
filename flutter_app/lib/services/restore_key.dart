import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The Android restore key (chantier 9, lot 6, case 89). Google Play
/// services make a key pair on the phone and carry it to the person's next
/// Android — by a direct transfer, or in the Android backup, end-to-end
/// encrypted — so that the app opens there already in the person's account.
/// The server keeps the public half for the session of the phone that made
/// it: that session closed, the key opens nothing.
abstract final class RestoreKey {
  /// The fallback of the spec (decision 15) in one constant: false, the app
  /// neither makes nor reads a restore key, and nothing else depends on it.
  static const enabled = true;

  /// Whether an account WITHOUT an identity gets a restore key too: a
  /// change of Android then goes on in the same account (case 84) instead
  /// of making a provisional one of the phone's copy (case 85). On since
  /// 2026-12-08 (Charles: « fais selon tes recommandations, et pas de on
  /// fera plus tard »); the server decides per account all the same — with
  /// `RESTORE_KEYS_INVISIBLE=off` it says nothing to such an account, which
  /// then makes no key, and refuses to open one by a key.
  static const forInvisible = true;

  /// The name the keys are made under — the server's (`RESTORE_KEY_RP_ID`).
  /// Only used here to ask the phone, without the network, whether it holds
  /// a key at all; every answer the server reads is made with its own.
  static const rpId = 'diandian.overridedev.com';
}

/// This phone cannot hold a restore key (Android before 9, Google Play
/// services absent or too old, an app built without the channel): a frank
/// answer, not a failure of the moment.
class RestoreKeyUnavailable implements Exception {
  const RestoreKeyUnavailable();
  @override
  String toString() => 'RestoreKeyUnavailable';
}

/// The phone failed this time. [what] is the name of the failure's class,
/// or its code — never anything of the request, which carries a challenge.
class RestoreKeyFailure implements Exception {
  final String what;
  const RestoreKeyFailure(this.what);
  @override
  String toString() => 'RestoreKeyFailure($what)';
}

/// What the app asks of the phone about its restore key. The seam of the
/// tests: nothing native runs outside an Android.
abstract class RestoreKeyDevice {
  /// Whether this phone may hold a restore key at all.
  bool get supported;

  /// Makes a key (it replaces the one the phone held) and returns what the
  /// server keeps of it. [cloud] false: the phone has no backup or no screen
  /// lock — the key follows a direct transfer only.
  Future<({String response, bool cloud})> create(String requestJson);

  /// The challenge of [requestJson] signed by the key the phone holds, or
  /// null when it holds none. Reading does not use the key up.
  Future<String?> get(String requestJson);

  /// Erases the key from the phone. Never thrown: the server forgot the key
  /// with its session, whatever the phone does.
  Future<void> clear();
}

/// No restore key at all: a test, the end-to-end harness.
class NoRestoreKey implements RestoreKeyDevice {
  const NoRestoreKey();
  @override
  bool get supported => false;
  @override
  Future<({String response, bool cloud})> create(String requestJson) async => throw const RestoreKeyUnavailable();
  @override
  Future<String?> get(String requestJson) async => throw const RestoreKeyUnavailable();
  @override
  Future<void> clear() async {}
}

/// The phone itself: Credential Manager, through the channel of
/// `android/app/src/main/kotlin/app/mydiandian/RestoreKeyChannel.kt`.
class ChannelRestoreKey implements RestoreKeyDevice {
  const ChannelRestoreKey({this.within = const Duration(seconds: 10)});

  /// How long a call to the phone may take. None of this has run on a real
  /// Android yet: a call that never comes back is a failure of the moment,
  /// never a sign-out or a launch left waiting (final review of lot 6, I4).
  final Duration within;

  static const _channel = MethodChannel('app.mydiandian/restore_key');
  static final _className = RegExp(r'^[A-Za-z0-9_$.]{1,80}$');

  @override
  bool get supported => RestoreKey.enabled && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<T> _ask<T>(String method, String requestJson, T Function(Object? answer) read) async {
    if (!supported) throw const RestoreKeyUnavailable();
    final Object? answer;
    try {
      answer = await _channel.invokeMethod<Object?>(method, {'requestJson': requestJson}).timeout(within);
    } on TimeoutException {
      throw const RestoreKeyFailure('timeout');
    } on MissingPluginException {
      throw const RestoreKeyUnavailable();
    } on PlatformException catch (e) {
      if (e.code == 'unsupported') throw const RestoreKeyUnavailable();
      final message = e.message;
      throw RestoreKeyFailure(message != null && _className.hasMatch(message) ? message : e.code);
    }
    return read(answer);
  }

  @override
  Future<({String response, bool cloud})> create(String requestJson) => _ask('create', requestJson, (answer) {
        if (answer is Map && answer['response'] is String) return (response: answer['response'] as String, cloud: answer['cloud'] != false);
        throw const RestoreKeyFailure('answer');
      });

  @override
  Future<String?> get(String requestJson) => _ask('get', requestJson, (answer) {
        if (answer == null || answer is String) return answer as String?;
        throw const RestoreKeyFailure('answer');
      });

  @override
  Future<void> clear() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('clear').timeout(within);
    } catch (e) {
      debugPrint('Restore key not erased from the phone: ${e.runtimeType}');
    }
  }
}
