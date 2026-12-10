import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/stats.dart';
import '../data/stats_cards.dart';
import '../data/stats_phrases.dart';
import '../data/stats_summary.dart';
import '../models/page_model.dart';
import '../providers/cells_provider.dart';
import '../providers/language_provider.dart';
import '../providers/legends_provider.dart';
import '../providers/pages_provider.dart';
import '../providers/premium_provider.dart';
import '../screens/stats_screen.dart';
import '../services/events_service.dart';
import '../theme/app_theme.dart';
import 'app_dialog.dart';
import 'paywall_dialog.dart';
import 'press_scale.dart';

/// « Mes stats » (Charles, 2026-12-10), in place of the global stats that
/// counted days their own way: each tracker in the list's order, its name
/// and one sentence of its own Stats page ([headline]); a tap opens that
/// page. A locked tracker (free, beyond three) shows its lock and opens its
/// wall; a free account ends on « Voir toutes mes stats », the
/// `global_stats` wall (its event unchanged).
class StatsSummaryDialog extends StatefulWidget {
  const StatsSummaryDialog({super.key, required this.year, required this.onOpenTracker, this.now = DateTime.now});

  /// The year shown on the list.
  final int year;

  /// Opens [page] on the days its Stats page handed back (« Voir ces jours
  /// dans la grille › »), the summary closed.
  final void Function(PageModel page, GridHighlight highlight) onOpenTracker;

  /// Today (tests).
  final DateTime Function() now;

  /// Where the events go — a test's list in the tests.
  @visibleForTesting
  static Future<void> Function(String name) track = defaultTrack;
  static Future<void> defaultTrack(String name) => EventsService().track(name);

  static Future<void> show(BuildContext context, {required int year, required void Function(PageModel page, GridHighlight highlight) onOpenTracker, DateTime Function() now = DateTime.now}) {
    unawaited(track('stats_summary.opened.${context.read<PremiumProvider>().isPremium ? 'premium' : 'free'}'));
    return showAppDialog(context: context, builder: (_) => StatsSummaryDialog(year: year, onOpenTracker: onOpenTracker, now: now));
  }

  @override
  State<StatsSummaryDialog> createState() => _StatsSummaryDialogState();
}

class _StatsSummaryDialogState extends State<StatsSummaryDialog> {
  /// The phone's preferences, for each page's gaps counted back (« Le
  /// compter »): the rows wait for them, so a sentence never changes under
  /// the eyes.
  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    unawaited(SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _prefs = p);
    }));
  }

  Future<void> _open(PageModel page) async {
    final highlight = await StatsScreen.open(context, pageId: page.id, year: widget.year, now: widget.now);
    if (!mounted) return;
    // « Le compter » on the page changed only the phone's preferences: read
    // them again, so the row says what the page said (review, 2026-12-10).
    setState(() {});
    if (highlight == null) return;
    Navigator.of(context).pop();
    widget.onOpenTracker(page, highlight);
  }

  /// [page]'s line: what its Stats page says first, or that nothing is
  /// noted yet. A free account's figures need no extras.
  Headline _line(PageModel page, LegendsProvider legends, CellsProvider cells, bool premium, StatsWords words, SharedPreferences prefs) {
    final t = TrackerDays.of(page: page, legends: legends.legendsFor(page.id), cellsByYear: cells.yearsOf(page.id), today: widget.now());
    if (t.colouredDays.isEmpty) return (text: words.t('statsSummary.empty'), note: null);
    final counted = StatsScreen.countedOf(prefs, page.id);
    final extras = premium ? extrasOf(t, year: widget.year, counted: counted) : StatsExtras.none;
    return headline(t, year: widget.year, premium: premium, words: words, extras: extras, counted: counted);
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final pages = [...context.watch<PagesProvider>().pages]..sort((a, b) => a.position.compareTo(b.position));
    final legends = context.watch<LegendsProvider>();
    final cells = context.watch<CellsProvider>();
    final premium = context.watch<PremiumProvider>();
    final locked = premium.lockedTrackerIds(pages);
    final words = StatsWords(lang.lang);
    final prefs = _prefs;
    return AppDialog(
      maxWidth: 420,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!premium.isPremium) ...[
            PressScale(
              key: const Key('statsSummary.seeAll'),
              behavior: HitTestBehavior.opaque,
              onTap: () => PaywallDialog.show(context, wall: Wall.globalStats),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(8)),
                child: Text(lang.t('statsPage.seeAll'), style: AppFonts.pixel(fontSize: 11, color: Colors.white)),
              ),
            ),
            const SizedBox(height: 4),
          ],
          DialogTextButton(label: lang.t('settings.back'), onTap: () => Navigator.of(context).pop()),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(lang.t('statsSummary.title'), textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 16, color: AppColors.title)),
            const SizedBox(height: 8),
            if (prefs != null)
              for (final (i, page) in pages.indexed) ...[
                if (i > 0) Container(height: 1, color: AppColors.shellBorder),
                _row(page, locked.contains(page.id) ? null : _line(page, legends, cells, premium.isPremium, words, prefs), lang),
              ],
          ],
        ),
      ),
    );
  }

  /// One tracker: its name on one line, its sentence under it (and its
  /// note, smaller); a locked one, its lock instead. One button for a
  /// screen reader.
  Widget _row(PageModel page, Headline? line, LanguageProvider lang) {
    final isLocked = line == null;
    return MergeSemantics(
      key: Key('statsSummary.row.${page.id}'),
      child: Semantics(
        button: true,
        child: PressScale(
          behavior: HitTestBehavior.opaque,
          onTap: () => isLocked ? PaywallDialog.show(context, wall: Wall.lockedTracker) : _open(page),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(page.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppFonts.pixel(fontSize: 11, color: AppColors.title)),
                      if (line != null) ...[
                        const SizedBox(height: 4),
                        Text(line.text, style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
                        if (line.note case final note?) ...[
                          const SizedBox(height: 4),
                          Text(note, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted)),
                        ],
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                isLocked
                    ? Icon(Icons.lock_outline, size: 18, color: AppColors.accent, semanticLabel: lang.t('statsSummary.locked'))
                    : Icon(Icons.chevron_right, size: 20, color: AppColors.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
