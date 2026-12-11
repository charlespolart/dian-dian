import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/stats.dart';
import '../data/stats_cards.dart';
import '../data/stats_phrases.dart';
import '../data/upsell.dart';
import '../providers/language_provider.dart';
import '../theme/app_theme.dart';
import 'app_dialog.dart';
import 'paywall_dialog.dart';
import 'press_scale.dart';
import 'stats_card.dart';

/// The wall the pop-up's button opens: one per reason, so that a purchase
/// is tied to the pop-up that led to it (`purchase.upsell_<reason>.…`).
Wall forUpsell(UpsellDue due) => switch (due) {
      UpsellTrackers() => Wall.upsellTrackers,
      UpsellStatsReady() => Wall.upsellStatsReady,
      UpsellLink() => Wall.upsellLinkFound,
      UpsellYearEnd() => Wall.upsellYearEnd,
    };

/// What the pop-up says: its title, its first line, and the line under it
/// (under its card for a stat ready; a link's days in common).
({String title, String lead, String? after}) upsellWords(UpsellDue due, StatsWords words) {
  String fill(String key, Map<String, Object> values) {
    var s = words.t(key);
    values.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    return s;
  }

  return switch (due) {
    UpsellTrackers(:final count, :final locked) => (
        title: words.t('premium.feature.trackers'),
        lead: switch (locked) {
          0 => fill('upsell.trackers.body', {'n': count}),
          1 => fill('upsell.trackers.bodyLocked1', {'n': count}),
          _ => fill('upsell.trackers.bodyLocked', {'n': count, 'm': locked}),
        },
        after: null,
      ),
    UpsellStatsReady(:final t, :final card) => switch (card == CardId.monthLevel ? monthLevel(t, year: t.today.year) : null) {
        // As the mockup: « Votre nuit moyenne de septembre est prête. », then
        // what Premium gives every month.
        final l? => (
            title: fill('upsell.statsReady.title', {'tracker': t.page.title}),
            lead: fill('upsell.statsReady.monthLevel.${chartsInHours(t) ? 'night' : 'level'}', {'of': words.ofMonth(l.month)}),
            after: words.t('upsell.statsReady.after.monthLevel.${chartsInHours(t) ? 'night' : 'level'}'),
          ),
        _ => (
            title: fill('upsell.statsReady.title', {'tracker': t.page.title}),
            lead: fill('upsell.statsReady.body', {'card': words.cardTitle(t, card)}),
            after: fill('upsell.statsReady.after', {'tracker': t.page.title}),
          ),
      },
    UpsellLink(:final link) => (
        title: words.t('upsell.link.title'),
        lead: fill('upsell.link.body', {'a': link.condition.t.page.title, 'b': link.outcome.t.page.title}),
        after: fill('upsell.link.after', {'n': link.common}),
      ),
    UpsellYearEnd(:final year, :final days) => (
        title: fill('upsell.yearEnd.title', {'y': year}),
        lead: fill('upsell.yearEnd.body', {'y': year, 'n': days}),
        after: null,
      ),
  };
}

/// The stat the pop-up shows, on the person's own days: the card as the
/// paywall's strip draws it — nothing to tap, no progress line (dueUpsell
/// never proposes one that would draw it).
Widget? upsellCard(UpsellDue due, StatsWords words) => switch (due) {
      UpsellStatsReady(:final t, :final card) => statsCard(t: t, year: t.today.year, id: card, words: words, compact: true, gauge: true),
      _ => null,
    };

/// What the paywall opened from the pop-up shows above its benefits: the
/// card itself for a stat ready, the pop-up's first line otherwise.
Widget upsellHeader(UpsellDue due, StatsWords words) =>
    upsellCard(due, words) ?? Text(upsellWords(due, words).lead, textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 13, color: AppColors.text));

/// The occasional Premium pop-up (chantier 6, spec « La pop-up »): its
/// reason, the person's own data where there is some, « Essayer N jours
/// gratuits » when the store offers a trial (« Découvrir » otherwise), and
/// « Plus tard ».
class UpsellDialog extends StatelessWidget {
  const UpsellDialog({super.key, required this.due, this.trialDays});

  final UpsellDue due;

  /// The trial's days the store offers this person; null: none or unknown.
  final int? trialDays;

  static Route<bool>? _open;
  static bool _takenAway = false;

  /// True: the button; false: « Plus tard », the barrier, back; null: taken
  /// away by [dismiss] (the session ended) — nothing to answer.
  static Future<bool?> show(BuildContext context, UpsellDue due, {int? trialDays}) async {
    _takenAway = false;
    final answer = await showAppDialog<bool>(
      context: context,
      builder: (_) => UpsellDialog(due: due, trialDays: trialDays),
      onRoute: (route) => _open = route,
    );
    _open = null;
    return _takenAway ? null : answer ?? false;
  }

  /// The pop-up, then on its button the paywall of its own wall, the
  /// pop-up's line (its card for a stat ready) above the benefits.
  static Future<bool?> showThenWall(BuildContext context, UpsellDue due, {int? trialDays}) async {
    final answer = await show(context, due, trialDays: trialDays);
    if (answer == true && context.mounted) {
      final words = StatsWords(context.read<LanguageProvider>().lang);
      unawaited(PaywallDialog.show(context, wall: forUpsell(due), header: upsellHeader(due, words)));
    }
    return answer;
  }

  /// The session ended, or the account changed: the pop-up goes.
  static void dismiss() {
    final route = _open;
    if (route == null || !route.isActive) return;
    _takenAway = true;
    route.navigator?.removeRoute(route);
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<LanguageProvider>();
    final words = StatsWords(lang.lang);
    final said = upsellWords(due, words);
    final card = upsellCard(due, words);
    final days = trialDays;
    final button = days != null && days >= 2 ? lang.t('upsell.try').replaceAll('{days}', '$days') : lang.t('upsell.discover');
    // Drawn as the mockup of 2026-11-24 (histoire 9): a small title, the news
    // in large words, the card, a full-width accent button, « Plus tard ».
    return AppDialog(
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            excludeSemantics: true,
            label: button,
            onTap: () => Navigator.of(context).pop(true),
            child: PressScale(
              onTap: () => Navigator.of(context).pop(true),
              child: Container(
                key: const Key('upsell.button'),
                constraints: const BoxConstraints(minHeight: 46),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(12)),
                child: Text(button, textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 13, color: Colors.white)),
              ),
            ),
          ),
          Center(
            child: Semantics(
              button: true,
              excludeSemantics: true,
              label: lang.t('upsell.later'),
              onTap: () => Navigator.of(context).pop(false),
              child: WordButton(
                label: lang.t('upsell.later'),
                onTap: () => Navigator.of(context).pop(false),
                style: AppFonts.dot(fontSize: 13, color: AppColors.textMuted),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
            ),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(said.title, textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 11, color: AppColors.title)),
            ),
            const SizedBox(height: 12),
            Text(said.lead, textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 16, color: AppColors.text)),
            if (card != null) ...[const SizedBox(height: 12), card],
            if (said.after case final after?) ...[
              const SizedBox(height: 12),
              Text(after, textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 12.5, color: AppColors.text)),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
