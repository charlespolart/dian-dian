import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/stats.dart';
import '../data/stats_cards.dart';
import '../data/stats_examples.dart';
import '../data/stats_phrases.dart';
import '../models/legend_model.dart';
import '../models/page_model.dart';
import '../models/year_cells.dart';
import '../providers/auth_provider.dart';
import '../providers/cells_provider.dart';
import '../providers/language_provider.dart';
import '../providers/legends_provider.dart';
import '../providers/pages_provider.dart';
import '../providers/premium_provider.dart';
import '../services/events_service.dart';
import '../theme/app_theme.dart';
import '../widgets/paywall_dialog.dart';
import '../widgets/press_scale.dart';
import '../widgets/stats_card.dart';

/// The Stats page of a tracker (chantier 5, lot 2; spec
/// `docs/superpowers/specs/2026-11-24-stats-design.md`), for everyone.
/// Premium: Chiffres, the Premium cards of its combination in the stories'
/// order, then the free cards left. Free: the free cards, the named list of
/// what Premium adds on this tracker (titles and progress, never a value),
/// and « Voir toutes mes stats ». Everything is computed on the phone from
/// its copy, at each opening; the page follows Premium (a purchase from it
/// shows every card at once) and closes itself when its tracker goes, is
/// locked, or the session ends.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key, required this.pageId, required this.year, this.now = DateTime.now});

  final String pageId;

  /// The year shown on the tracker.
  final int year;

  /// Today (tests).
  final DateTime Function() now;

  /// Where the events go — a test's list in the tests.
  @visibleForTesting
  static Future<void> Function(String name) track = defaultTrack;
  static Future<void> defaultTrack(String name) => EventsService().track(name);

  /// Opens the page; it closes with the days a card hands to the grid
  /// (« Voir ces jours dans la grille › »), or with nothing.
  static Future<GridHighlight?> open(BuildContext context, {required String pageId, required int year, DateTime Function() now = DateTime.now}) =>
      Navigator.of(context).push<GridHighlight>(MaterialPageRoute<GridHighlight>(builder: (_) => StatsScreen(pageId: pageId, year: year, now: now)));

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

/// What the page computed, kept while its inputs stay the same objects.
class _Computed {
  final PageModel page;
  final List<LegendModel> legends;
  final List<YearCells> years;
  final DateTime today;
  final int year;
  final bool premium;
  final TrackerDays days;
  final List<CardId> cards;
  final List<CardId> premiumList;

  /// The days each ready card speaks of (« Voir ces jours »).
  final Map<CardId, Set<DateTime>> seeDays;
  _Computed(this.page, this.legends, this.years, this.today, this.year, this.premium, this.days, this.cards, this.premiumList, this.seeDays);

  bool same(PageModel p, List<LegendModel> l, List<YearCells> y, DateTime t, int yr, bool pr) =>
      identical(p, page) &&
      identical(l, legends) &&
      y.length == years.length &&
      [for (var i = 0; i < y.length; i++) identical(y[i], years[i])].every((s) => s) &&
      t == today &&
      yr == year &&
      pr == premium;
}

class _StatsScreenState extends State<StatsScreen> {
  bool _closing = false;
  _Computed? _computed;

  @override
  void initState() {
    super.initState();
    unawaited(StatsScreen.track('stats.opened.${context.read<PremiumProvider>().isPremium ? 'premium' : 'free'}'));
    unawaited(_loadCounted());
  }

