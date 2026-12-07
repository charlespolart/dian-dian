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

  int count(String call) => calls.where((c) => c == call).length;

  @override
  Future<void> reset() async => calls.add('reset');

  @override
  Future<void> update() async {
    calls.add('update');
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
  }

  @override
  Future<bool> canRequestAds() async {
    calls.add('canRequestAds');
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
    if (choicesFail) throw const ConsentUnavailable('offline');
  }
}

