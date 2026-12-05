import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/cells_provider.dart';
import '../providers/language_provider.dart';
import '../providers/pages_provider.dart';
import '../providers/premium_provider.dart';
import '../theme/app_theme.dart';
import '../services/api_service.dart';
import 'app_dialog.dart';
import 'code_dialog.dart';
import 'oauth_buttons.dart';
import 'refusal_text.dart';
import 'confirm_dialog.dart';
import 'connection_needed_dialog.dart';
import 'message_dialog.dart';
import 'offer_line.dart';
import 'purchase_reply_dialog.dart';
import '../data/purchase_replies.dart';
import 'password_notice_dialog.dart';
import 'package:uuid/uuid.dart';
import '../screens/account_exists_screen.dart';
import '../screens/my_data_screen.dart';
import '../screens/identity_flow.dart';
import 'press_scale.dart';

/// The account part of the settings, in its two forms (chantier 9, case
/// 10), as the server says what the account is. An attached account: its
/// address, « Se déconnecter », « Déconnecter mes autres appareils »,
/// « Supprimer mon compte et mes données ». An invisible account: the
/// sentence of case 10, no sign-out (there would be no safe way back),
/// « Supprimer mes données ». Both: « Restaurer les achats ».
class AccountSection extends StatelessWidget {
  /// « Se déconnecter »: the settings' own flow (the queue leaves first, H10).
  final Future<void> Function() onLogout;

  /// Apple's and Google's windows, for proving an account that has only them.
  final IdentityWindows windows;

  /// An identity proved from this invisible account has an account:
  /// « Ce compte existe déjà » (cases 15 and 16).
  final Future<void> Function(BuildContext context, IdentityProof proof) onIdentityExists;

  const AccountSection({super.key, required this.onLogout, this.windows = const IdentityWindows(), this.onIdentityExists = openAccountExists});

