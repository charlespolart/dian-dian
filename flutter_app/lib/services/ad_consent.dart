import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_service.dart';

/// Google could not answer, or its form could not load or open (no network,
/// Google unavailable).
class ConsentUnavailable implements Exception {
  const ConsentUnavailable(this.why);
  final String why;
  @override
  String toString() => 'ConsentUnavailable($why)';
}

/// What the phone's consent SDK (Google's UMP) does — Google's for real
/// ([GoogleConsent]), a fake in the tests.
abstract class ConsentDevice {
  /// Forgets the choice made on this phone (debug builds, device tests).
  Future<void> reset();

  /// Asks Google for the state of the choice on this phone. Throws
  /// [ConsentUnavailable] when it cannot.
  Future<void> update();

  /// Whether a choice is required and not made yet: the form will show.
  Future<bool> formRequired();

  /// Shows the form when a choice is required; completes when it is closed.
  /// Throws [ConsentUnavailable] when it cannot load.
  Future<void> showFormIfRequired();

  /// Whether ads may be asked for: a choice made, or none required (or the
  /// last one kept on the phone, when Google could not be asked).
  Future<bool> canRequestAds();

  /// Whether a way to come back on the choice must be offered (the settings row).
  Future<bool> choicesRequired();

  /// Google's form of the choices. Throws [ConsentUnavailable] when it cannot open.
  Future<void> showChoices();
}

/// Google's UMP, as `google_mobile_ads` carries it.
class GoogleConsent implements ConsentDevice {
  GoogleConsent({this.debug});

  /// Europe played by a debug build ([consentDebugSettings]); null otherwise.
  final ConsentDebugSettings? debug;

  @override
  Future<void> reset() => ConsentInformation.instance.reset();

  @override
  Future<void> update() {
    final answered = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(consentDebugSettings: debug),
      () {
        if (!answered.isCompleted) answered.complete();
      },
      (error) {
        if (!answered.isCompleted) answered.completeError(ConsentUnavailable(error.message));
      },
    );
    // The plugin calls neither listener on an error other than a platform
    // one: never wait for ever.
    return answered.future.timeout(const Duration(seconds: 15), onTimeout: () => throw const ConsentUnavailable('no answer'));
  }

  @override
  Future<bool> formRequired() async => await ConsentInformation.instance.getConsentStatus() == ConsentStatus.required;

  @override
  Future<void> showFormIfRequired() => _closed(ConsentForm.loadAndShowConsentFormIfRequired);

  @override
  Future<bool> canRequestAds() => ConsentInformation.instance.canRequestAds();

  @override
  Future<bool> choicesRequired() async =>
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() == PrivacyOptionsRequirementStatus.required;

  @override
  Future<void> showChoices() => _closed(ConsentForm.showPrivacyOptionsForm);

  /// A form shown: its error never throws, it comes to the listener.
  static Future<void> _closed(Future<void> Function(OnConsentFormDismissedListener) show) async {
    final closed = Completer<FormError?>();
    await show((error) {
      if (!closed.isCompleted) closed.complete(error);
    });
    final error = await closed.future;
    if (error != null) throw ConsentUnavailable(error.message);
  }
}

/// Europe played by a debug build, for the device tests: compiled with
/// `--dart-define=AD_CONSENT_GEOGRAPHY=eea` (or `other`) and the test
/// device id the SDK writes in the logs (`AD_CONSENT_TEST_DEVICE`). Never in
/// a release build.
ConsentDebugSettings? consentDebugSettings({
  String geography = const String.fromEnvironment('AD_CONSENT_GEOGRAPHY'),
  String testDevice = const String.fromEnvironment('AD_CONSENT_TEST_DEVICE'),
  bool debug = kDebugMode,
}) {
  if (!debug) return null;
  final where = switch (geography) {
    'eea' => DebugGeography.debugGeographyEea,
    'other' => DebugGeography.debugGeographyOther,
    _ => null,
  };
  if (where == null) return null;
  return ConsentDebugSettings(debugGeography: where, testIdentifiers: testDevice.isEmpty ? null : [testDevice]);
}

