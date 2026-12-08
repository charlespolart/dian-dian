import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/legend_colors.dart';
import '../data/stats.dart';
import '../data/stats_cards.dart';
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
import '../widgets/tracker_setting_choices.dart';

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

  static Future<void> open(BuildContext context, {required String pageId, required int year, DateTime Function() now = DateTime.now}) =>
      Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: (_) => StatsScreen(pageId: pageId, year: year, now: now)));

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
  _Computed(this.page, this.legends, this.years, this.today, this.year, this.premium, this.days, this.cards, this.premiumList);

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
    return _computed = _Computed(page, legends, years, today, widget.year, premium, days, pageCards(days, year: widget.year, premium: premium),
        premiumCards(days, year: widget.year));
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

  /// The card [id], or null when it has nothing to say (no colour yet, no
  /// day at all for « l'an dernier »).
  Widget? _card(_Computed c, StatsWords words, CardId id) {
    final t = c.days, year = c.year;
    final lines = <Widget>[];
    void say(String s) => lines.add(Text(s, style: AppFonts.dot(fontSize: 14, color: AppColors.text)));
    void aside(String s) => lines.add(Padding(padding: const EdgeInsets.only(top: 4), child: Text(s, style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted))));
    void stands(Progress p) => lines.add(_progress(t, words, id, p));
    void current(Progress? p) {
      if (p != null) aside(words.t('statsPage.month.current').replaceAll('{have}', '${p.have}').replaceAll('{need}', '${p.need}').replaceAll('{unit}', words.unitWord(p.need, t.page.template == 'sleep' && t.scale ? 'night' : 'day')));
    }

    switch (id) {
      case CardId.figures:
        say(words.figures(t, figures(t, year: year)));
      case CardId.sinceLast:
        final all = sinceLast(t);
        if (all.isEmpty) return null;
        for (final s in all) {
          say(words.sinceLast(s));
        }
      case CardId.monthVsLast:
        final m = monthVsLast(t, year: year);
        if (m == null) return null;
        m.progress != null ? stands(m.progress!) : say(words.monthVsLast(t, m));
        current(m.current);
      case CardId.lastYear:
        final y = lastYear(t);
        if (y == null) return null;
        say(words.lastYear(t, y));
      case CardId.monthLevel:
        final l = monthLevel(t, year: year);
        if (l == null) return null;
        l.progress != null ? stands(l.progress!) : say(words.monthLevel(t, l));
        current(l.current);
      case CardId.trend:
        final tr = trend(t: t, year: year);
        if (tr == null) return null;
        tr.progress != null ? stands(tr.progress!) : say(words.trend(t, tr));
      case CardId.howMany:
        final h = howMany(t, year: year);
        if (h == null) return null;
        if (h.progress != null) {
          stands(h.progress!);
        } else {
          say(words.howMany(t, h));
          if (words.usual(t, h) case final u?) aside(u);
        }
        current(h.current);
      case CardId.special:
        final s = special(t, year: year);
        if (s == null) return null;
        s.progress != null ? stands(s.progress!) : say(words.special(t, s));
      case CardId.rhythm:
        final r = rhythmCard(t, year: year, legendId: t.occasional ? t.page.rhythmLegendId : null);
        if (r == null) return null;
        r.progress != null ? stands(r.progress!) : say(words.rhythm(t, r));
      case CardId.colours:
        for (final l in t.legends) {
          if (l.nothing || !identical(legendOfColor(t.legends, l.color), l)) continue;
          final r = rhythmCard(t, year: year, legendId: l.id);
          if (r == null) continue;
          say('${l.label}${words.t('statsPage.colon')}${r.progress != null ? words.progressLine(t, CardId.rhythm, r.progress!) : words.rhythm(t, r)}');
        }
      case CardId.counts:
        say([for (final (l, n) in colourCounts(t, year: year)) '${l.label} $n'].join(', '));
      case CardId.monthByMonth:
      case CardId.weekday:
        break;
    }
    return Container(
      key: Key('stats.card.${id.name}'),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.shell,
        border: Border.all(color: AppColors.shellBorder),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(words.cardTitle(t, id).toUpperCase(), style: AppFonts.pixel(fontSize: 10, color: AppColors.textMuted)),
          const SizedBox(height: 8),
          ...lines,
        ],
      ),
    );
  }

  /// Where a card stands under its threshold: « 4 / 7 nuits » and a bar in
  /// the tracker's first colour.
  Widget _progress(TrackerDays t, StatsWords words, CardId id, Progress p) {
    final colour = t.legends.isEmpty ? AppColors.accent : LegendPreview.colorOf(t.legends.first.color);
    return Column(
      key: Key('stats.progress.${id.name}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(words.progressLine(t, id, p), style: AppFonts.dot(fontSize: 14, color: AppColors.text)),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: Container(
            height: 6,
            color: AppColors.dotEmpty,
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(widthFactor: p.need == 0 ? 0 : (p.have / p.need).clamp(0.0, 1.0), child: Container(color: colour)),
          ),
        ),
      ],
    );
  }

  /// Free: what Premium adds on this tracker — its cards' titles in its
  /// words, with their progress under the threshold, never a value — and
  /// « Voir toutes mes stats ».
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
              child: Text(
                '· ${words.cardTitle(t, id)}${switch (readiness(t, id, year: c.year, legendId: t.occasional ? t.page.rhythmLegendId : null)) {
                  final p? => ' — ${words.progressLine(t, id, p)}',
                  null => '',
                }}',
                style: AppFonts.dot(fontSize: 13, color: AppColors.textMuted),
              ),
            ),
          const SizedBox(height: 10),
          PressScale(
            key: const Key('stats.seeAll'),
            behavior: HitTestBehavior.opaque,
            onTap: () => PaywallDialog.show(context, wall: Wall.stats),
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