  /// « Ce compte existe déjà » for [proof] (cases 15 and 16).
  static Future<void> openAccountExists(BuildContext context, IdentityProof proof) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AccountExistsScreen(proof: proof)));

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final auth = context.watch<AuthProvider>();
    final invisible = auth.isInvisible;
    final email = auth.email;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(lang.t('settings.account'), style: AppFonts.pixel(fontSize: 13, color: AppColors.subtitle)),
        const SizedBox(height: 8),
        if (invisible)
          Text(lang.t('account.invisible.note'), style: AppFonts.dot(fontSize: 13, color: AppColors.text))
        else if (email != null)
          Text(email, style: AppFonts.dot(fontSize: 14, color: AppColors.text)),
        const SizedBox(height: 12),
        if (invisible) ...[
          // The two doors of case 10 (lot 3): a new account, or one that exists.
          _button(label: lang.t('identity.create'), onTap: () => _identity(context, IdentityDoor.create)),
          const SizedBox(height: 12),
          _button(label: lang.t('identity.signIn'), onTap: () => _identity(context, IdentityDoor.signIn)),
          const SizedBox(height: 12),
        ],
        // « Mes données » (case 79), for every account: where the data is,
        // which devices opened it, what follows a change of phone.
        _tile(
          label: lang.t('mydata.title'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => MyDataScreen(onCreateAccount: () => _identity(context, IdentityDoor.create)),
          )),
        ),
        const SizedBox(height: 12),
        // Case 39: an offer to take trackers back, kept after « Non, Premium seulement ».
        const OfferLine(),
        _tile(label: lang.t('account.restore'), onTap: () => _restore(context)),
        const SizedBox(height: 12),
        if (!invisible) ...[
          // The password and the address (chantier 9, lot 2, cases 75 and 77).
          if (email != null && auth.addressProof != 'provider') ...[
            _button(
              label: lang.t(auth.methods.contains('password') ? 'account.password.change' : 'account.password.add'),
              onTap: () => _password(context, remove: false),
            ),
            const SizedBox(height: 12),
            if (auth.methods.contains('password')) ...[
              _button(label: lang.t('account.password.remove'), onTap: () => _password(context, remove: true)),
              const SizedBox(height: 12),
            ],
          ],
          if (auth.addressProof != null) ...[
            _button(
              label: lang.t(email != null && auth.addressProof != 'provider' ? 'account.address.change' : 'account.address.add'),
              onTap: () => _changeAddress(context),
            ),
            const SizedBox(height: 12),
          ],
          _button(label: lang.t('account.logout'), onTap: onLogout),
          const SizedBox(height: 12),
          _button(label: lang.t('account.closeOthers'), onTap: () => _closeOthers(context)),
          const SizedBox(height: 12),
        ],
        _button(
          label: lang.t(invisible ? 'account.delete.invisible' : 'account.delete.attached'),
          destructive: true,
          onTap: () => _delete(context, invisible: invisible, email: email),
        ),
      ],
    );
  }

  Widget _tile({required String label, required VoidCallback onTap}) {
    return PressScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.shell,
          border: Border.all(color: AppColors.shellBorder),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: Text(label, style: AppFonts.dot(fontSize: 14, color: AppColors.text))),
            Text('>', style: AppFonts.pixel(fontSize: 12, color: AppColors.textMuted)),
          ],
        ),
      ),
    );
  }

  Widget _button({required String label, required VoidCallback onTap, bool destructive = false}) {
    return PressScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          color: destructive ? AppColors.btnReset : AppColors.inputBg,
          border: Border.all(color: destructive ? AppColors.btnResetBorder : AppColors.inputBorder),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Center(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppFonts.pixel(fontSize: 13, color: destructive ? AppColors.btnResetText : AppColors.text),
          ),
        ),
      ),
    );
  }

  /// « Créer mon compte » / « J'ai déjà un compte » (cases 14 to 17): an
  /// identity is proved, needing the network.
  Future<void> _identity(BuildContext context, IdentityDoor door) async {
    if (await ConnectionNeededDialog.blockIfOffline(context)) return;
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => IdentityFlowScreen(door: door, windows: windows, onExists: onIdentityExists),
    ));
  }

  /// A code to the account's address, as the proof (cases 75 and 77).
  Future<bool> _proveByCode(BuildContext context, String email) async {
    final lang = context.read<LanguageProvider>();
    final auth = context.read<AuthProvider>();
    try {
      await auth.requestCode(email);
    } on ApiException catch (e) {
      if (context.mounted) await MessageDialog.show(context, message: refusalText(lang, e));
      return false;
    } catch (_) {
      if (context.mounted) await MessageDialog.show(context, message: lang.t('email.network'));
      return false;
    }
    if (!context.mounted) return false;
    return AskDialog.show(
      context,
      kind: AskKind.code,
      message: lang.t('email.sent').replaceAll('{email}', email),
      submit: auth.proveWithCode,
      resend: () => auth.requestCode(email),
    );
  }

  /// « Ajouter / Changer / Retirer le mot de passe » (case 75): a code to the
  /// address first, then the new password, which says what it lacks.
  Future<void> _password(BuildContext context, {required bool remove}) async {
    if (await ConnectionNeededDialog.blockIfOffline(context)) return;
    if (!context.mounted) return;
    final lang = context.read<LanguageProvider>();
    final auth = context.read<AuthProvider>();
    final email = auth.email;
    if (email == null || !await _proveByCode(context, email) || !context.mounted) return;
    if (remove) {
      try {
        await auth.setPassword(null);
        if (context.mounted) await MessageDialog.show(context, message: lang.t('account.password.removed'));
      } on ApiException catch (e) {
        if (context.mounted) await MessageDialog.show(context, message: refusalText(lang, e));
      }
      return;
    }
    final saved = await AskDialog.show(
      context,
      kind: AskKind.newPassword,
      message: lang.t('email.newPassword.title'),
      label: lang.t('email.newPassword.field'),
      submitLabel: lang.t('email.newPassword.save'),
      submit: auth.setPassword,
    );
    if (saved && context.mounted) await MessageDialog.show(context, message: lang.t('account.password.saved'));
  }

  /// « Changer d'adresse » / « Ajouter une adresse » (case 77): the proof the
  /// server asks for this account, then the new address and its code.
  Future<void> _changeAddress(BuildContext context) async {
    if (await ConnectionNeededDialog.blockIfOffline(context)) return;
    if (!context.mounted) return;
    final lang = context.read<LanguageProvider>();
    final auth = context.read<AuthProvider>();
    final bool proved;
    switch (auth.addressProof) {
      case 'code':
        proved = auth.email != null && await _proveByCode(context, auth.email!);
      case 'password':
        proved = await AskDialog.show(context, kind: AskKind.password, message: lang.t('account.proof.password'), submit: auth.proveWithPassword);
      case 'provider':
        proved = await _proveByProvider(context);
      default:
        proved = false;
    }
    if (!proved || !context.mounted) return;
    String? newAddress;
    final asked = await AskDialog.show(
      context,
      kind: AskKind.address,
      message: lang.t('account.address.prompt'),
      submit: (address) async {
        await auth.requestCode(address);
        newAddress = address;
      },
    );
    if (!asked || newAddress == null || !context.mounted) return;
    // One number for every try of this code: a lost answer gets the same one.
    final requestId = const Uuid().v4();
    var replaced = false;
    ApiException? exists;
    final changed = await AskDialog.show(
      context,
      kind: AskKind.code,
      message: lang.t('email.sent').replaceAll('{email}', newAddress!),
      submit: (code) async {
        try {
          replaced = await auth.changeEmail(newAddress!, code, requestId: requestId);
        } on ApiException catch (e) {
          // That address has an account with data: both are mine (case 77).
          if (e.code != 'account_exists') rethrow;
          exists = e;
        }
      },
      resend: () => auth.requestCode(newAddress!),
    );
    if (!changed || !context.mounted) return;
    final taken = exists;
    if (taken != null) {
      final token = taken.data['token'] as String;
      if (taken.data['passwordNotice'] == true) {
        await PasswordNoticeDialog.settleByProof(context, remove: () => auth.disownIdentity(token));
        if (!context.mounted) return;
      }
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => AccountExistsScreen(proof: IdentityProof({'token': token, 'exists': true}), merge: true),
      ));
      return;
    }
    await MessageDialog.show(context, message: lang.t(replaced ? 'account.address.replaced' : 'account.address.changed'));
  }

  /// A new sign-in by the account's Apple or Google, as the proof.
  Future<bool> _proveByProvider(BuildContext context) async {
    final lang = context.read<LanguageProvider>();
    final auth = context.read<AuthProvider>();
    final provider = auth.methods.contains('apple') && OAuthButtons.appleAvailable ? 'apple' : 'google';
    try {
      final token = provider == 'apple' ? await windows.apple() : await windows.google();
      if (token == null) return false; // closed by the person
      await auth.proveWithProvider(provider, token);
      return true;
    } on ApiException catch (e) {
      if (context.mounted) await MessageDialog.show(context, message: refusalText(lang, e));
      return false;
    } catch (_) {
      if (context.mounted) await MessageDialog.show(context, message: lang.t('email.network'));
      return false;
    }
  }

  /// « Restaurer les achats » (cases 32 to 36): always an answer.
  Future<void> _restore(BuildContext context) async {
    if (await ConnectionNeededDialog.blockIfOffline(context)) return;
    if (!context.mounted) return;
    final lang = context.read<LanguageProvider>();
    final invisible = context.read<AuthProvider>().isInvisible;
    final attempt = await context.read<PremiumProvider>().restorePurchases();
    if (!context.mounted) return;
    await PurchaseReplies.say(context, restoreReply(attempt, invisible: invisible, apple: PurchaseReplies.apple, t: lang.t));
  }

  Future<void> _closeOthers(BuildContext context) async {
    final lang = context.read<LanguageProvider>();
    final go = await ConfirmDialog.show(
      context,
      title: lang.t('account.closeOthers'),
      message: lang.t('account.closeOthers.confirm'),
      confirmLabel: lang.t('account.closeOthers.go'),
      cancelLabel: lang.t('common.cancel'),
      destructive: true,
    );
    if (go != true || !context.mounted) return;
    if (await ConnectionNeededDialog.blockIfOffline(context)) return;
    if (!context.mounted) return;
    var done = false;
    try {
      await context.read<AuthProvider>().closeOtherSessions();
      done = true;
    } catch (e) {
      debugPrint('Close other sessions failed: $e');
    }
    if (context.mounted) await MessageDialog.show(context, message: lang.t(done ? 'account.closeOthers.done' : 'account.retry'));
  }

  Future<void> _delete(BuildContext context, {required bool invisible, required String? email}) async {
    // Deleting needs the server (H6): nothing is begun offline — unless the
    // server has never had this account.
    final onPhoneOnly = await context.read<AuthProvider>().deletesOnPhoneOnly();
    if (!context.mounted) return;
    if (!onPhoneOnly && await ConnectionNeededDialog.blockIfOffline(context)) return;
    if (!context.mounted) return;
    final lang = context.read<LanguageProvider>();
    final pages = context.read<PagesProvider>().pages;
    final cells = context.read<CellsProvider>();
    final premium = context.read<PremiumProvider>();
    final message = deletionMessage(
      lang,
      attached: !invisible,
      trackers: pages.length,
      points: cells.totalDots,
      purchase: premium.hasPurchase,
      apple: defaultTargetPlatform == TargetPlatform.iOS,
    );
    // Case 55: an invisible account open on another device is erased there
    // too. The confirmation does not wait for a server slow to say: nothing
    // is on screen meanwhile, and nothing is said on a guess (review of lot
    // 5, M18).
    final devices = invisible
        ? await context.read<AuthProvider>().devices().timeout(const Duration(seconds: 2), onTimeout: () => null)
        : null;
    if (!context.mounted) return;
    final elsewhere = (devices?.length ?? 1) > 1;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (_) => _DeleteDialog(
        lang: lang,
        title: lang.t(invisible ? 'account.delete.invisible' : 'account.delete.attached'),
        message: elsewhere ? '$message\n\n${lang.t('account.delete.otherDevice')}' : message,
        email: invisible ? null : email,
      ),
    );
    if (confirmed != true || !context.mounted) return;
    // Signed out only once the server confirms: a deletion that failed must
    // not look done (the account and its data would still be there). Done,
    // the session ends and the app says « Vos données ont été supprimées ».
    final auth = context.read<AuthProvider>();
    final gone = await auth.deleteAccount();
    // Not gone, and the session still there: nothing changed, say so. A
    // session that ended meanwhile for another reason says that instead.
    if (!gone && auth.isAuthenticated && context.mounted) await MessageDialog.show(context, message: lang.t('account.delete.failed'));
  }

  /// What the confirmation of a deletion says (case 65): what goes, with its
  /// numbers, that it goes everywhere — including where the server cannot
  /// know it — and, with a purchase, where a subscription is cancelled.
  @visibleForTesting
  static String deletionMessage(
    LanguageProvider lang, {
    required bool attached,
    required int trackers,
    required int points,
    required bool purchase,
    required bool apple,
  }) {
    final who = attached ? 'attached' : 'invisible';
    final form = trackers == 0
        ? 'none'
        : '${trackers == 1 ? 'one' : 'many'}${points > 0 ? 'Points' : ''}';
    final pointsText = (points == 1 ? lang.t('account.points.one') : lang.t('account.points.other')).replaceAll('{n}', '$points');
    final subject = lang.t('account.delete.subject.$who.$form').replaceAll('{t}', '$trackers').replaceAll('{p}', pointsText);
    final rest = switch ((attached, form)) {
      (false, 'none') => 'account.delete.rest.data',
      (false, 'one') => 'account.delete.rest.singular',
      _ => 'account.delete.rest.plural',
    };
    final text = '$subject${lang.t(rest)}';
    if (!purchase) return text;
    return '$text\n\n${lang.t(apple ? 'account.delete.purchase.apple' : 'account.delete.purchase.google')}';
  }
}

