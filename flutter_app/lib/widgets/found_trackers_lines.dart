import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/found_keys.dart';
import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import 'press_scale.dart';
import 'session_dialogs.dart';

/// What the welcome screen found on the phone, above its four buttons
/// (chantier 9, lot 5, case 80): one line per key, in the spec's words, and
/// « Les retrouver ici ». Finding a key never enters by itself (principle
/// 7): the server is asked what each is worth, nothing is opened until the
/// person asks. An end that is final is said again here (case 55).
class FoundTrackersLines extends StatefulWidget {
  const FoundTrackersLines({super.key});

  @override
  State<FoundTrackersLines> createState() => _FoundTrackersLinesState();
}

class _FoundTrackersLinesState extends State<FoundTrackersLines> {
  List<FoundAccount>? _found;
  String _asked = '';
  bool _busy = false;
  String? _error;

  /// The keys as last looked at: asked again only when they change.
  static String _signature(AuthProvider auth) => auth.foundKeys.map((k) => '${k.userId}:${k.device}:${k.synced}').join(',');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.watch<AuthProvider>();
    final signature = _signature(auth);
    if (signature == _asked) return;
    _asked = signature;
    if (auth.foundKeys.isEmpty) {
      _found = null;
      return;
    }
    unawaited(_look(auth, signature));
  }

  Future<void> _look(AuthProvider auth, String signature) async {
    final found = await auth.peekFound();
    if (!mounted || signature != _asked) return;
    setState(() => _found = found);
  }

  /// « Continuer sans compte avec les trackers de cet appareil » (case 55).
  Future<void> _apart() async {
    if (_busy) return;
    final lang = context.read<LanguageProvider>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthProvider>().continueWithCopy();
    } catch (_) {
      if (mounted) setState(() => _error = lang.t('email.network'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(FoundAccount account) async {
    if (_busy) return;
    final lang = context.read<LanguageProvider>();
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = context.read<AuthProvider>();
    try {
      await auth.enterFound(account);
    } on ApiException catch (e) {
      // A refusal is not a missing network (review of lot 5, M4). Too many
      // tries: said as such. Anything else: what the key is worth changed
      // since the screen looked — it looks again, and its line says it.
      if (!mounted) return;
      if (e.statusCode == 429 || e.statusCode >= 500) {
        setState(() => _error = lang.t('email.network'));
      } else {
        await _look(auth, _asked);
      }
    } catch (_) {
      if (mounted) setState(() => _error = lang.t('found.offline'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final auth = context.watch<AuthProvider>();
    final now = DateTime.now();
    final lines = [
      for (final a in _found ?? const <FoundAccount>[]) ?foundLine(a, t: lang.t, now: now, date: lang.shortDate),
    ];
    final ended = auth.sessionEnded;
    // A copy erased because its data had been deleted on request (case 86),
    // not said yet by a session closing: said here, once.
    if (ended == SessionEnd.copyDeleted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && auth.takeCopyDeleted()) SessionDialogs.sessionEnded(context, SessionEnd.copyDeleted, pending: 0, deletedAt: auth.copyDeletedAt);
      });
    }
    final endedText = ended == null || !ended.isFinal
        ? null
        : switch (ended) {
            SessionEnd.merged => lang.t('session.merged.title'),
            SessionEnd.notFound => lang.t('session.notFound.body'),
            SessionEnd.copyOfAccount => lang.t('copy.ofAccount'),
            _ => lang.t('session.identityAdded.title'),
          };
    if (lines.isEmpty && endedText == null) return const SizedBox.shrink();
    final text = AppFonts.dot(fontSize: 13, color: AppColors.text);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (endedText != null)
            _box(Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(endedText, key: const ValueKey('welcome.ended'), style: text),
                // Case 55: signing in is the four buttons below; or going on
                // apart with what this phone has.
                if (auth.canContinueApart) ...[
                  const SizedBox(height: 10),
                  PressScale(
                    onTap: _busy ? null : _apart,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                      decoration: BoxDecoration(
                        color: AppColors.inputBg,
                        border: Border.all(color: AppColors.inputBorder),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Center(child: Text(lang.t('session.identityAdded.apart'), textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 11, color: AppColors.text))),
                    ),
                  ),
                ],
              ],
            )),
          for (final line in lines)
            _box(Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(line.message, style: text),
                if (line.canOpen) ...[
                  const SizedBox(height: 10),
                  PressScale(
                    onTap: _busy ? null : () => _open(line.account),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(6)),
                      child: Center(child: Text(lang.t('found.open'), style: AppFonts.pixel(fontSize: 12, color: Colors.white))),
                    ),
                  ),
                ],
              ],
            )),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(_error!, key: const ValueKey('found.error'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 12, color: AppColors.btnResetText)),
            ),
        ],
      ),
    );
  }

  Widget _box(Widget child) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.shell,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.shellBorder),
        ),
        child: child,
      );
}
