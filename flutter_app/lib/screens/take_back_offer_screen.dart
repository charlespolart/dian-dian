import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../providers/language_provider.dart';
import '../providers/premium_provider.dart';
import '../services/events_service.dart';
import '../services/offer_api.dart';
import '../theme/app_theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/message_dialog.dart';
import '../widgets/press_scale.dart';

/// The offer to take trackers back by the purchase (chantier 9, lot 4,
/// case 37): where they come from, how many, what a copy does, and the
/// trackers that bear a name the account has. « Reprendre mes trackers »
/// copies them (case 38, one request however many retries); « Non, Premium
/// seulement » copies nothing and keeps the offer for the settings (case 39).
class TakeBackOffer extends StatefulWidget {
  final Map<String, dynamic> offer;
  final OfferApi offers;
  final void Function(String event) track;

  const TakeBackOffer({super.key, required this.offer, required this.offers, required this.track});

  /// Shows the offer; true when the trackers were taken back.
  static Future<bool> show(BuildContext context, Map<String, dynamic> offer, {OfferApi? offers, void Function(String event)? track}) async {
    final api = offers ?? context.read<PremiumProvider>().offers;
    final record = track ?? (String e) => unawaited(EventsService().track(e));
    record('offer.shown');
    final taken = await showAppDialog<int>(context: context, builder: (_) => TakeBackOffer(offer: offer, offers: api, track: record));
    // 0: taken from another phone of the account meanwhile — nothing to say (review of lot 4, minor 11).
    if (taken == null || taken == 0 || !context.mounted) return false;
    final lang = context.read<LanguageProvider>();
    await MessageDialog.show(context, message: taken == 1 ? lang.t('offer.taken.one') : lang.t('offer.taken.other').replaceAll('{n}', '$taken'));
    return true;
  }

  @override
  State<TakeBackOffer> createState() => _TakeBackOfferState();
}

class _TakeBackOfferState extends State<TakeBackOffer> {
  /// One gesture, one request: a retry after a lost answer copies nothing twice.
  final String _requestId = const Uuid().v4();
  bool _busy = false;

  String _count(LanguageProvider lang, String key, int n) => n == 1 ? lang.t('$key.one') : lang.t('$key.other').replaceAll('{n}', '$n');

  Future<void> _take() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final taken = await widget.offers.takeBack(_requestId);
      widget.track('offer.accepted');
      if (mounted) Navigator.of(context).pop(taken);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      await MessageDialog.show(context, message: context.read<LanguageProvider>().t('email.network'));
    }
  }

  Future<void> _decline() async {
    if (_busy) return;
    setState(() => _busy = true);
    widget.track('offer.declined');
    try {
      await widget.offers.decline();
    } catch (_) {
      // Not said: the offer stays either way (case 39).
    }
    if (mounted) Navigator.of(context).pop();
  }

  Widget _button(String label, VoidCallback onTap, {required bool main}) => PressScale(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: main ? AppColors.btnAdd : AppColors.inputBg,
            border: Border.all(color: main ? AppColors.btnAddBorder : AppColors.inputBorder),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(label, textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 12, color: main ? AppColors.btnAddText : AppColors.textMuted)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final trackers = (widget.offer['trackers'] as num?)?.toInt() ?? 0;
    final points = (widget.offer['points'] as num?)?.toInt() ?? 0;
    final sameName = (widget.offer['sameName'] as num?)?.toInt() ?? 0;
    return AppDialog(
      footer: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _button(lang.t('offer.take'), _take, main: true),
            const SizedBox(height: 8),
            _button(lang.t('offer.decline'), _decline, main: false),
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(lang.t('offer.title'), textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 16, color: AppColors.title)),
            const SizedBox(height: 16),
            Text(lang.t('offer.from'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 14, color: AppColors.text)),
            const SizedBox(height: 8),
            Text('${_count(lang, 'offer.trackers', trackers)} · ${_count(lang, 'offer.points', points)}',
                textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 13, color: AppColors.text)),
            const SizedBox(height: 12),
            Text(lang.t('offer.question'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 14, color: AppColors.text)),
            if (sameName > 0) ...[
              const SizedBox(height: 8),
              Text(_count(lang, 'offer.sameName', sameName), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 13, color: AppColors.textMuted)),
            ],
          ],
        ),
      ),
    );
  }
}
