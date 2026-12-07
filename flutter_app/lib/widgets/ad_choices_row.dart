import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/language_provider.dart';
import '../providers/premium_provider.dart';
import '../services/ad_consent.dart';
import 'message_dialog.dart';

/// « Choix publicitaires » (chantier 11): Google's form of the consent
/// choices, offered only to a free account and only where Google requires
/// a way back on the choice. Opening the settings asks Google once —
/// never for a Premium account, never before its state is known — so that
/// the row is right before any banner was shown. [tile] draws it as the
/// settings draw their links.
class AdChoicesRow extends StatefulWidget {
  const AdChoicesRow({super.key, required this.tile});

  final Widget Function(String label, VoidCallback onTap) tile;

  @override
  State<AdChoicesRow> createState() => _AdChoicesRowState();
}

class _AdChoicesRowState extends State<AdChoicesRow> {
  bool _asked = false;
  /// Google's form is opening or open: a second tap waits (review, m5).
  bool _opening = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final premium = context.watch<PremiumProvider>();
    // No ads on the web: nothing to ask (review, m4).
    if (!kIsWeb && !_asked && premium.premiumKnown && !premium.isPremium) {
      _asked = true;
      AdConsent().checkChoices();
    }
  }

  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    try {
      if (await AdConsent().openChoices() || !mounted) return;
      await MessageDialog.show(context, message: context.read<LanguageProvider>().t('email.network'));
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final premium = context.watch<PremiumProvider>();
    if (kIsWeb || !premium.premiumKnown || premium.isPremium) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: AdConsent().choicesRequired,
      builder: (context, required, _) =>
          required ? widget.tile(context.read<LanguageProvider>().t('settings.adChoices'), _open) : const SizedBox.shrink(),
    );
  }
}