/// The consent to ads (chantier 11). Where Google requires it — the
/// European Economic Area, the United Kingdom, Switzerland: Google decides —
/// its form shows before the first banner, then only the ads SDK starts.
/// Once per launch; Google decides when to ask again. Never for a Premium
/// account: the callers ask only for a free account whose state is known.
class AdConsent {
  AdConsent.custom({
    required ConsentDevice device,
    required Future<void> Function() startAds,
    Duration onTopEvery = const Duration(milliseconds: 500),
    bool resetFirst = false,
  })  : _device = device,
        _startAds = startAds,
        _onTopEvery = onTopEvery,
        _resetFirst = resetFirst;

  /// Google's, starting `MobileAds` ([AdService.init]). Replaced in tests.
  static AdConsent instance = AdConsent.custom(
    device: GoogleConsent(debug: consentDebugSettings()),
    startAds: () => AdService().init(),
    resetFirst: kDebugMode && const bool.fromEnvironment('AD_CONSENT_RESET'),
  );

  factory AdConsent() => instance;

  final ConsentDevice _device;
  final Future<void> Function() _startAds;
  final Duration _onTopEvery;
  bool _resetFirst;

  /// Whether the settings offer « Choix publicitaires »: as Google said at
  /// its last answer.
  final ValueNotifier<bool> choicesRequired = ValueNotifier(false);

  /// The launch's request to Google: true when it answered. Shared by the
  /// banners and the settings.
  Future<bool>? _asked;
  /// The form, shown once a launch: true when it closed without error.
  Future<bool>? _form;
  /// The ads SDK, started once: true when it started.
  Future<bool>? _started;

  Future<bool> _askGoogle() => _asked ??= () async {
        try {
          if (_resetFirst) {
            _resetFirst = false;
            await _device.reset();
          }
          await _device.update();
          await _readChoices();
          return true;
        } catch (e) {
          debugPrint('Consent not asked now: $e');
          return false;
        }
      }();

  Future<void> _readChoices() async {
    try {
      choicesRequired.value = await _device.choicesRequired();
    } catch (e) {
      debugPrint('Consent choices not read: $e');
    }
  }

  /// Before a banner's first ad: true when ads may load. Asks Google once a
  /// launch; shows the form when a choice is required, as soon as [isOnTop]
  /// says nothing covers the banner's screen (false: wait; null: the banner
  /// is gone, or no longer to show — this caller gives up, the others go on);
  /// then starts the ads SDK when Google allows.
  Future<bool> ready({required bool? Function() isOnTop}) async {
    try {
      final answered = await _askGoogle();
      if (answered && _form == null && await _device.formRequired()) {
        while (_form == null) {
          final top = isOnTop();
          if (top == null) return false;
          if (top) {
            _form = _showForm();
            break;
          }
          await Future<void>.delayed(_onTopEvery);
        }
      }
      if (_form != null && !await _form!) return false;
      // The caller looked at last before a form; with none, it may have gone,
      // or turned Premium, while Google answered (final review, m1).
      if (isOnTop() == null) return false;
      if (!await _device.canRequestAds()) return false;
      return await (_started ??= _start());
    } catch (e) {
      debugPrint('Consent sequence failed: $e');
      return false;
    }
  }

  Future<bool> _showForm() async {
    try {
      await _device.showFormIfRequired();
      return true;
    } catch (e) {
      debugPrint('Consent form not shown: $e');
      return false;
    } finally {
      await _readChoices();
    }
  }

  Future<bool> _start() async {
    try {
      await _startAds();
      return true;
    } catch (e) {
      debugPrint('Ads SDK not started: $e');
      return false;
    }
  }

  /// The state asked of Google without any form, for the settings opened
  /// before any banner: the launch's request, asked again only when it
  /// failed.
  Future<void> checkChoices() async {
    final before = _asked;
    if (before != null && !await before) _asked = null; // it failed: asked again
    await _askGoogle();
  }

  /// « Choix publicitaires »: Google's form of the choices. False when it
  /// could not open (no network).
  Future<bool> openChoices() async {
    try {
      await _device.showChoices();
      return true;
    } catch (e) {
      debugPrint('Consent choices not opened: $e');
      return false;
    } finally {
      await _readChoices();
    }
  }
}
