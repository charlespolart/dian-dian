import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/language_provider.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'app_dialog.dart';
import 'password_field.dart';
import 'press_scale.dart';
import 'refusal_text.dart';

/// A box that asks one thing — a 6-digit code, an address, a password —
/// and hands it to [submit] (chantier 9, lot 2): a refusal stays in the box,
/// said in the app's words; « Annuler » closes it with nothing done. True
/// once [submit] went through.
class AskDialog extends StatefulWidget {
  final String message;
  final AskKind kind;
  final String? label;
  final Future<void> Function(String value) submit;

  /// « Renvoyer le code », offered after 30 seconds (case 72).
  final Future<void> Function()? resend;
  final String? submitLabel;

  const AskDialog({super.key, required this.message, required this.kind, required this.submit, this.label, this.resend, this.submitLabel});

  static Future<bool> show(
    BuildContext context, {
    required String message,
    required AskKind kind,
    required Future<void> Function(String value) submit,
    String? label,
    Future<void> Function()? resend,
    String? submitLabel,
  }) async {
    final done = await showAppDialog<bool>(
      context: context,
      builder: (_) => AskDialog(message: message, kind: kind, submit: submit, label: label, resend: resend, submitLabel: submitLabel),
    );
    return done == true;
  }

  @override
  State<AskDialog> createState() => _AskDialogState();
}

enum AskKind { code, address, password, newPassword }

class _AskDialogState extends State<AskDialog> {
  final _field = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _canResend = false;
  Timer? _resendTimer;

  @override
  void initState() {
    super.initState();
    if (widget.resend != null) _startResendTimer();
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    _canResend = false;
    _resendTimer = Timer(const Duration(seconds: 30), () {
      if (mounted) setState(() => _canResend = true);
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _field.dispose();
    super.dispose();
  }

  Future<void> _go(Future<void> Function() action, {bool closes = false}) async {
    if (_busy) return;
    final lang = context.read<LanguageProvider>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (closes && mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = refusalText(lang, e));
    } catch (e) {
      if (mounted) setState(() => _error = lang.t('email.network'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final key = switch (widget.kind) {
      AskKind.code => 'code.field',
      AskKind.address => 'prompt.field',
      AskKind.password || AskKind.newPassword => 'password.field',
    };
    final field = widget.kind == AskKind.password || widget.kind == AskKind.newPassword
        ? PasswordField(
            key: ValueKey(key),
            controller: _field,
            labelText: widget.label ?? lang.t('email.password'),
            autofillHints: [widget.kind == AskKind.newPassword ? AutofillHints.newPassword : AutofillHints.password],
          )
        : TextField(
            key: ValueKey(key),
            controller: _field,
            keyboardType: widget.kind == AskKind.code ? TextInputType.number : TextInputType.emailAddress,
            autofillHints: widget.kind == AskKind.code ? const [AutofillHints.oneTimeCode] : const [AutofillHints.email],
            autocorrect: false,
            enableSuggestions: false,
            maxLength: widget.kind == AskKind.code ? 6 : null,
            style: AppFonts.dot(fontSize: 14, color: AppColors.inputText),
            decoration: InputDecoration(
              labelText: widget.label ?? lang.t(widget.kind == AskKind.code ? 'email.code' : 'email.address'),
              counterText: '',
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
          );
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
            onTap: _busy ? null : () => _go(() => widget.submit(_field.text.trim()), closes: true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.btnAdd,
                border: Border.all(color: AppColors.btnAddBorder),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(widget.submitLabel ?? lang.t('email.continue'), style: AppFonts.pixel(fontSize: 12, color: AppColors.btnAddText)),
            ),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.message, textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
            if (widget.kind == AskKind.code) ...[
              const SizedBox(height: 6),
              Text(lang.t('email.spam'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted)),
            ],
            const SizedBox(height: 12),
            field,
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error!, textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 12, color: AppColors.btnResetText)),
              ),
            if (_canResend && widget.resend != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: PressScale(
                  onTap: _busy
                      ? null
                      : () => _go(() async {
                            await widget.resend!();
                            _startResendTimer();
                          }),
                  child: Text(lang.t('email.resend'), style: AppFonts.dot(fontSize: 12, color: AppColors.accent)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
