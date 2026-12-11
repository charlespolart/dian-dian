import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/stats.dart';
import '../data/stats_cards.dart';
import '../data/stats_examples.dart';
import '../data/stats_phrases.dart';
import '../data/stats_questions.dart';
import '../models/legend_model.dart';
import '../models/page_model.dart';
import '../models/tracker_settings.dart';
import '../models/year_cells.dart';
import '../providers/auth_provider.dart';
import '../providers/cells_provider.dart';
import '../providers/language_provider.dart';
import '../providers/legends_provider.dart';
import '../providers/pages_provider.dart';
import '../providers/premium_provider.dart';
import '../services/events_service.dart';
import '../theme/app_theme.dart';
import '../widgets/edge_scroll.dart';
import '../widgets/paywall_dialog.dart';
import '../widgets/legend_editor_dialog.dart';
import '../widgets/app_dialog.dart';
import '../widgets/dotted_background.dart';
import '../widgets/press_scale.dart';
import '../widgets/stats_card.dart';
import '../widgets/stats_parts.dart';
import '../widgets/top_bar.dart';
import '../widgets/tracker_setting_choices.dart';
import '../widgets/tracker_settings_sheet.dart';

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

  /// The store's trial on the subscription, in days, or null (tests: none).
  @visibleForTesting
  static Future<int?> Function(PremiumProvider premium) trialLookup = PaywallDialog.trialOffered;

  /// How many times a page computed its results (tests: the memo holds).
  @visibleForTesting
  static int computations = 0;

  /// Opens the page; it closes with the days a card hands to the grid
  /// (« Voir ces jours dans la grille › »), or with nothing.
  static Future<GridHighlight?> open(BuildContext context, {required String pageId, required int year, DateTime Function() now = DateTime.now}) =>
      Navigator.of(context).push<GridHighlight>(MaterialPageRoute<GridHighlight>(builder: (_) => StatsScreen(pageId: pageId, year: year, now: now)));

  /// The gaps counted back on [pageId]'s page (« Le compter »), as the phone
  /// keeps them (`stats_counted_<id>`, the start after each gap); « Mes
  /// stats » reads them too.
  static Set<DateTime> countedOf(SharedPreferences prefs, String pageId) => {
        for (final s in prefs.getStringList('stats_counted_$pageId') ?? const <String>[]) ?_dayOf(s),
      };

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

/// A day the phone kept as text (« 2026-03-01 »), at midnight UTC.
DateTime? _dayOf(String? s) => switch (DateTime.tryParse(s ?? '')) {
      final d? => DateTime.utc(d.year, d.month, d.day),
      null => null,
    };

/// Another tracker of the account, as the providers hold it (lot 3's links).
typedef _Other = ({PageModel page, List<LegendModel> legends, Map<int, YearCells> years});

/// What the page computed, kept while its inputs stay the same objects —
/// the other trackers' too (lot 3's links): each page, its legends, its
/// years' cells. The locked set follows from the pages and Premium, both
/// compared (`lockedTrackerIdsFor`).
class _Computed {
  final List<Object?> inputs;
  final DateTime today;
  final int year;
  final bool premium;
  final PageModel page;
  final List<LegendModel> legends;
  final TrackerDays days;
  final List<CardId> cards;
  final List<CardId> premiumList;

  /// The days each ready card speaks of (« Voir ces jours »).
  final Map<CardId, Set<DateTime>> seeDays;

  /// The gaps counted back (« Le compter »): the rhythm's readiness reads them.
  final Set<DateTime> counted;

  /// Lot 3: the estimate, the band, the links, the weekday notes.
  final StatsExtras extras;
  _Computed(this.inputs, this.today, this.year, this.premium, this.page, this.legends, this.days, this.cards, this.premiumList, this.seeDays, this.counted, this.extras);

