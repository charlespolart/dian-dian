import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../providers/language_provider.dart';
import '../services/api_service.dart';
import 'confirm_dialog.dart';
import 'message_dialog.dart';

/// What the app says when a session ends with changes still on the phone
/// (offline sync: H10, H24, H25).
class SessionDialogs {
  SessionDialogs._();

  /// The texts this file shows (every language has them, see its test).
  static const textKeys = [
    'logout.pending.title.one', 'logout.pending.title.other', 'logout.pending.body.one', 'logout.pending.body.other',
    'logout.stay', 'logout.anyway',
    'session.deleted.body.zero', 'session.deleted.body.one', 'session.deleted.body.other',
    'session.closed.title', 'session.closed.body.zero', 'session.closed.body.one', 'session.closed.body.other', 'session.reconnect',
    'session.password.title', 'session.password.body.zero', 'session.revoked.title', 'session.deletedHere.body',
    'session.otherAccount.title.one', 'session.otherAccount.title.other', 'session.otherAccount.body', 'session.otherAccount.continue',
    'session.identityAdded.title', 'session.identityAdded.signIn', 'session.merged.title', 'session.purged.body',
    'session.notFound.body',
    'copy.restored', 'copy.restored.undated', 'copy.restored.next', 'copy.ofAccount', 'copy.deleted', 'copy.deleted.undated',
    'session.identityAdded.apart', 'session.keysMerged',
  ];

  static String _n(LanguageProvider lang, String key, int n) =>
      n == 1 ? lang.t('$key.one') : lang.t('$key.other').replaceAll('{n}', '$n');

  /// H10: before signing out, the queue leaves ([flush], true when nothing
  /// is left waiting). Offline with changes waiting, the user chooses:
  /// « Rester connecté » (false) or « Me déconnecter quand même » (true).
  static Future<bool> confirmSignOut(BuildContext context, {required Future<bool> Function() flush, required int Function() pending}) async {
    if (await flush()) return true;
    final n = pending();
    if (n == 0 || !context.mounted) return true;
    final lang = context.read<LanguageProvider>();
    final go = await ConfirmDialog.show(
      context,
      title: _n(lang, 'logout.pending.title', n),
      message: _n(lang, 'logout.pending.body', n),
      confirmLabel: lang.t('logout.anyway'),
      cancelLabel: lang.t('logout.stay'),
      destructive: true,
    );
    return go == true;
  }

