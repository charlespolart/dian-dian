import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'package:dian_dian/services/ad_consent.dart';

import 'ad_consent_fakes.dart';

void main() {
  late FakeConsentDevice device;
  late int started;
  AdConsent consent({bool resetFirst = false}) => AdConsent.custom(
        device: device,
        startAds: () async => started++,
        onTopEvery: const Duration(milliseconds: 1),
        resetFirst: resetFirst,
      );
  bool? onTop() => true;

  setUp(() {
    device = FakeConsentDevice();
    started = 0;
  });

  group('the consent sequence (chantier 11)', () {
    test('the form comes before the ads, and only when Google requires it', () async {
      device.required = true;
      expect(await consent().ready(isOnTop: onTop), isTrue);
      final at = device.calls.indexOf;
      expect(at('update') < at('showForm') && at('showForm') < at('canRequestAds'), isTrue, reason: device.calls.join(', '));
      expect(started, 1);

      device = FakeConsentDevice();
      started = 0;
      expect(await consent().ready(isOnTop: onTop), isTrue);
      expect([device.count('showForm'), started], [0, 1], reason: 'not required: no form, the ads start');
    });

    test('a refusal still lets the ads load', () async {
      device
        ..required = true
        ..canRequest = true; // Google serves limited ads after a refusal
      expect(await consent().ready(isOnTop: onTop), isTrue);
      expect(started, 1);
    });

    test('offline at the first launch: no banner, no SDK, nothing thrown', () async {
      device
        ..updateFails = true
        ..canRequest = false;
      expect(await consent().ready(isOnTop: onTop), isFalse);
      expect([device.count('showForm'), started], [0, 0]);
    });

    test('offline later: the choice kept on the phone holds', () async {
      device
        ..updateFails = true
        ..canRequest = true;
      expect(await consent().ready(isOnTop: onTop), isTrue);
      expect(started, 1);
    });

    test('a form that cannot load shows no ads this launch', () async {
      device
        ..required = true
        ..formFails = true
        ..canRequest = false;
      final c = consent();
      expect(await c.ready(isOnTop: onTop), isFalse);
      expect(await c.ready(isOnTop: onTop), isFalse, reason: 'not asked again this launch');
      expect([device.count('showForm'), started], [1, 0]);
    });

    test('the form waits until nothing covers the screen', () async {
      device.required = true;
      var looked = 0;
      var lookedAtForm = -1;
      final c = consent();
      final done = c.ready(isOnTop: () {
        looked++;
        if (device.count('showForm') > 0 && lookedAtForm < 0) lookedAtForm = looked - 1;
        return looked >= 3;
      });
      expect(await done, isTrue);
      expect([device.count('showForm'), lookedAtForm], [1, 3], reason: 'shown after the third look, not before');
    });

    test('a banner gone before the form gives up alone; the form comes at the next ready, still one request', () async {
      device.required = true;
      final c = consent();
      expect(await c.ready(isOnTop: () => null), isFalse);
      expect(device.count('showForm'), 0);
      expect(await c.ready(isOnTop: onTop), isTrue);
      expect([device.count('update'), device.count('showForm'), started], [1, 1, 1]);
    });

    test('no form required: a caller gone (or Premium) while Google answered starts nothing (review m1)', () async {
      expect(await consent().ready(isOnTop: () => null), isFalse);
      expect(started, 0);
    });

    test('two banners at once (the list, then a tracker): one form, the one gone does not strand the other', () async {
      device.required = true;
      final c = consent();
      var listGone = false;
      final list = c.ready(isOnTop: () => listGone ? null : false); // covered, then gone
      final tracker = c.ready(isOnTop: onTop);
      listGone = true;
      expect(await tracker, isTrue);
      expect(await list, isFalse, reason: 'the banner gone gives up');
      expect(await c.ready(isOnTop: onTop), isTrue);
      expect([device.count('update'), device.count('showForm'), started], [1, 1, 1]);
    });

    test('the row follows Google after the launch request', () async {
      device.choices = true;
      final c = consent();
      expect(c.choicesRequired.value, isFalse);
      await c.ready(isOnTop: onTop);
      expect(c.choicesRequired.value, isTrue);
    });

    test('and after the form, where Google decides it (review m7)', () async {
      device
        ..required = true
        ..choices = false
        ..choicesAfterForm = true;
      final c = consent();
      await c.ready(isOnTop: onTop);
      expect(c.choicesRequired.value, isTrue);
    });

    test('the settings ask Google without any form, and only once the launch request failed', () async {
      device
        ..required = true
        ..choices = true;
      final c = consent();
      await c.checkChoices();
      expect([c.choicesRequired.value, device.count('showForm'), started], [true, 0, 0]);
      await c.checkChoices();
      expect(device.count('update'), 1, reason: 'the launch request is shared');

      device = FakeConsentDevice()..updateFails = true;
      final offline = consent();
      await offline.checkChoices();
      device.updateFails = false;
      await offline.checkChoices();
      expect(device.count('update'), 2, reason: 'a request that failed is asked again');
    });

    test('the choices form that cannot open says so', () async {
      final c = consent();
      expect(await c.openChoices(), isTrue);
      device.choicesFail = true;
      expect(await c.openChoices(), isFalse);
    });

    test('a debug build may start from a phone that never chose (device tests)', () async {
      await consent(resetFirst: true).ready(isOnTop: onTop);
      expect(device.calls.take(2), ['reset', 'update']);
    });
  });

  group('playing Europe in a debug build only', () {
    test('a geography and a test device give debug settings; nothing else does', () {
      final eea = consentDebugSettings(geography: 'eea', testDevice: 'ABC', debug: true)!;
      expect([eea.debugGeography, eea.testIdentifiers], [DebugGeography.debugGeographyEea, ['ABC']]);
      expect(consentDebugSettings(geography: 'other', testDevice: '', debug: true)!.debugGeography, DebugGeography.debugGeographyOther);
      expect(consentDebugSettings(geography: '', testDevice: 'ABC', debug: true), isNull);
      expect(consentDebugSettings(geography: 'eea', testDevice: 'ABC', debug: false), isNull, reason: 'never in a release build');
    });
  });
}
