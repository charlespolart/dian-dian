import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/stats.dart';
import '../data/stats_cards.dart';
import '../data/stats_phrases.dart';
import '../data/stats_summary.dart';
import '../models/page_model.dart';
import '../models/year_cells.dart';
import '../providers/cells_provider.dart';
import '../providers/language_provider.dart';
import '../providers/legends_provider.dart';
import '../providers/pages_provider.dart';
import '../providers/premium_provider.dart';
import '../services/events_service.dart';
import '../theme/app_theme.dart';
import '../widgets/edge_scroll.dart';
import '../widgets/dotted_background.dart';
import '../widgets/paywall_dialog.dart';
import '../widgets/press_scale.dart';
import '../widgets/top_bar.dart';
import 'stats_screen.dart';

/// « Mes stats » (Charles, 2026-12-10), in place of the global stats that
/// counted days their own way; a page like the Stats page (a card per
/// tracker), the dialog's text list having been judged ugly. Each tracker in
/// the list's order: its name, its last seven days in their colours, and one
/// sentence of its own Stats page ([headline]); a tap opens that page. A
/// locked tracker (free, beyond three) shows only its name and its lock, and
/// opens its wall; a free account ends on « Voir toutes mes stats », the
/// `global_stats` wall (its event unchanged).
class StatsSummaryScreen extends StatefulWidget {
  const StatsSummaryScreen({super.key, required this.year, required this.onOpenTracker, this.now = DateTime.now});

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

  static Future<void> open(BuildContext context, {required int year, required void Function(PageModel page, GridHighlight highlight) onOpenTracker, DateTime Function() now = DateTime.now}) {
    unawaited(track('stats_summary.opened.${context.read<PremiumProvider>().isPremium ? 'premium' : 'free'}'));
    return Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StatsSummaryScreen(year: year, onOpenTracker: onOpenTracker, now: now)));
  }

  @override
  State<StatsSummaryScreen> createState() => _StatsSummaryScreenState();
}

