import 'dart:async';

import 'package:dian_dian/services/ad_consent.dart';

/// Google's consent SDK as a test sees it: what it was asked, in order, and
/// what it answers.
class FakeConsentDevice implements ConsentDevice {
  final calls = <String>[];
  bool updateFails = false;
  /// A choice is required (the form will show).
  bool required = false;
  bool canRequest = true;
  /// The settings row is required.
  bool choices = false;
  bool formFails = false;
  bool choicesFail = false;
  /// What [choices] becomes once the form is closed (Google decides there).
  bool? choicesAfterForm;
  /// When set, [update] waits for it (Google slow to answer).
  Completer<void>? updateGate;
  /// When set, [canRequestAds] waits for it.
  Completer<void>? requestGate;
  /// When set, the choices form stays open until it completes.
  Completer<void>? choicesGate;

  int count(String call) => calls.where((c) => c == call).length;

  @override
  Future<void> reset() async => calls.add('reset');

  @override
  Future<void> update() async {
    calls.add('update');
    final gate = updateGate;
    if (gate != null) await gate.future;
    if (updateFails) throw const ConsentUnavailable('offline');
  }

  @override
  Future<bool> formRequired() async {
    calls.add('formRequired');
    return required;
  }

  @override
  Future<void> showFormIfRequired() async {
    calls.add('showForm');
    if (formFails) throw const ConsentUnavailable('no form');
    required = false; // the person answered
    if (choicesAfterForm != null) choices = choicesAfterForm!;
  }

  @override
  Future<bool> canRequestAds() async {
    calls.add('canRequestAds');
    final gate = requestGate;
    if (gate != null) await gate.future;
    return canRequest;
  }

  @override
  Future<bool> choicesRequired() async {
    calls.add('choicesRequired');
    return choices;
  }

  @override
  Future<void> showChoices() async {
    calls.add('showChoices');
    final gate = choicesGate;
    if (gate != null) await gate.future;
    if (choicesFail) throw const ConsentUnavailable('offline');
  }
}