  bool same(List<Object?> i, DateTime t, int yr, bool pr, Set<DateTime> c) =>
      identical(c, counted) &&
      i.length == inputs.length &&
      [for (var k = 0; k < i.length; k++) identical(i[k], inputs[k])].every((s) => s) &&
      t == today &&
      yr == year &&
      pr == premium;
}

/// The objects the page's results depend on, in a fixed order: compared one
/// by one, by identity.
List<Object?> _inputsOf(PageModel page, List<LegendModel> legends, Map<int, YearCells> byYear, List<_Other> others) => [
      page,
      legends,
      for (final y in (byYear.keys.toList()..sort())) byYear[y],
      for (final o in others) ...[o.page, o.legends, for (final y in (o.years.keys.toList()..sort())) o.years[y]],
    ];

class _StatsScreenState extends State<StatsScreen> {
  bool _closing = false;
  _Computed? _computed;

  @override
  void initState() {
    super.initState();
    final premium = context.read<PremiumProvider>();
    unawaited(StatsScreen.track('stats.opened.${premium.isPremium ? 'premium' : 'free'}'));
    unawaited(_loadPrefs());
    // « Avec Premium · 7 jours gratuits sur l'abonnement », when the store offers one.
    if (!premium.isPremium) {
      unawaited(StatsScreen.trialLookup(premium).then((days) {
        if (mounted && days != null) setState(() => _trialDays = days);
      }));
    }
  }

  /// The store's trial, in days, for the free list's line; null: none offered.
  int? _trialDays;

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

  _Computed _compute(PageModel page, List<LegendModel> legends, Map<int, YearCells> byYear, bool premium, List<_Other> others, Set<String> locked) {
    final now = widget.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final inputs = _inputsOf(page, legends, byYear, others);
    final c = _computed;
    if (c != null && c.same(inputs, today, widget.year, premium, _counted)) return c;
    StatsScreen.computations++;
    final days = TrackerDays.of(page: page, legends: legends, cellsByYear: byYear, today: now);
    // Every other tracker enters the links' family, a locked one too (never named).
    final otherDays = [for (final o in others) TrackerDays.of(page: o.page, legends: o.legends, cellsByYear: o.years, today: now)];
    final extras = extrasOf(days, year: widget.year, others: otherDays, locked: locked, counted: _counted);
    final cards = pageCards(days, year: widget.year, premium: premium, extras: extras);
    final subject = days.occasional ? page.rhythmLegendId : null;
    return _computed = _Computed(inputs, today, widget.year, premium, page, legends, days, cards, premiumCards(days, year: widget.year, extras: extras), {
      for (final id in cards) id: ?daysOf(days, id, year: widget.year, legendId: subject, counted: _counted, extras: extras),
    }, _counted, extras);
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
    final locked = premium.lockedTrackerIds(pages.pages);
    if (page == null || (auth != null && !auth.isAuthenticated) || locked.contains(page.id)) {
      _close();
      return const PaperPage(body: SizedBox.shrink());
    }
    final others = [for (final p in pages.pages) if (p.id != page.id) (page: p, legends: legends.legendsFor(p.id), years: cells.yearsOf(p.id))];
    final c = _compute(page, legends.legendsFor(page.id), cells.yearsOf(page.id), premium.isPremium, others, locked);
    final words = StatsWords(lang.lang);
    return PaperPage(
      // The app's back and title, as on every screen (2.0.0, device test: Material's bar was larger, silent).
      body: SafeArea(
        bottom: false, // the scroll runs to the edge (edgeScrollPadding)
        child: Column(
          children: [
            // The mockups' head: « STATS · SOMMEIL », the year at its right.
            TopBar(
              onBack: () => Navigator.of(context).maybePop(),
              title: '${words.t('statsPage.top')} · ${page.title}',
              trailing: Text('${widget.year}', style: AppFonts.pixel(fontSize: 11, color: AppColors.textMuted)),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: edgeScrollPadding(context, const EdgeInsets.fromLTRB(16, 0, 16, 24)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StatsPill(
                      key: const Key('stats.badge'),
                      text: words.badge(c.days, trialDay: premium.isPremium ? premium.trialDay(widget.now()) : null),
                      dashed: words.badgeDashed(c.days),
                    ),
                    const SizedBox(height: 10),
                    if (_topCard(c, words, lang, pages, cells) case final top?) ...[top, const SizedBox(height: 10)],
                    for (final id in c.cards)
                      if (_card(c, words, id) case final card?) ...[card, const SizedBox(height: 10)],
                    if (!c.premium) _freeList(c, words, lang),
                  ],
                ),
              ),
            ),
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
      offered: !c.premium,
      counted: _counted,
      onCount: _count,
      onSubject: (legendId) => unawaited(context.read<PagesProvider>().setRhythmSubject(c.page.id, legendId)),
      onSeeDays: switch (c.seeDays[id]) {
        final days? => () => Navigator.of(context).pop(words.highlightOf(c.days, id, days)),
        null => null,
      },
      extras: c.extras,
      onEstimate: (on) => unawaited(context.read<PagesProvider>().updateSettings(c.page.id, estimate: on)),
      onSeeLink: (link) => Navigator.of(context).pop(words.linkHighlight(link)),
      onSeeIn: (id, days) => Navigator.of(context).pop(words.highlightOf(c.days, id, days)),
    );
    if (card == null || freeCards.contains(id)) return card;
    final legendId = c.days.occasional ? c.page.rhythmLegendId : null;
    // « Ce que disent … » carries the rhythm on its way (only when, in days):
    // the rhythm's example goes under it, as under any card on its way.
    final rhythmInIt = id == CardId.sentences && rhythmPickable(c.days);
    final shownId = rhythmInIt ? CardId.rhythm : id;
    if (readiness(c.days, shownId, year: c.year, legendId: legendId, counted: _counted, extras: c.extras) == null) return card;
    final ex = exampleOf(c.page, c.legends);
    final shown = ex == null
        ? null
        : statsCard(
            t: ex,
            year: ex.today.year,
            id: shownId,
            words: words,
            example: true,
            underCard: true,
            extras: exampleExtrasOf(c.page, c.legends, words.lang),
          );
    return shown == null
        ? card
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [card, const SizedBox(height: 4), shown]);
  }

