import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/language_provider.dart';
import '../providers/premium_provider.dart';
import '../screens/take_back_offer_screen.dart';
import '../theme/app_theme.dart';
import 'press_scale.dart';

/// The settings' line of an offer to take trackers back (chantier 9, lot 4,
/// case 39): « Des trackers d'un autre téléphone sont liés à votre achat ·
/// Les reprendre », with its date once the purchase is over; it opens the
/// offer. When the origin got an identity, the line is replaced once by
/// « Les trackers liés à votre achat sont maintenant dans un compte Dian
/// Dian. Connectez-vous-y pour les retrouver. » Nothing when there is no
/// offer, or offline.
class OfferLine extends StatefulWidget {
  const OfferLine({super.key});

  @override
  State<OfferLine> createState() => _OfferLineState();
}

class _OfferLineState extends State<OfferLine> {
  Map<String, dynamic>? _available;
  bool _moved = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final offers = context.read<PremiumProvider>().offers;
    try {
      final answer = await offers.offer();
      if (!mounted) return;
      setState(() {
        _available = answer['available'] is Map ? Map<String, dynamic>.from(answer['available'] as Map) : null;
        _moved = answer['movedToAccount'] == true;
      });
      // Said once: the server forgets those offers now.
      if (_moved) unawaited(offers.seenMoved().catchError((Object _) {}));
    } catch (_) {
      // Offline: no line this time.
    }
  }

  Future<void> _open() async {
    final offer = _available;
    if (offer == null) return;
    await TakeBackOffer.show(context, offer);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final available = _available;
    final style = AppFonts.dot(fontSize: 13, color: AppColors.text);
    final deadline = available != null && available['deadline'] is String ? DateTime.tryParse(available['deadline'] as String)?.toLocal() : null;
    // Both can be true: one origin got an account, another still offers (review of lot 4, minor 6).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_moved) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(lang.t('offer.moved'), style: style)),
        if (available != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: PressScale(
              behavior: HitTestBehavior.opaque,
              onTap: _open,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(lang.t('offer.line'), style: style),
                  if (deadline != null)
                    Text(lang.t('offer.line.deadline').replaceAll('{date}', lang.shortDate(deadline)), style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
