import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/code_dialog.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/dotted_background.dart';
import '../widgets/message_dialog.dart';
import '../widgets/oauth_buttons.dart';
import '../widgets/password_notice_dialog.dart';
import '../widgets/press_scale.dart';
import '../widgets/refusal_text.dart';
import '../widgets/top_bar.dart';

/// The two doors of an invisible account (chantier 9, lot 3, cases 14 to
/// 17): « Créer mon compte » promises a new account, « J'ai déjà un compte »
/// an existing one.
enum IdentityDoor { create, signIn }

/// « Créer mon compte » / « J'ai déjà un compte »: the person proves an
/// identity — Apple, Google, or an address and its code — and then:
/// - no account has it: « Créer » attaches it (case 14); « J'ai déjà » says
///   so and offers to create with it or to try another way (case 17);
/// - an account has it: « Ce compte existe déjà » ([onExists], cases 15 and
///   16), after case 70's notice when that account also has a password.
/// Nothing changes on either account before that second gesture.
class IdentityFlowScreen extends StatefulWidget {
  final IdentityDoor door;
  final IdentityWindows windows;

  /// The identity has an account: « Ce compte existe déjà » with this proof.
  final Future<void> Function(BuildContext context, IdentityProof proof) onExists;

  /// In place of the title: the invitation's sentence (case 11).
  final String? intro;

  /// « Plus tard », shown when set (the invitation): closes, nothing done.
  final VoidCallback? onLater;

  const IdentityFlowScreen({super.key, required this.door, required this.onExists, this.windows = const IdentityWindows(), this.intro, this.onLater});

  @override
  State<IdentityFlowScreen> createState() => _IdentityFlowScreenState();
}

class _IdentityFlowScreenState extends State<IdentityFlowScreen> {
  LanguageProvider get _lang => context.read<LanguageProvider>();
  AuthProvider get _auth => context.read<AuthProvider>();