  // « Le compter »: the gaps the person counted back, kept on the phone per
  // tracker (`stats_counted_<id>`, the start after each gap).
  Set<DateTime> _counted = const {};
  String get _countedKey => 'stats_counted_${widget.pageId}';

  // « Plus tard » on the questions at the top, kept on the phone per tracker
  // (`stats_later_<id>`, and `stats_later_order_<id>` for the order: the day
  // it was said); back 7 days later. The questions wait for them.
  DateTime? _later, _laterOrder;
  bool _prefsRead = false;

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _counted = StatsScreen.countedOf(prefs, widget.pageId);
      _later = _dayOf(prefs.getString('stats_later_${widget.pageId}'));
      _laterOrder = _dayOf(prefs.getString('stats_later_order_${widget.pageId}'));
      _prefsRead = true;
    });
  }

  DateTime get _today {
    final now = widget.now();
    return DateTime.utc(now.year, now.month, now.day);
  }

  /// « Plus tard » said less than 7 days ago.
  bool _away(DateTime? said) => said != null && _today.difference(said).inDays < 7;

  void _sayLater(String key, void Function(DateTime day) keep) {
    final today = _today;
    setState(() => keep(today));
    unawaited(SharedPreferences.getInstance().then((p) => p.setString(key, today.toIso8601String().substring(0, 10))));
  }

  /// The card at the top, one at a time (spec « La page Stats »): a tracker
  /// never asked — its filling, then the order of its colours — or else the
  /// safety net; none before the phone can write (its full copy).
  Widget? _topCard(_Computed c, StatsWords words, LanguageProvider lang, PagesProvider pages, CellsProvider cells) {
    if (!_prefsRead || !pages.canWrite) return null;
    final page = c.page;
    if (neverAsked(page)) {
      if (_away(_later)) return null;
      return _question(
        key: 'stats.form',
        words: words,
        title: words.t('statsPage.form.title'),
        question: words.formQuestion(page),
        answers: [
          (lang.t('trackerSettings.daily'), lang.t('trackerSettings.dailyHint'), () => _answerFill(page, Cadence.daily)),
          (lang.t('trackerSettings.occasional'), lang.t('trackerSettings.occasionalHint'), () => _answerFill(page, Cadence.occasional)),
        ],
        later: () => _sayLater('stats_later_${page.id}', (d) => _later = d),
      );
    }
    final legends = [...c.legends]..sort((a, b) => a.position.compareTo(b.position));
    // The order said « Plus tard »: the safety net may take its place.
    if (page.scale == null && legends.length >= 2 && !_away(_laterOrder)) {
      return _question(
        key: 'stats.form',
        words: words,
        title: words.t('statsPage.form.title'),
        question: lang.t('legend.order.question').replaceAll('{a}', legends[0].label).replaceAll('{b}', legends[1].label),
        answers: [
          (lang.t('legend.order.scale'), lang.t('legend.order.scaleHint'), () => _answerOrder(page, true)),
          (lang.t('legend.order.kinds'), lang.t('legend.order.kindsHint'), () => _answerOrder(page, false)),
        ],
        later: () => _sayLater('stats_later_order_${page.id}', (d) => _laterOrder = d),
      );
    }
    final net = safetyNet(page: page, pages: pages.pages, daysOf: cells.allDays, today: widget.now());
    if (net == null) return null;
    return _question(
      key: 'stats.net',
      words: words,
      title: words.t('statsPage.net.title'),
      question: words.netQuestion(page, net),
      answers: [
        (words.t('statsPage.net.notYet'), words.t('statsPage.net.notYetHint'), () => _answerNet(page, Cadence.daily)),
        (words.netNothing(page, c.legends), words.t('statsPage.net.nothingHint'), () => _answerNet(page, Cadence.occasional)),
      ],
      note: lang.t('tracker.changeAnytime'),
    );
  }

  Widget _question({
    required String key,
    required StatsWords words,
    required String title,
    required String question,
    required List<(String, String, VoidCallback)> answers,
    VoidCallback? later,
    String? note,
  }) =>
      Container(
        key: Key(key),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
          color: AppColors.shell,
          border: Border.all(color: AppColors.accent),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title.toUpperCase(), style: AppFonts.pixel(fontSize: 10, color: AppColors.accent)),
            const SizedBox(height: 8),
            Text(question, style: AppFonts.dot(fontSize: 14, color: AppColors.text)),
            const SizedBox(height: 6),
            for (final (answer, hint, onTap) in answers) SettingChoice(title: answer, hint: hint, selected: false, onTap: onTap),
            if (note != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(note, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted))),
            if (later != null)
              Align(
                alignment: Alignment.centerRight,
                child: WordButton(
                  label: words.t('statsPage.form.later'),
                  onTap: later,
                  style: AppFonts.pixel(fontSize: 11, color: AppColors.accent),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
              ),
          ],
        ),
      );

  /// The filling answered (« Seulement quand » puts the reminder to No).
  Future<void> _answerFill(PageModel page, Cadence cadence) async {
    final silence = cadence == Cadence.occasional && page.reminder != Reminder.none;
    unawaited(StatsScreen.track('stats.form_answered'));
    await context.read<PagesProvider>().updateSettings(page.id, cadence: cadence, reminder: silence ? Reminder.none : null, confirmFill: true);
  }

  /// The order answered; « Du plus au moins » on a tracker with days opens
  /// its legend to check the order (spec « Les trackers déjà créés », 4).
  Future<void> _answerOrder(PageModel page, bool scale) async {
    final hasDays = context.read<CellsProvider>().allDays(page.id).isNotEmpty;
    unawaited(StatsScreen.track('tracker.order_answered.${scale ? 'scale' : 'kinds'}'));
    await context.read<PagesProvider>().updateSettings(page.id, scale: scale);
    if (!mounted || !scale || !hasDays) return;
    await LegendEditorDialog.show(context, pageId: page.id, verifyOrder: true);
  }

  /// The safety net answered: « Pas encore noté » changes nothing but says
  /// it was answered; « Rien ce jour-là » makes the tracker only when, its
  /// reminder No, then opens its settings with both rows in highlight and
  /// the reminder before one gesture away.
  Future<void> _answerNet(PageModel page, Cadence cadence) async {
    final before = page.reminder;
    final silence = cadence == Cadence.occasional && before != Reminder.none;
    unawaited(StatsScreen.track('stats.safety_net.${cadence.name}'));
    await context.read<PagesProvider>().updateSettings(
          page.id,
          cadence: cadence == page.cadence ? null : cadence,
          reminder: silence ? Reminder.none : null,
          confirmFill: true,
        );
    if (!mounted || cadence != Cadence.occasional) return;
    await TrackerSettingsSheet.show(context, pageId: page.id, highlight: true, reminderBefore: silence ? before : null);
  }

  void _count(DateTime start) {
    setState(() => _counted = {..._counted, start});
    unawaited(SharedPreferences.getInstance().then((p) => p.setStringList(_countedKey, [for (final d in _counted) d.toIso8601String().substring(0, 10)])));
  }

  /// The stats wall's example cards: a link first (lot 3), then this
  /// tracker's first Premium cards but the big charts, compact, on the
  /// example's fictive days.
  List<Widget> _paywallExamples(_Computed c, StatsWords words) {
    final ex = exampleOf(c.page, c.legends);
    if (ex == null) return const [];
    final extras = exampleExtrasOf(c.page, c.legends, words.lang);
    final ids = premiumCards(ex, year: ex.today.year, extras: extras);
    return [
      // « Ce que disent vos nuits » gathers the page's sentences; the strip
      // shows them one card each.
      for (final id in [
        if (ids.contains(CardId.links)) CardId.links,
        for (final id in ids) if (id != CardId.links && id != CardId.sentences) id,
      ])
        ?statsCard(t: ex, year: ex.today.year, id: id, words: words, example: true, compact: true, extras: extras),
    ].take(4).toList();
  }

  /// Free: what Premium adds on this tracker — its cards' titles in its
  /// words, with their progress under the threshold or since when they
  /// count its days, never a value — and « Voir toutes mes stats ».
  Widget _freeList(_Computed c, StatsWords words, LanguageProvider lang) {
    final t = c.days;
    final lines = [
      for (final id in c.premiumList)
        if (id != CardId.sentences) ...words.freeItems(t, id, year: c.year, extras: c.extras, counted: c.counted),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // As the mockups draw it: each stat with its lock, its title in the
        // tracker's words, a muted line under it.
        StatsFrame(
          key: const Key('stats.premiumList'),
          title: words.t('statsPage.premiumList.title').replaceAll('{units}', words.unitWord(2, words.unitOf(t))),
          children: [
            for (final (i, line) in lines.indexed) StatsLockItem(title: line.title, sub: line.sub, last: i == lines.length - 1),
          ],
        ),
        const SizedBox(height: 12),
        PressScale(
          key: const Key('stats.seeAll'),
          behavior: HitTestBehavior.opaque,
          onTap: () => PaywallDialog.show(context, wall: Wall.stats, examples: _paywallExamples(c, words)),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 13),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(10)),
            child: Text(words.t('statsPage.seeAll'), style: AppFonts.pixel(fontSize: 11, color: Colors.white)),
          ),
        ),
        if (_trialDays case final days?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              words.t('statsPage.trialLine').replaceAll('{days}', '$days'),
              textAlign: TextAlign.center,
              style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted),
            ),
          ),
      ],
    );
  }
}
