import '../providers/language_provider.dart';
import '../services/api_service.dart';

/// What the app says of a refusal of the server (chantier 9, lot 2): in its
/// own words, from the refusal's code and fields, never the server's text.
/// [proof]: the refusal of a proof of identity (lot 3) — its `expired` is the
/// proof's 15 minutes, not a code's.
String refusalText(LanguageProvider lang, ApiException e, {bool proof = false}) {
  final retryAfter = (e.data['retryAfter'] as num?)?.toInt() ?? 0;
  switch (e.code) {
    case 'wrong_code':
      return lang.t('email.wrongCode');
    case 'code_spent':
      return lang.t('email.codeSpent');
    case 'expired':
      return lang.t(proof ? 'refusal.proof' : 'email.expired');
    case 'invalid_proof':
      return lang.t('refusal.proof');
    case 'identity_moved':
      return lang.t('refusal.identityMoved');
    case 'no_account':
      return lang.t('identity.none');
    case 'not_invisible':
      return lang.t('refusal.notInvisible');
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
    case 'proof_needed':
      return lang.t('account.proof.needed');
    case 'not_this_account':
      return lang.t('account.proof.notThisAccount');
    case 'identity_taken':
      return lang.t('account.identityTaken');
    case 'attach_first':
      return lang.t('account.attachFirst');
    case 'no_address':
      return lang.t('account.noAddress');
    default:
      // A body the server refused (an address it reads as invalid), a
      // refused sign-in, or no answer at all.
      if (e.statusCode == 400) return lang.t('auth.invalidEmail');
      return e.statusCode == 401 ? lang.t('email.wrongPassword') : lang.t('email.network');
  }
}

/// An address as the server reads one (zod's rule): checked before asking it anything.
bool isValidEmail(String address) => RegExp(
      r"^(?!\.)(?!.*\.\.)([A-Za-z0-9_'+\-.]*)[A-Za-z0-9_+-]@([A-Za-z0-9][A-Za-z0-9\-]*\.)+[A-Za-z]{2,}$",
    ).hasMatch(address.trim());
