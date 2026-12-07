import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/services/ad_consent.dart';

/// Google's UMP as its channel answers (`google_mobile_ads` 9.1.0, Android's
/// values): what `GoogleConsent` makes of each answer (final review, m8).
const umpChannel = 'plugins.flutter.io/google_mobile_ads/ump';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const codec = StandardMethodCodec();
  /// method → its answer: a value, a [PlatformException] (an error), or `never`.
  late Map<String, Object?> answers;
  const never = Object();

  setUp(() {
    answers = {};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(umpChannel, (message) async {
      final method = const StandardMessageCodec().readValue(ReadBuffer(message!)) as String;
      final answer = answers[method];
      if (identical(answer, never)) return Completer<ByteData?>().future;
      if (answer is PlatformException) return codec.encodeErrorEnvelope(code: answer.code, message: answer.message);
      return codec.encodeSuccessEnvelope(answer);
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(umpChannel, null));

  final offline = PlatformException(code: '2', message: 'offline');

  test('the request answered: done; refused: ConsentUnavailable', () async {
    await GoogleConsent().update();
    answers['ConsentInformation#requestConsentInfoUpdate'] = offline;
    await expectLater(GoogleConsent().update(), throwsA(isA<ConsentUnavailable>()));
  });

  testWidgets('a request never answered gives up after 15 seconds', (tester) async {
    answers['ConsentInformation#requestConsentInfoUpdate'] = never;
    Object? failed;
    unawaited(GoogleConsent().update().catchError((Object e) => failed = e));
    await tester.pump(const Duration(seconds: 14));
    expect(failed, isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(failed, isA<ConsentUnavailable>());
  });

  test('a choice is required only when Google says so', () async {
    // Android's values (the tests run as Android): 2 required, 1 not required, 3 obtained.
    answers['ConsentInformation#getConsentStatus'] = 2;
    expect(await GoogleConsent().formRequired(), isTrue);
    answers['ConsentInformation#getConsentStatus'] = 3;
    expect(await GoogleConsent().formRequired(), isFalse);
    answers['ConsentInformation#getConsentStatus'] = 1;
    expect(await GoogleConsent().formRequired(), isFalse);
  });

  test('ads allowed and the settings row, as Google says', () async {
    answers['ConsentInformation#canRequestAds'] = true;
    expect(await GoogleConsent().canRequestAds(), isTrue);
    answers['ConsentInformation#getPrivacyOptionsRequirementStatus'] = 1; // required
    expect(await GoogleConsent().choicesRequired(), isTrue);
    answers['ConsentInformation#getPrivacyOptionsRequirementStatus'] = 0; // not required
    expect(await GoogleConsent().choicesRequired(), isFalse);
  });

  test('a form closed: done; a form that could not load or open: ConsentUnavailable, never thrown by the plugin', () async {
    await GoogleConsent().showFormIfRequired();
    await GoogleConsent().showChoices();
    answers['UserMessagingPlatform#loadAndShowConsentFormIfRequired'] = offline;
    answers['UserMessagingPlatform#showPrivacyOptionsForm'] = offline;
    await expectLater(GoogleConsent().showFormIfRequired(), throwsA(isA<ConsentUnavailable>()));
    await expectLater(GoogleConsent().showChoices(), throwsA(isA<ConsentUnavailable>()));
  });
}
