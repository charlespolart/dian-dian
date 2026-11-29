import '../providers/language_provider.dart';
import '../services/api_service.dart';

/// What the app says of a refusal of the server (chantier 9, lot 2): in its
/// own words, from the refusal's code and fields, never the server's text.
String refusalText(LanguageProvider lang, ApiException e) {
  final retryAfter = (e.data['retryAfter'] as num?)?.toInt() ?? 0;
  switch (e.code) {
    case 'wrong_code':
      return lang.t('email.wrongCode');
    case 'code_spent':
      return lang.t('email.codeSpent');
    case 'expired':
      return lang.t('email.expired');
    case 'held_address':
      return lang.t('email.held');
    case 'too_many_codes':
      return lang.t(retryAfter <= 15 * 60 ? 'email.tooManyCodes' : 'email.tooManyCodesLater');
    case 'send_failed':
      return lang.t('email.sendFailed');
    case 'wrong_password':
      return lang.t('email.wrongPassword');
    case 'too_many_attempts':
      final minutes = (retryAfter / 60).ceil();
      return minutes <= 1 ? lang.t('email.tooManyTries') : lang.t('email.tooManyTriesN').replaceAll('{n}', '$minutes');
    case 'weak_password':
      final missing = (e.data['missing'] as List? ?? const []).whereType<String>();
      return missing.map((m) => lang.t('password.missing.$m')).join('\n');
    case 'email_taken':
      return lang.t('account.address.taken');
    case 'provider_token_expired':
      return lang.t('account.proof.expired');
    default:
      return e.statusCode == 401 ? lang.t('email.wrongPassword') : lang.t('email.network');
  }
}
