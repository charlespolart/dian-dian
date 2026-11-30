import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/widgets/refusal_text.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('every refusal the server gives has its own words, never « Connexion impossible » (review, M4)', () async {
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    final network = lang.t('email.network');
    for (final code in ['proof_needed', 'not_this_account', 'identity_taken', 'attach_first', 'no_address']) {
      expect(refusalText(lang, ApiException(403, 'x', code: code)), isNot(network), reason: code);
    }
    expect(refusalText(lang, const ApiException(400, 'Invalid data')), lang.t('auth.invalidEmail'), reason: 'the server refused the address');
  });

  test('the refusals of a proof say what happened to it, never « adresse invalide » nor « réessayez » (review of lot 3, M1)', () async {
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    expect(refusalText(lang, const ApiException(400, 'x', code: 'invalid_proof')), 'Cette vérification ne vaut plus. Recommencez.');
    expect(refusalText(lang, const ApiException(409, 'x', code: 'identity_moved')), "Cette identité ne mène plus au même compte. Recommencez.");
    expect(refusalText(lang, const ApiException(409, 'x', code: 'no_account')), 'Aucun compte trouvé avec cette identité.');
    expect(refusalText(lang, const ApiException(403, 'x', code: 'not_invisible')), 'Ce compte a déjà un identifiant.');
    expect(refusalText(lang, const ApiException(400, 'x', code: 'expired'), proof: true), 'Cette vérification ne vaut plus. Recommencez.',
        reason: 'a proof past its 15 minutes is not « Ce code a expiré »');
  });

  test('an address is checked as the server checks it (review, M4)', () {
    expect(isValidEmail('moi@exemple.fr'), isTrue);
    expect(isValidEmail(' Moi@Exemple.FR '), isTrue);
    expect(isValidEmail('a@b.c'), isFalse, reason: 'a domain ends with two letters at least');
    expect(isValidEmail('a..b@exemple.fr'), isFalse);
    expect(isValidEmail('moi@exemple'), isFalse);
  });
}
