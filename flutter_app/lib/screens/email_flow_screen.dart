import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/edge_scroll.dart';
import '../widgets/language_dropdown.dart';
import '../widgets/message_dialog.dart';
import '../widgets/password_field.dart';
import '../widgets/password_notice_dialog.dart';
import '../widgets/press_scale.dart';
import '../widgets/refusal_text.dart';
import '../widgets/top_bar.dart';

/// « Continuer avec un e-mail » (chantier 9, lot 2, cases 70 to 76): one
/// path for creating an account and signing in. The address, then the code
/// sent to it, then in — told first when the account was just created, or
/// when an account of today also has a password. « Utiliser mon mot de
/// passe » signs in by password; from there, « Mot de passe oublié » sends a
/// code, signs in, then offers a new password, which can be skipped.
class EmailFlowScreen extends StatefulWidget {
  /// Back to the welcome screen.
  final VoidCallback onBack;

  const EmailFlowScreen({super.key, required this.onBack});

  @override
  State<EmailFlowScreen> createState() => _EmailFlowScreenState();
}

enum _Step { address, code, password, newPassword }

class _EmailFlowScreenState extends State<EmailFlowScreen> {
  static const _resendAfter = Duration(seconds: 30);

  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _newPassword = TextEditingController();

  _Step _step = _Step.address;
  bool _busy = false;
  String? _error;

  /// The code screen's request number: the same for every retry of it, so
  /// that a lost answer gets the same answer (case 22).
  String _requestId = const Uuid().v4();

  /// « Mot de passe oublié »: after the code, a new password is offered.
  bool _forgot = false;
  CodeSignIn? _signedIn;
  bool _canResend = false;
  Timer? _resendTimer;