  /// Leaves the page — only this route, whatever is over it.
  void _close() {
    if (_closing) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) Navigator.of(context).removeRoute(route);
    });
  }

  _Computed _compute(PageModel page, List<LegendModel> legends, Map<int, YearCells> byYear, bool premium) {
    final now = widget.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final years = [for (final y in (byYear.keys.toList()..sort())) byYear[y]!];
    final c = _computed;
    if (c != null && c.same(page, legends, years, today, widget.year, premium)) return c;
    final days = TrackerDays.of(page: page, legends: legends, cellsByYear: byYear, today: now);
    final cards = pageCards(days, year: widget.year, premium: premium);
    final subject = days.occasional ? page.rhythmLegendId : null;
    return _computed = _Computed(page, legends, years, today, widget.year, premium, days, cards, premiumCards(days, year: widget.year), {
      for (final id in cards) id: ?daysOf(days, id, year: widget.year, legendId: subject),
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final pages = context.watch<PagesProvider>();
    final legends = context.watch<LegendsProvider>();
    final cells = context.watch<CellsProvider>();
    final premium = context.watch<PremiumProvider>();
    final auth = context.watch<AuthProvider?>();
    final page = pages.pages.where((p) => p.id == widget.pageId).firstOrNull;
    if (page == null || (auth != null && !auth.isAuthenticated) || premium.lockedTrackerIds(pages.pages).contains(page.id)) {
      _close();
      return Scaffold(backgroundColor: AppColors.bg);
    }
    final c = _compute(page, legends.legendsFor(page.id), cells.yearsOf(page.id), premium.isPremium);
    final words = StatsWords(lang.lang);
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        backgroundColor: AppColors.bg,
        elevation: 0,
        foregroundColor: AppColors.accent,
        title: Text(page.title, style: AppFonts.pixel(fontSize: 14, color: AppColors.title), overflow: TextOverflow.ellipsis),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(words.badge(c.days), key: const Key('stats.badge'), style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted)),
            const SizedBox(height: 10),
            for (final id in c.cards)
              if (_card(c, words, id) case final card?) ...[card, const SizedBox(height: 10)],
            if (!c.premium) _freeList(c, words, lang),
          ],
        ),
      ),
    );
  }

  /// The card [id] on the person's days; for a Premium card not ready yet,
  /// the same card on the example's fictive days under it.
  Widget? _card(_Computed c, StatsWords words, CardId id) {
    final card = statsCard(
      t: c.days,
      year: c.year,
      id: id,
      words: words,
      counted: _counted,
      onCount: _count,
      onSubject: (legendId) => unawaited(context.read<PagesProvider>().setRhythmSubject(c.page.id, legendId)),
      onSeeDays: switch (c.seeDays[id]) {
        final days? => () => Navigator.of(context).pop(words.highlightOf(c.days, id, days)),
        null => null,
      },
    );
    if (card == null || freeCards.contains(id)) return card;
    final legendId = c.days.occasional ? c.page.rhythmLegendId : null;
    if (readiness(c.days, id, year: c.year, legendId: legendId) == null) return card;
    final ex = exampleOf(c.page, c.legends);
    final shown = ex == null ? null : statsCard(t: ex, year: ex.today.year, id: id, words: words, example: true);
    return shown == null ? card : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [card, const SizedBox(height: 6), shown]);
  }

  // « Le compter »: the gaps the person counted back, kept on the phone per
  // tracker (`stats_counted_<id>`, the start after each gap).
  Set<DateTime> _counted = const {};
  String get _countedKey => 'stats_counted_${widget.pageId}';

  Future<void> _loadCounted() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_countedKey) ?? const [];
    if (!mounted) return;
    setState(() => _counted = {for (final s in saved) if (DateTime.tryParse(s) case final d?) DateTime.utc(d.year, d.month, d.day)});
  }

  void _count(DateTime start) {
    setState(() => _counted = {..._counted, start});
    unawaited(SharedPreferences.getInstance().then((p) => p.setStringList(_countedKey, [for (final d in _counted) d.toIso8601String().substring(0, 10)])));
  }

  /// The stats wall's example cards: this tracker's first Premium cards
  /// but the big charts, compact, on the example's fictive days.
  List<Widget> _paywallExamples(_Computed c, StatsWords words) {
    final ex = exampleOf(c.page, c.legends);
    if (ex == null) return const [];
    return [
      for (final id in premiumCards(ex, year: ex.today.year))
        ?statsCard(t: ex, year: ex.today.year, id: id, words: words, example: true, compact: true),
    ].take(4).toList();
  }

  /// Free: what Premium adds on this tracker — its cards' titles in its
  /// words, with their progress under the threshold or since when they
  /// count its days, never a value — and « Voir toutes mes stats ».
  Widget _freeList(_Computed c, StatsWords words, LanguageProvider lang) {
    final t = c.days;
    return Container(
      key: const Key('stats.premiumList'),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.shell,
        border: Border.all(color: AppColors.shellBorder),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(words.t('statsPage.premiumList'), style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
          const SizedBox(height: 6),
          for (final id in c.premiumList)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text('· ${words.freeItem(t, id, year: c.year)}', style: AppFonts.dot(fontSize: 13, color: AppColors.textMuted)),
            ),
          const SizedBox(height: 10),
          PressScale(
            key: const Key('stats.seeAll'),
            behavior: HitTestBehavior.opaque,
            onTap: () => PaywallDialog.show(context, wall: Wall.stats, examples: _paywallExamples(c, words)),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(8)),
              child: Text(words.t('statsPage.seeAll'), style: AppFonts.pixel(fontSize: 11, color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }
}