/// The confirmation of a deletion: what goes, then the address (or DELETE)
/// typed again.
class _DeleteDialog extends StatefulWidget {
  final LanguageProvider lang;
  final String title;
  final String message;
  final String? email;

  const _DeleteDialog({required this.lang, required this.title, required this.message, this.email});

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final _controller = TextEditingController();
  bool _canConfirm = false;

  String get _confirmText => widget.email ?? 'DELETE';

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final match = _controller.text.trim() == _confirmText;
      if (match != _canConfirm) setState(() => _canConfirm = match);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    return AppDialog(
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          PressScale(
            onTap: () => Navigator.of(context).pop(false),
            child: Text(lang.t('common.cancel'), style: AppFonts.pixel(fontSize: 12, color: AppColors.textMuted)),
          ),
          const SizedBox(width: 20),
          PressScale(
            onTap: _canConfirm ? () => Navigator.of(context).pop(true) : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: _canConfirm ? AppColors.btnReset : AppColors.dotEmpty,
                border: Border.all(color: _canConfirm ? AppColors.btnResetBorder : AppColors.dotBorder),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.delete_outline, size: 14, color: _canConfirm ? AppColors.btnResetText : AppColors.textMuted),
                  const SizedBox(width: 6),
                  Text(
                    lang.t('common.delete'),
                    style: AppFonts.pixel(fontSize: 12, color: _canConfirm ? AppColors.btnResetText : AppColors.textMuted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.title, textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 16, color: AppColors.btnResetText)),
            const SizedBox(height: 12),
            Text(widget.message, style: AppFonts.dot(fontSize: 13, color: AppColors.text), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            Text(
              widget.email != null ? lang.t('settings.typeEmail') : lang.t('settings.typeDelete'),
              style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              // The user retypes their email (or DELETE): no keyboard "help".
              keyboardType: widget.email != null ? TextInputType.emailAddress : TextInputType.text,
              autocorrect: false,
              enableSuggestions: false,
              style: AppFonts.dot(fontSize: 14, color: AppColors.inputText),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                hintText: _confirmText,
                hintStyle: AppFonts.dot(fontSize: 14, color: AppColors.textMuted),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                isDense: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