  /// Case 55: this invisible account is open on another device, whose key
  /// goes with the identity — said before.
  bool _otherDevice = false;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider?>();
    if (auth != null && auth.isInvisible) {
      unawaited(auth.devices().then((devices) {
        if (mounted && (devices?.length ?? 1) > 1) setState(() => _otherDevice = true);
      }));
    }
  }

  /// An address, then the code sent to it.
  Future<void> _byEmail() async {
    String? address;
    final asked = await AskDialog.show(
      context,
      kind: AskKind.address,
      message: _lang.t('email.title'),
      submit: (typed) async {
        await _auth.requestCode(typed.trim());
        address = typed.trim();
      },
    );
    if (!asked || address == null || !mounted) return;
    // One number for every try of this code: a lost answer gets the same one.
    final requestId = const Uuid().v4();
    IdentityProof? proof;
    final proved = await AskDialog.show(
      context,
      kind: AskKind.code,
      message: _lang.t('email.sent').replaceAll('{email}', address!),
      submit: (code) async => proof = await _auth.proveIdentity(email: address, code: code, requestId: requestId),
      resend: () => _auth.requestCode(address!),
    );
    if (proved && proof != null && mounted) await _proved(proof!);
  }

  /// Apple or Google: its identity, or, when its address already has an
  /// account, the code sent there first (case 24).
  Future<void> _byProvider(String provider, String identityToken) async {
    IdentityProof? proof;
    try {
      proof = await _auth.proveIdentity(provider: provider, identityToken: identityToken, requestId: const Uuid().v4());
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code != 'email_taken') {
        await MessageDialog.show(context, message: refusalText(_lang, e));
        return;
      }
      if (e.data['codeSent'] == false) {
        await MessageDialog.show(context, message: refusalText(_lang, ApiException(429, '', code: 'too_many_codes', data: e.data)));
        return;
      }
      final requestId = const Uuid().v4();
      final proved = await AskDialog.show(
        context,
        kind: AskKind.code,
        message: _lang
            .t('link.message')
            .replaceAll('{provider}', provider == 'apple' ? 'Apple' : 'Google')
            .replaceAll('{masked}', e.data['maskedEmail'] as String? ?? ''),
        submit: (code) async => proof = await _auth.proveIdentity(provider: provider, identityToken: identityToken, code: code, requestId: requestId),
        // A new code: the identity asked again, which sends one (case 72).
        resend: () async {
          try {
            await _auth.proveIdentity(provider: provider, identityToken: identityToken, requestId: const Uuid().v4());
          } on ApiException catch (again) {
            if (again.code != 'email_taken' || again.data['codeSent'] == false) rethrow;
          }
        },
      );
      if (!proved) return;
    } catch (_) {
      if (mounted) await MessageDialog.show(context, message: _lang.t('email.network'));
      return;
    }
    if (proof != null && mounted) await _proved(proof!);
  }

  Future<void> _proved(IdentityProof proof) async {
    if (proof.exists) {
      if (proof.passwordNotice) {
        await PasswordNoticeDialog.settleByProof(context, remove: () => _auth.disownIdentity(proof.token));
        if (!mounted) return;
      }
      await widget.onExists(context, proof);
      return;
    }
    if (widget.door == IdentityDoor.signIn) {
      final create = await showAppDialog<bool>(context: context, builder: (_) => _NoAccountDialog(lang: _lang));
      if (create != true || !mounted) return; // « Essayer autrement »: back to the choice
    }
    await _attach(proof);
  }

  Future<void> _attach(IdentityProof proof) async {
    while (true) {
      try {
        await _auth.attach(proof.token);
        break;
      } on ApiException catch (e) {
        if (!mounted) return;
        // Taken meanwhile by another account: the proof leads there now —
        // case 70's notice first when due, then « Ce compte existe déjà ».
        if (e.code == 'account_exists') {
          await _proved(IdentityProof({...proof.data, 'exists': true, 'passwordNotice': e.data['passwordNotice'] == true}));
          return;
        }
        if (e.statusCode < 500) {
          await MessageDialog.show(context, message: refusalText(_lang, e, proof: true));
          return;
        }
      } catch (_) {
        // No answer: it may have been done.
      }
      if (!mounted) return;
      // The same proof again: done already, it is a success (rule « Identité »).
      final again = await ConfirmDialog.show(
        context,
        title: _lang.t('identity.create'),
        message: _lang.t('email.network'),
        confirmLabel: _lang.t('exists.retry'),
        cancelLabel: _lang.t('common.cancel'),
      );
      if (again != true || !mounted) return;
    }
    if (!mounted) return;
    await MessageDialog.show(context, message: _lang.t('identity.created'));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final title = widget.intro ?? lang.t(widget.door == IdentityDoor.create ? 'identity.create' : 'identity.signIn');
    return PaperPage(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The app's back, where every screen has it (2.0.1, device test: Material's arrow was another, silent).
            TopBar(onBack: () => Navigator.of(context).maybePop(), title: ''),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 24),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: widget.intro == null ? AppFonts.pixel(fontSize: 18, color: AppColors.text) : AppFonts.dot(fontSize: 15, color: AppColors.text),
                    ),
                    const SizedBox(height: 32),
                    OAuthButtons(
                      windows: widget.windows,
                      onToken: _byProvider,
                      onError: (message) => MessageDialog.show(context, message: message),
                      trailing: [
                        AuthChoice(
                          key: const ValueKey('identity.email'),
                          icon: Icon(Icons.mail_outline, size: 18, color: Colors.black),
                          label: lang.t('welcome.email'),
                          onPressed: _byEmail,
                        ),
                      ],
                    ),
                    if (_otherDevice) ...[
                      const SizedBox(height: 20),
                      Text(lang.t('identity.otherDevice'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted)),
                    ],
                    if (widget.onLater != null) ...[
                      const SizedBox(height: 24),
                      Center(
                        child: PressScale(
                          onTap: () {
                            widget.onLater!();
                            Navigator.of(context).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(lang.t('invite.later'), style: AppFonts.dot(fontSize: 13, color: AppColors.textMuted)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// « Aucun compte trouvé avec cette identité. » (case 17): nothing is
/// attached without this second gesture.
class _NoAccountDialog extends StatelessWidget {
  final LanguageProvider lang;
  const _NoAccountDialog({required this.lang});

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PressScale(
            onTap: () => Navigator.of(context).pop(true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.btnAdd,
                border: Border.all(color: AppColors.btnAddBorder),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(lang.t('identity.none.create'), textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 12, color: AppColors.btnAddText)),
            ),
          ),
          const SizedBox(height: 12),
          PressScale(
            onTap: () => Navigator.of(context).pop(false),
            child: Text(lang.t('identity.none.other'), style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted)),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Text(lang.t('identity.none'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
      ),
    );
  }
}