  /// The app opened on the code's session (else, leaving drops it).
  bool _entered = false;
  late final AuthProvider _authRef = context.read<AuthProvider>();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _authRef; // kept for dispose, where providers can no longer be read
  }

  @override
  void dispose() {
    if (_signedIn != null && !_entered) _authRef.abandonCode();
    _resendTimer?.cancel();
    for (final c in [_email, _code, _password, _newPassword]) {
      c.dispose();
    }
    super.dispose();
  }

  LanguageProvider get _lang => context.read<LanguageProvider>();
  AuthProvider get _auth => context.read<AuthProvider>();
  String get _address => _email.text.trim();

  void _go(_Step step) => setState(() {
        _step = step;
        _error = null;
        // Back at the address, a code is a plain sign-in again (review, M7).
        if (step == _Step.address) _forgot = false;
      });

  /// The system back and the arrow: a step back, then the welcome screen.
  void _back() {
    switch (_step) {
      case _Step.code:
      case _Step.password:
        _resendTimer?.cancel();
        _go(_Step.address);
      case _Step.newPassword:
        _enter(); // skipping the offer: in, as « Plus tard »
      case _Step.address:
        widget.onBack();
    }
  }

  /// Runs [action] with the screen busy; a refusal or a lost network shows
  /// its message in the app's words.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = _refusal(e));
    } on ApiUnreachable {
      if (mounted) setState(() => _error = _lang.t('email.network'));
    } catch (e) {
      // No answer (no network, timeout, a reset connection).
      if (mounted) setState(() => _error = _lang.t('email.network'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _refusal(ApiException e) => refusalText(_lang, e);

  bool _validAddress() {
    if (isValidEmail(_address)) return true;
    setState(() => _error = _lang.t('auth.invalidEmail'));
    return false;
  }

  Future<void> _sendCode() async {
    if (!_validAddress()) return;
    await _run(() async {
      await _auth.requestCode(_address);
      _code.clear();
      _requestId = const Uuid().v4();
      _resendTimer?.cancel();
      _canResend = false;
      _resendTimer = Timer(_resendAfter, () {
        if (mounted) setState(() => _canResend = true);
      });
      _go(_Step.code);
    });
  }

  Future<void> _verify() async {
    // Through already: a second tap sends nothing (review, M15).
    if (_signedIn != null) return;
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = _lang.t('email.wrongCode'));
      return;
    }
    CodeSignIn? signIn;
    await _run(() async {
      signIn = await _auth.verifyCode(email: _address, code: code, requestId: _requestId);
    });
    // Told outside the busy state: the screen waits on the person, not the server.
    if (signIn == null || !mounted) return;
    _signedIn = signIn;
    await _afterCode(signIn!);
  }

  /// What the code found is told before the app opens (case 70); then the
  /// new password of « Mot de passe oublié » is offered (case 74).
  Future<void> _afterCode(CodeSignIn signIn) async {
    if (!mounted) return;
    final lang = _lang;
    if (signIn.created) {
      await MessageDialog.show(context, message: lang.t('email.created').replaceAll('{email}', _address));
    }
    if (signIn.passwordNotice && mounted) await PasswordNoticeDialog.settle(context, address: _address);
    if (!mounted) return;
    if (_forgot) {
      _go(_Step.newPassword);
    } else {
      await _enter();
    }
  }

  Future<void> _enter() async {
    final signIn = _signedIn;
    if (signIn == null || _entered) return;
    _entered = true;
    try {
      await _auth.enter(signIn);
    } catch (_) {
      _entered = false; // not entered (the keychain refused): the person may try again
      rethrow;
    }
  }

  Future<void> _saveNewPassword() async {
    await _run(() async {
      await _auth.setPassword(_newPassword.text);
      await _enter();
    });
  }

  Future<void> _signInWithPassword() async {
    if (!_validAddress() || _password.text.isEmpty) return;
    await _run(() => _auth.login(_address, _password.text));
  }

  Future<void> _forgotPassword() async {
    _forgot = true;
    await _sendCode();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false, // the scroll runs to the edge (edgeScrollPadding)
          child: Stack(
            children: [
              // The app's back, where a top bar has it (2.0.0, device test: Material's arrow was another, silent).
              Positioned(top: 2, left: 12, child: BackChevron(onTap: _back)),
              Positioned(top: 8, right: 16, child: LanguageDropdown(lang: lang)),
              Center(
                child: SingleChildScrollView(
                  padding: edgeScrollPadding(context, const EdgeInsets.symmetric(horizontal: 24, vertical: 56)),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: AppColors.shell,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.shellBorder),
                      ),
                      child: AutofillGroup(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(lang.t('email.title'), textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 16, color: AppColors.title)),
                            const SizedBox(height: 20),
                            ..._stepContent(lang),
                            if (_error != null)
                              Padding(
                                key: const ValueKey('email.error'),
                                padding: const EdgeInsets.only(top: 12),
                                child: Text(_error!, textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 12, color: AppColors.btnResetText)),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _stepContent(LanguageProvider lang) {
    switch (_step) {
      case _Step.address:
        return [
          _field(key: 'email.address', controller: _email, label: lang.t('email.address'), email: true, onSubmitted: _sendCode),
          const SizedBox(height: 16),
          _button(lang.t('email.sendCode'), _sendCode),
          const SizedBox(height: 16),
          _link(lang.t('email.usePassword'), () => _go(_Step.password)),
        ];
      case _Step.code:
        return [
          Text(lang.t('email.sent').replaceAll('{email}', _address), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
          const SizedBox(height: 6),
          Text(lang.t('email.spam'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted)),
          const SizedBox(height: 16),
          _field(key: 'email.code', controller: _code, label: lang.t('email.code'), digits: true, onSubmitted: _verify),
          const SizedBox(height: 16),
          _button(lang.t('email.continue'), _verify),
          const SizedBox(height: 16),
          if (_canResend) ...[_link(lang.t('email.resend'), _sendCode), const SizedBox(height: 10)],
          _link(lang.t('email.changeAddress'), () => _go(_Step.address)),
        ];
      case _Step.password:
        return [
          _field(key: 'email.address', controller: _email, label: lang.t('email.address'), email: true),
          const SizedBox(height: 12),
          PasswordField(
            key: const ValueKey('email.password'),
            controller: _password,
            labelText: lang.t('email.password'),
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _signInWithPassword(),
          ),
          const SizedBox(height: 16),
          _button(lang.t('email.signIn'), _signInWithPassword),
          const SizedBox(height: 16),
          _link(lang.t('email.forgot'), _forgotPassword),
        ];
      case _Step.newPassword:
        return [
          Text(lang.t('email.newPassword.title'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
          const SizedBox(height: 16),
          PasswordField(
            key: const ValueKey('email.newPassword'),
            controller: _newPassword,
            labelText: lang.t('email.newPassword.field'),
            autofillHints: const [AutofillHints.newPassword],
            onSubmitted: (_) => _saveNewPassword(),
          ),
          const SizedBox(height: 16),
          _button(lang.t('email.newPassword.save'), _saveNewPassword),
          const SizedBox(height: 16),
          _link(lang.t('email.later'), _enter),
        ];
    }
  }

  Widget _field({
    required String key,
    required TextEditingController controller,
    required String label,
    bool email = false,
    bool digits = false,
    VoidCallback? onSubmitted,
  }) {
    return TextField(
      key: ValueKey(key),
      controller: controller,
      keyboardType: digits ? TextInputType.number : (email ? TextInputType.emailAddress : TextInputType.text),
      autofillHints: digits ? const [AutofillHints.oneTimeCode] : (email ? const [AutofillHints.email, AutofillHints.username] : null),
      autocorrect: false,
      enableSuggestions: false,
      maxLength: digits ? 6 : null,
      style: AppFonts.dot(fontSize: 14, color: AppColors.inputText),
      onSubmitted: onSubmitted == null ? null : (_) => onSubmitted(),
      decoration: InputDecoration(
        labelText: label,
        counterText: '',
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    );
  }

  Widget _button(String label, VoidCallback onTap) {
    return PressScale(
      onTap: _busy ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.btnAdd,
          border: Border.all(color: AppColors.btnAddBorder),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Center(
          child: _busy
              ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.btnAddText))
              : Text(label, style: AppFonts.pixel(fontSize: 13, color: AppColors.btnAddText)),
        ),
      ),
    );
  }

  Widget _link(String label, VoidCallback onTap) {
    return PressScale(
      onTap: _busy ? null : onTap,
      child: Text(label, textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 13, color: AppColors.accent)),
    );
  }
}