  /// Why the session ended, always said: the welcome screen never comes
  /// back without a word (chantier 9, case 7). A deleted account's changes
  /// are lost (H24, case 50); the others wait for the reconnection (H25,
  /// cases 51 and 52).
  /// [deletedAt]: for [SessionEnd.copyDeleted], when the data was deleted on request (case 86).
  /// [onContinueApart]: case 55's second button, « Continuer sans compte
  /// avec les trackers de cet appareil », for a phone that was in an
  /// invisible account when it got an identity elsewhere.
  static Future<void> sessionEnded(BuildContext context, SessionEnd end, {required int pending, DateTime? deletedAt, Future<void> Function()? onContinueApart}) {
    final lang = context.read<LanguageProvider>();
    // « Reconnectez-vous » and what waits for it.
    String reconnect(String zeroKey) => pending == 0 ? lang.t(zeroKey) : _n(lang, 'session.closed.body', pending);
    switch (end) {
      case SessionEnd.accountDeleted:
        // Case 50, in the spec's words, and what was not sent (H24).
        return MessageDialog.show(
          context,
          message: pending == 0 ? lang.t('session.deleted.body.zero') : _n(lang, 'session.deleted.body', pending),
        );
      case SessionEnd.deletedHere:
        return MessageDialog.show(context, message: lang.t('session.deletedHere.body'));
      case SessionEnd.passwordChanged:
        return MessageDialog.show(
          context,
          title: lang.t('session.password.title'),
          message: reconnect('session.password.body.zero'),
          button: lang.t('session.reconnect'),
        );
      case SessionEnd.revoked:
        return MessageDialog.show(
          context,
          title: lang.t('session.revoked.title'),
          message: reconnect('session.closed.body.zero'),
          button: lang.t('session.reconnect'),
        );
      case SessionEnd.reconnect:
        return MessageDialog.show(
          context,
          title: lang.t('session.closed.title'),
          message: reconnect('session.closed.body.zero'),
          button: lang.t('session.reconnect'),
        );
      // Another device gave this invisible account an identity, or joined it
      // to an account (case 55): sign in there; what waits goes along.
      case SessionEnd.identityAdded:
      case SessionEnd.joined:
        // Two buttons (lot 5): nobody is left at the door of what they had,
        // even if the one who made the account is someone else.
        if (onContinueApart != null) {
          final title = lang.t('session.identityAdded.title');
          return ConfirmDialog.show(
            context,
            title: '',
            message: pending == 0 ? title : '$title\n\n${_n(lang, 'session.closed.body', pending)}',
            confirmLabel: lang.t('session.identityAdded.signIn'),
            cancelLabel: lang.t('session.identityAdded.apart'),
            confirmFirst: true,
          ).then((signIn) async {
            if (signIn == false) await onContinueApart();
          });
        }
        return MessageDialog.show(
          context,
          title: lang.t('session.identityAdded.title'),
          message: pending == 0 ? '' : _n(lang, 'session.closed.body', pending),
          button: lang.t('session.identityAdded.signIn'),
        );
      // Cases 7, 61: the server erased the invisible account, and the phone
      // no longer has its copy (with it, the account comes back unseen, lot 5).
      case SessionEnd.purged:
        return MessageDialog.show(context, message: lang.t('session.purged.body'));
      // Case 7's last sentence: the server does not know this account, or
      // refuses its key, and the phone has nothing of it to bring back.
      case SessionEnd.notFound:
        return MessageDialog.show(context, message: lang.t('session.notFound.body'));
      // Case 85: the copy the phone was open on is an account's; it waits, hidden, for that sign-in.
      case SessionEnd.copyOfAccount:
        return MessageDialog.show(context, message: lang.t('copy.ofAccount'), button: lang.t('session.identityAdded.signIn'));
      // Case 86: data deleted on request never comes back; the copy is erased.
      case SessionEnd.copyDeleted:
        return MessageDialog.show(
          context,
          message: deletedAt == null ? lang.t('copy.deleted.undated') : lang.t('copy.deleted').replaceAll('{date}', lang.shortDate(deletedAt.toLocal())),
        );
      // Case 77: its address went to another account, which absorbed it.
      case SessionEnd.merged:
        return MessageDialog.show(
          context,
          title: lang.t('session.merged.title'),
          message: reconnect('session.password.body.zero'),
          button: lang.t('session.reconnect'),
        );
    }
  }

  /// Case 55, said once on a phone whose invisible account was joined by
  /// the key into another, from another device: it goes on, on the account
  /// that stays.
  static Future<void> keysMerged(BuildContext context) =>
      MessageDialog.show(context, message: context.read<LanguageProvider>().t('session.keysMerged'));

  /// Case 85, said once: the trackers come from a backup — as they were at
  /// [at] — and what was done since on another device is not there; with
  /// what brings the rest back.
  static Future<void> copyRestored(BuildContext context, {DateTime? at}) {
    final lang = context.read<LanguageProvider>();
    final first = at == null ? lang.t('copy.restored.undated') : lang.t('copy.restored').replaceAll('{date}', lang.shortDate(at.toLocal()));
    return MessageDialog.show(context, message: '$first\n\n${lang.t('copy.restored.next')}');
  }

  /// H25: signing in to another account while the copy of a closed session
  /// still waits to be sent. True to go on (those changes are erased).
  static Future<bool> confirmOtherAccount(BuildContext context, {required int pending}) async {
    final lang = context.read<LanguageProvider>();
    final go = await ConfirmDialog.show(
      context,
      title: _n(lang, 'session.otherAccount.title', pending),
      message: lang.t('session.otherAccount.body'),
      confirmLabel: lang.t('session.otherAccount.continue'),
      cancelLabel: lang.t('common.cancel'),
      destructive: true,
    );
    return go == true;
  }
}