class _StatsSummaryScreenState extends State<StatsSummaryScreen> {
  /// The phone's preferences, for each page's gaps counted back (« Le
  /// compter »): the cards wait for them, so a sentence never changes under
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
    // them again, so the card says what the page said (review, 2026-12-10).
    setState(() {});
    if (highlight == null) return;
    Navigator.of(context).pop();
    widget.onOpenTracker(page, highlight);
  }

  /// The day the cards' seven days end on: today, or a past year's
  /// 31 December.
  DateTime get _lastDay {
    final now = widget.now();
    return widget.year < now.year ? DateTime(widget.year, 12, 31) : DateTime(now.year, now.month, now.day);
  }

  /// [page]'s line: what its Stats page says first; null: nothing noted
  /// yet. A free account's figures need no extras.
  Headline? _line(PageModel page, LegendsProvider legends, CellsProvider cells, bool premium, StatsWords words, SharedPreferences prefs) {
    final t = TrackerDays.of(page: page, legends: legends.legendsFor(page.id), cellsByYear: cells.yearsOf(page.id), today: widget.now());
    if (t.colouredDays.isEmpty) return null;
    final counted = StatsScreen.countedOf(prefs, page.id);
    final extras = premium ? extrasOf(t, year: widget.year, counted: counted) : StatsExtras.none;
    return headline(t, year: widget.year, premium: premium, words: words, extras: extras, counted: counted);
  }

  /// [page]'s last seven days, the oldest first: each day's colour, null when
  /// not noted.
  List<Color?> _week(Map<int, YearCells> years) {
    final last = _lastDay;
    Color? at(DateTime d) => switch (years[d.year]?.get(d.month, d.day)?.color) {
          final c? => _colorOf(c),
          null => null,
        };
    return [for (var i = 6; i >= 0; i--) at(DateTime(last.year, last.month, last.day - i))];
  }

  /// The initials of the seven days [_week] shows, the oldest first.
  List<String> _letters(LanguageProvider lang) {
    final names = lang.t('statsPage.weekdays').split(',');
    final last = _lastDay;
    return [for (var i = 6; i >= 0; i--) names[(DateTime(last.year, last.month, last.day - i).weekday - 1) % names.length]];
  }

  /// A cell's `#RRGGBB`; any other text still shows a day noted, in the
  /// muted colour.
  static Color _colorOf(String hex) {
    final h = hex.replaceFirst('#', '');
    final v = h.length == 6 ? int.tryParse(h, radix: 16) : null;
    return v == null ? AppColors.textMuted : Color(0xFF000000 | v);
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
    return PaperPage(
      // The app's back and title, as on every screen (2.0.0, device test: Material's bar was larger, silent).
      body: SafeArea(
        bottom: false, // the scroll runs to the edge (edgeScrollPadding)
        child: Column(
          children: [
            TopBar(onBack: () => Navigator.of(context).maybePop(), title: lang.t('statsSummary.title')),
            Expanded(
              child: prefs == null
                  ? const SizedBox.shrink()
                  : ListView(
                      padding: edgeScrollPadding(context, const EdgeInsets.fromLTRB(16, 0, 16, 24)),
                      children: [
                        for (final page in pages) ...[
                          locked.contains(page.id)
                              ? _card(page, lang)
                              : _card(page, lang, line: _line(page, legends, cells, premium.isPremium, words, prefs), week: _week(cells.yearsOf(page.id))),
                          const SizedBox(height: 10),
                        ],
                        if (!premium.isPremium)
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
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// One tracker's card, framed as the Stats page's: its name and a chevron,
  /// its week, its sentence (and its note, smaller) or, muted, that nothing
  /// is noted yet; a locked one ([week] null), its name and its lock only.
  /// One button for a screen reader: the name and the sentence.
  Widget _card(PageModel page, LanguageProvider lang, {Headline? line, List<Color?>? week}) {
    final locked = week == null;
    return MergeSemantics(
      key: Key('statsSummary.row.${page.id}'),
      child: Semantics(
        button: true,
        child: PressScale(
          behavior: HitTestBehavior.opaque,
          onTap: () => locked ? PaywallDialog.show(context, wall: Wall.lockedTracker) : _open(page),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 14),
            decoration: BoxDecoration(
              color: AppColors.shell,
              border: Border.all(color: AppColors.shellBorder),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(page.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppFonts.pixel(fontSize: 12, color: locked ? AppColors.textMuted : AppColors.title))),
                    const SizedBox(width: 8),
                    locked
                        ? Icon(Icons.lock_outline, size: 18, color: AppColors.accent, semanticLabel: lang.t('statsSummary.locked'))
                        : Icon(Icons.chevron_right, size: 20, color: AppColors.accent),
                  ],
                ),
                if (!locked) ...[
                  const SizedBox(height: 7),
                  ExcludeSemantics(child: WeekDots(colors: week, letters: _letters(lang), endsToday: widget.year >= widget.now().year)),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(line?.text ?? lang.t('statsSummary.empty'), style: AppFonts.dot(fontSize: 14, color: line == null ? AppColors.textMuted : AppColors.text)),
                  ),
                  if (line?.note case final note?)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, right: 4),
                      child: Text(note, style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted)),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Seven days as the tracker draws them: a day noted in its colour, an empty
/// one in the theme's empty dot, today ringed in the accent as in the grid;
/// each day's initial under it, today's in the accent.
class WeekDots extends StatelessWidget {
  const WeekDots({super.key, required this.colors, required this.letters, required this.endsToday});

  /// The oldest day first; null: not noted.
  final List<Color?> colors;

  /// Each day's initial, as the Stats page's weekdays (« L,M,M,J,V,S,D »).
  final List<String> letters;

  /// The last day is today (a past year's end is not).
  final bool endsToday;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (final (i, c) in colors.indexed)
            Builder(builder: (context) {
              final today = endsToday && i == colors.length - 1;
              return SizedBox(
                width: 26,
                child: Column(
                  children: [
                    Container(
                      key: today ? const Key('statsSummary.today') : null,
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: today ? BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.accent, width: 1.5)) : null,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: c ?? AppColors.dotEmpty,
                          border: c == null ? Border.all(color: AppColors.dotBorder) : null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(letters[i], style: AppFonts.pixel(fontSize: 7, color: today ? AppColors.accent : AppColors.textMuted, fontWeight: today ? FontWeight.w700 : FontWeight.w400)),
                  ],
                ),
              );
            }),
        ],
      );
}
