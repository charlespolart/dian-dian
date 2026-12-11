import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/legend_colors.dart';
import '../data/rhythm.dart';
import '../data/stats.dart';
import '../data/stats_cards.dart';
import '../data/stats_links.dart';
import '../data/stats_phrases.dart';
import '../models/legend_model.dart';
import '../theme/app_theme.dart';
import 'press_scale.dart';
import 'stats_parts.dart';
import 'tracker_setting_choices.dart';

/// A card of the Stats page (chantier 5, lot 2, task 6b): its title in the
/// tracker's words, its sentences, its chart, or where it stands under its
/// threshold. [example]: the same card on the example's fictive days, marked
/// « Exemple », without any action. Null when the card has nothing to say
/// (no colour yet, no day at all for « l'an dernier »). [compact]: for the
/// paywall's strip, without the big charts — Mois par mois and Jour de la
/// semaine say nothing there; a level's shares and the rhythm's last times
/// are left out, Chaque couleur keeps its first two colours.
///
/// [counted]: the starts whose set-aside gap the person counted back (« Le
/// compter », [onCount]); [onSubject]: the rhythm's subject chosen
/// (« Rythme de … », only when), null for the whole tracker.
///
/// Lot 3: [extras], what the page computed once — the estimate (its switch,
/// [onEstimate], never on an example), the band in the rhythm card, the
/// links (each with its days, [onSeeLink]), the weekday note above its
/// chart, each colour's « jour préféré ».
///
/// [offered]: the person is free, so « Ce mois-ci comparé » is the stat on
/// offer, framed in the accent; in Premium every stat is theirs and it is
/// framed as the others (Charles, 2026-12-11).
Widget? statsCard({
  required TrackerDays t,
  required int year,
  required CardId id,
  required StatsWords words,
  bool example = false,
  bool compact = false,
  bool underCard = false,
  bool offered = false,
  /// The month level's gauge, drawn unless [compact]; the pop-up draws it
  /// compact all the same (histoire 9).
  bool? gauge,
  Set<DateTime> counted = const {},
  ValueChanged<DateTime>? onCount,
  ValueChanged<String?>? onSubject,
  VoidCallback? onSeeDays,
  StatsExtras extras = StatsExtras.none,
  ValueChanged<bool>? onEstimate,
  ValueChanged<TrackerLink>? onSeeLink,
  void Function(CardId id, Set<DateTime> days)? onSeeIn,
}) {
  // A sentence now told in « Ce que disent vos nuits » leaves its own card
  // (the paywall's strip and the examples keep it whole).
  if (!example && !compact && inSentences(t, id) && readiness(t, id, year: year, counted: counted, extras: extras) == null) {
    final told = id == CardId.rhythm
        ? rhythmCard(t, year: year, legendId: t.occasional ? t.page.rhythmLegendId : null, counted: counted)?.habitual != null
        : true;
    if (told) return null;
  }
  final lines = <Widget>[];
  // A hero's title, in place of the card's.
  String? heroTitle;
  Widget? headerTrailing;
  void hero(HeroText h) {
    heroTitle = h.title;
    lines.add(StatsHero(value: h.value, side: h.side));
  }
  void say(String s) => lines.add(Padding(padding: const EdgeInsets.only(bottom: 2), child: Text(s, style: AppFonts.dot(fontSize: 14, color: AppColors.text))));
  void aside(String s) => lines.add(Padding(padding: const EdgeInsets.only(top: 4), child: Text(s, style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted))));
  // A card not ready, as the mockup: « Prête dès 7 nuits dans le mois · 4 / 7 nuits » and its bar.
  void stands(Progress p) => lines.add(_ProgressLine(
        key: Key('stats.progress.${id.name}'),
        label: compact ? null : words.readyFrom(t, id, p),
        text: words.progressLine(t, id, p),
        progress: p,
        color: _firstColor(t),
      ));
  void current(Progress? p) {
    if (p == null) return;
    aside(words.t('statsPage.month.current').replaceAll('{have}', '${p.have}').replaceAll('{need}', '${p.need}').replaceAll('{unit}', words.unitWord(p.need, words.unitOf(t))));
  }

  switch (id) {
    case CardId.figures:
      return _FigureTiles(
        key: Key(example ? 'stats.example.figures' : 'stats.card.figures'),
        tiles: words.figureTiles(t, figures(t, year: year)),
        seeDays: onSeeDays == null ? null : _seeDays(const Key('stats.seeDays.figures'), words, onSeeDays),
      );
    case CardId.sinceLast:
      // As the mockups draw it: a table, each colour used its dot, its
      // label, how long ago at the right; never-used colours left out. Only
      // when, counted in times: one sentence, the last time's date and level.
      final all = [for (final s in sinceLast(t)) if (s.daysAgo != null) s];
      if (all.isEmpty) return null;
      if (t.occasional && _inTimes(t)) {
        final last = all.reduce((a, b) => b.daysAgo! < a.daysAgo! ? b : a);
        say(words.sinceSubject(t, last));
      } else {
        for (final s in all) {
          lines.add(StatsRow(
            leading: StatsDot(color: _colorOf(s.legend.color)),
            label: s.legend.label,
            right: words.sinceShort(s.daysAgo!),
          ));
        }
      }
    case CardId.monthVsLast:
      final m = monthVsLast(t, year: year);
      if (m == null) return null;
      if (m.progress != null) {
        // A month under 7 days: the month so far, and when the comparison
        // comes (« Bientôt, en gratuit »).
        return _monthSoFar(t: t, m: m, words: words, example: example, compact: compact);
      }
      say(words.monthVsLast(t, m));
      if (!compact) {
        final months = [?m.previous, m.month];
        if (!t.scale && !(t.occasional && _inTimes(t))) {
          // Kinds: each month its line and its colours with their counts.
          lines.clear();
          for (final month in months.reversed) {
            final each = _perColour(t, month);
            say(words.monthLine(t, month, month == m.month ? m.until : null, each.fold(0, (a, e) => a + e.$2)));
            lines.add(Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final (l, n) in each) StatsChip(color: _colorOf(l.color), label: l.label, count: n)],
              ),
            ));
          }
        } else if (!t.occasional) {
          // Scale: each month a strip of its days' dots, the earlier first.
          lines.add(const SizedBox(height: 6));
          for (final month in months) {
            lines.add(StatsDotStrip(
              label: words.monthShort(month),
              dots: [for (final d in _daysIn(t, month)) _colorOf(t.legendOn(d)!.color)],
            ));
          }
        }
        if (m.previous != null && !(t.occasional && _inTimes(t))) {
          lines.add(Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(words.monthQuestion(m.previous!), style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
          ));
        }
      }
      current(m.current);
    case CardId.lastYear:
      final y = lastYear(t);
      if (y == null) return null;
      say(words.lastYear(t, y));
    case CardId.monthLevel:
      final l = monthLevel(t, year: year);
      if (l == null) return null;
      if (l.progress != null) {
        stands(l.progress!);
      } else {
        // The Premium hero, as the mockups draw it: the average big, a gauge
        // of the levels (the lowest at the left) with a cursor at the average.
        // Its example under a card not ready says it in one sentence (histoire 9).
        if (example && underCard) {
          say(words.monthLevel(t, l));
        } else {
          hero(words.heroLevel(t, l));
        }
        // Every level the average is ranked over, « Rien » included (Lecture):
        // the cursor where the hero's figure is.
        final levels = t.levels.reversed.toList();
        if ((gauge ?? !compact) && levels.length > 1 && l.rank != null) {
          lines.add(Padding(
            padding: const EdgeInsets.only(top: 10),
            child: StatsGauge(
              colors: [for (final x in levels) _colorOf(x.color)],
              position: (l.rank! - 1) / (levels.length - 1),
              low: levels.first.label,
              high: levels.last.label,
            ),
          ));
        }
      }
      current(l.current);
    case CardId.hero:
      return _hero(
        t: t, year: year, words: words, extras: extras, counted: counted, compact: compact,
        underCard: example && underCard, key: Key(example ? 'stats.example.hero' : 'stats.card.hero'),
      );
    case CardId.trend:
      final tr = trend(t: t, year: year);
      if (tr == null) return null;
      if (tr.progress != null) {
        stands(tr.progress!);
      } else {
        final e = words.trendEntry(t, tr);
        say(e.headline);
        if (e.counts case final c?) aside(c);
      }
    case CardId.sentences:
      return _sentences(
        t: t,
        year: year,
        words: words,
        extras: extras,
        counted: counted,
        onSeeIn: example || compact ? null : onSeeIn,
        onSubject: example || compact ? null : onSubject,
      );
    case CardId.howMany:
      final h = howMany(t, year: year);
      if (h == null) return null;
      if (howManyProgress(t, year: year) case final p?) {
        stands(p);
      } else if (!t.occasional) {
        // Every day with a « rien »: the Premium hero (« MARS », « 7 jours »).
        hero(words.heroWith(t, h));
      } else if (t.scale && rhythmUnitOf(t) == RhythmUnit.days) {
        // « Quand vous lisez »: each level's days over the 12 months.
        final since = countedFrom(t, year: year) ?? windowOf(t, year: year).from;
        final line = words.whenLine(t, h, since);
        if (line == null) return null;
        say(line);
      } else {
        say(words.howMany(t, h));
        if (words.usual(t, h) case final u?) aside(u);
      }
      current(h.current);
    case CardId.special:
      final s = special(t, year: year);
      if (s == null) return null;
      if (s.progress != null) {
        stands(s.progress!);
      } else {
        final e = words.specialEntry(t, s);
        say(e.headline);
        if (e.counts case final c?) aside(c);
      }
    case CardId.monthByMonth:
      final bars = monthByMonth(t, year: year);
      if (bars.isEmpty || compact) return null;
      // As the mockups: each month's days stacked by colour (Sommeil too —
      // its average is the hero's and the trend's).
      lines.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: _MonthBars(key: const Key('stats.monthBars'), t: t, bars: bars, names: words.t('statsPage.months').split(',')),
      ));
      if (!t.occasional) {
        lines.add(Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _Key(legends: _shown(t), notNoted: words.t('statsPage.notNoted')),
        ));
      }
    case CardId.weekday:
      final w = weekday(t, year: year);
      if (w.values.every((m) => m.isEmpty) || compact) return null;
      // Its sentence above its chart on an example; on the page it is an
      // entry of « Ce que disent vos nuits ».
      if (extras.weekday case final n? when example) {
        for (final s in words.weekdayNote(t, n)) {
          say(s);
        }
      }
      lines.add(Padding(
        padding: EdgeInsets.only(top: lines.isEmpty ? 0 : 8),
        child: _Weekdays(
          key: const Key('stats.weekdays'),
          t: t,
          counts: w,
          averages: chartsInHours(t) ? weekdayAverages(t, year: year) : null,
          names: words.t('statsPage.weekdays').split(','),
        ),
      ));
    case CardId.rhythm:
      final subject = t.occasional ? t.page.rhythmLegendId : null;
      final r = rhythmCard(t, year: year, legendId: subject, counted: counted);
      if (r == null) return null;
      if (t.occasional && !example && onSubject != null) lines.add(_SubjectPicker(t: t, words: words, onSubject: onSubject));
      // Only when, in times: « Les dernières fois » — its rhythm, how many
      // times and at what level are the hero's tiles; here the subject, the
      // band and the table. An example (the paywall's strip) keeps its
      // sentence, its only line.
      final recentCard = t.occasional && !example && !compact;
      if (recentCard) {
        heroTitle = words.t('statsPage.title.recent');
        if (r.progress != null) stands(r.progress!);
      } else {
        r.progress != null ? stands(r.progress!) : say(words.rhythm(t, r));
        if (r.duration != null && r.unit == RhythmUnit.times) {
          aside(words.t('statsPage.rhythm.duration').replaceAll('{d}', words.count(r.duration!, 'day')));
        }
        if (r.longestWithout != null) aside(words.t('statsPage.rhythm.without').replaceAll('{n}', words.count(r.longestWithout!, 'day')));
      }
      // « Les 60 derniers jours (et la suite) » (lot 3).
      if (extras.band.isNotEmpty && !compact) {
        lines.add(_Band(key: const Key('stats.band'), t: t, words: words, days: extras.band, subject: _subjectAsLegend(t, r), color: _subjectColor(t, r)));
      }
      if (r.recent.isNotEmpty && !compact) lines.add(_Recent(t: t, words: words, recent: r.recent, onCount: example ? null : onCount));
    case CardId.colours:
      if (compact || example) {
        // The paywall's strip: each colour's rhythm, its first two.
        for (final l in t.legends) {
          if (compact && lines.length == 2) break; // read once fitted to the strip
          if (l.nothing || !identical(legendOfColor(t.legends, l.color), l)) continue;
          final r = rhythmCard(t, year: year, legendId: l.id);
          if (r == null) continue;
          final text = [
            r.progress != null ? words.progressLine(t, CardId.rhythm, r.progress!) : words.rhythm(t, r),
            if (extras.favourites[l.id] case final f?) words.favourite(f),
          ].join(' · ');
          lines.add(_Labelled(legend: l, text: text));
        }
        if (lines.isEmpty) return null;
        break;
      }
      // As the Sport mockup, a table: the colour, its days, its favourite day
      // and its count (else its gap, else « trop peu de fois »); its rhythm
      // under it when its favourite day takes the row.
      final counts = {for (final (l, n) in colourCounts(t, year: year)) l.id: n};
      final rows = <Widget>[];
      for (final l in t.legends) {
        if (l.nothing || !identical(legendOfColor(t.legends, l.color), l)) continue;
        final n = counts[l.id] ?? 0;
        if (n == 0) continue;
        final r = rhythmCard(t, year: year, legendId: l.id);
        final f = extras.favourites[l.id];
        final ready = r != null && r.progress == null && r.habitual != null;
        rows.add(_ColourRow(
          key: Key('stats.colour.${l.id}'),
          legend: l,
          days: words.colourDays(n),
          detail: words.colourDetail(favourite: f, rhythm: r),
          // Its gap, short, under its label when its favourite day takes the right.
          under: f != null && ready ? words.colourDetail(rhythm: r) : null,
        ));
      }
      if (rows.isEmpty) return null;
      lines.addAll(rows);
    case CardId.estimate:
      final e = extras.estimate;
      // The paywall's strip only shows an estimate that says something.
      if (e == null || (compact && !e.on)) return null;
      if (e.on && e.progress != null) stands(e.progress!);
      final said = words.estimate(t, e);
      final window = !compact && e.on && e.progress == null && !e.irregular && !e.passed && e.from != null && e.to != null;
      if (window) {
        // As the Cycle mockup: « entre le 28 nov. et le 3 déc. » big, then when.
        lines.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            words.estimateWindow(t, e),
            key: const Key('stats.estimate.window'),
            style: AppFonts.dot(fontSize: 22, color: AppColors.text),
          ),
        ));
      }
      for (final s in window ? said.skip(1) : said) {
        say(s);
      }
      if (!example && !compact && onEstimate != null) {
        // In the card's header, as the mockups draw it; a screen reader hears
        // what it turns on.
        headerTrailing = Semantics(
          label: words.estimateSwitch(t),
          // Drawn small in the header, a finger's target all the same (44 pt):
          // a touch anywhere in it turns the switch.
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            // A screen reader hears the switch itself, with its name.
            excludeFromSemantics: true,
            onTap: () => onEstimate(!e.on),
            child: SizedBox(
              key: const Key('stats.estimate.target'),
              width: 52,
              height: 44,
              child: Center(
                child: SizedBox(
                  height: 24,
                  child: FittedBox(
                    child: Switch(
                      key: const Key('stats.estimate.switch'),
                      value: e.on,
                      activeTrackColor: AppColors.accent,
                      onChanged: onEstimate,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }
      aside(words.mentionOf(t));
    case CardId.links:
      final l = extras.links;
      if (l.none) return null;
      if (compact) {
        // The paywall's strip: its first link, plainly.
        for (final s in words.link(l.links.first)) {
          say(s);
        }
      } else {
        // Each link an entry: its sentence, its counts, its own « Voir ces jours ».
        for (final (i, link) in l.links.indexed) {
          final two = words.link(link);
          lines.add(StatsEntry(
            headline: two.first,
            counts: two.last,
            last: i == l.links.length - 1 && l.nearest == null && l.without.isEmpty,
            link: example || onSeeLink == null ? null : _seeDays(Key('stats.seeDays.links.$i'), words, () => onSeeLink(link)),
          ));
        }
        if (l.nearest case final n?) {
          final w = words.linkOnItsWay(n, t);
          if (lines.isNotEmpty) lines.add(const SizedBox(height: 4));
          lines.add(_ProgressLine(
            key: const Key('stats.progress.links'),
            label: w.title,
            text: w.label,
            progress: n.progress,
            color: _firstColor(t),
          ));
          lines.add(Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(w.sub, style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted)),
          ));
        }
        if (l.without.isNotEmpty) {
          if (lines.isNotEmpty) lines.add(const SizedBox(height: 8));
          aside(words.linkWithoutAll(l.without));
        }
      }
      if (lines.isEmpty) return null;
    case CardId.linkNews:
      // Free: the trackers only — never which way, a count or its days.
      final others = extras.linkedTo(t);
      if (others.isEmpty) return null;
      final news = words.linkNews(t, others);
      // As the mockups draw it: no title, a lock, the news and what Premium tells.
      return StatsFrame(
        key: Key(example ? 'stats.example.linkNews' : 'stats.card.linkNews'),
        children: [StatsLockItem(title: news.first, sub: news.last, last: true)],
      );
    case CardId.counts:
      final all = colourCounts(t, year: year);
      if (all.isEmpty) return null;
      lines.add(_Shares(key: const Key('stats.counts'), legends: [for (final (l, _) in all) l], counts: {for (final (l, n) in all) l.id: n}));
      // Only when · kinds: each colour's « jour préféré » here (lot 3).
      if (t.occasional && !compact) {
        for (final (l, _) in all) {
          if (extras.favourites[l.id] case final f?) lines.add(_Labelled(legend: l, text: words.favourite(f)));
        }
      }
  }
  // The example under a card not ready (histoire 9): the same body in a
  // dashed frame, « EXEMPLE » on its edge, « À quoi elle ressemblera ».
  if (example && underCard) {
    return StatsExampleFrame(
      key: Key('stats.example.${id.name}'),
      pill: words.t('statsPage.example'),
      title: words.exampleTitle(id),
      children: [
        // Its month, as its hero titles it (« Novembre »), when it has one.
        if (heroTitle case final month?)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(month.toUpperCase(), style: AppFonts.pixel(fontSize: 9, color: AppColors.textMuted)),
          ),
        ...lines,
      ],
    );
  }
  return StatsFrame(
    key: Key(example ? 'stats.example.${id.name}' : 'stats.card.${id.name}'),
    title: heroTitle ?? words.cardTitle(t, id),
    // The free stat on offer (the mockups' accent card), for a free person.
    highlight: offered && id == CardId.monthVsLast && !example && !compact,
    trailing: headerTrailing ?? (example
        ? Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(border: Border.all(color: AppColors.textMuted), borderRadius: BorderRadius.circular(4)),
            child: Text(words.t('statsPage.example').toUpperCase(), style: AppFonts.pixel(fontSize: 8, color: AppColors.textMuted)),
          )
        : null),
    children: [
      ...lines,
      // « Voir ces jours dans la grille › » (never given to an example).
      if (onSeeDays != null) _seeDays(Key('stats.seeDays.${id.name}'), words, onSeeDays),
    ],
  );
}

/// « Ce que disent vos nuits »: each ready sentence as an entry — its
/// headline, its counts, its own « Voir ces nuits dans la grille › » —
/// in the stories' order: the trend, each kind's favourite day, the
/// rhythm in days, the weekday sentence, the template's own card. Null:
/// nothing ready yet.
Widget? _sentences({
  required TrackerDays t,
  required int year,
  required StatsWords words,
  required StatsExtras extras,
  required Set<DateTime> counted,
  void Function(CardId id, Set<DateTime> days)? onSeeIn,
  ValueChanged<String?>? onSubject,
}) {
  final entries = <(CardId, String, EntryText, Set<DateTime>?)>[];
  Set<DateTime>? daysFor(CardId id) =>
      daysOf(t, id, year: year, legendId: t.occasional ? t.page.rhythmLegendId : null, counted: counted, extras: extras);
  if (trend(t: t, year: year) case final tr? when tr.progress == null) {
    entries.add((CardId.trend, 'trend', words.trendEntry(t, tr), daysFor(CardId.trend)));
  }
  if (!t.scale) {
    for (final l in t.legends) {
      if (extras.favourites[l.id] case final f?) entries.add((CardId.colours, 'favourite.${l.id}', words.favouriteEntry(l, f), f.days));
    }
  }
  Progress? rhythmOnItsWay;
  if (inSentences(t, CardId.rhythm)) {
    final r = rhythmCard(t, year: year, legendId: t.occasional ? t.page.rhythmLegendId : null, counted: counted);
    if (r != null && r.habitual != null) entries.add((CardId.rhythm, 'rhythm', words.rhythmEntry(t, r), daysFor(CardId.rhythm)));
    if (r != null && r.progress != null) rhythmOnItsWay = r.progress;
  }
  if (extras.weekday case final n?) entries.add((CardId.weekday, 'weekday', words.weekdayEntry(t, n), n.days));
  if (special(t, year: year) case final s? when s.progress == null) {
    entries.add((CardId.special, 'special', words.specialEntry(t, s), daysFor(CardId.special)));
  }
  // Only when, in days: the rhythm's sentence follows the whole tracker or
  // one colour — its choice, here now that the page has no rhythm card. A
  // colour too rare for a rhythm keeps the card, its progress and the choice
  // to go back.
  final pick = onSubject != null && rhythmPickable(t);
  if (entries.isEmpty && !(pick && rhythmOnItsWay != null)) return null;
  final see = words.t(words.unitOf(t) == 'night' ? 'statsPage.seeNights' : 'statsPage.seeDays');
  return StatsFrame(
    key: const Key('stats.card.sentences'),
    title: words.cardTitle(t, CardId.sentences),
    children: [
      if (pick) _SubjectPicker(t: t, words: words, onSubject: onSubject),
      if (pick && rhythmOnItsWay != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _ProgressLine(
            key: const Key('stats.progress.rhythm'),
            label: words.readyFrom(t, CardId.rhythm, rhythmOnItsWay),
            text: words.progressLine(t, CardId.rhythm, rhythmOnItsWay),
            progress: rhythmOnItsWay,
            color: _firstColor(t),
          ),
        ),
      for (final (i, (id, name, e, days)) in entries.indexed)
        StatsEntry(
          headline: e.headline,
          counts: e.counts,
          last: i == entries.length - 1,
          link: onSeeIn == null || days == null || days.isEmpty
              ? null
              : Align(
                  alignment: Alignment.centerLeft,
                  child: PressScale(
                    key: Key('stats.seeDays.sentences.$name'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSeeIn(id, days),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Text(see, style: AppFonts.dot(fontSize: 12, color: AppColors.accent)),
                      ),
                    ),
                  ),
                ),
        ),
    ],
  );
}

/// The Premium hero of a tracker whose month level is not it (the mockups'
/// first card); null: none yet.
Widget? _hero({
  required TrackerDays t,
  required int year,
  required StatsWords words,
  required StatsExtras extras,
  required Set<DateTime> counted,
  required bool compact,
  bool underCard = false,
  required Key key,
}) {
  // Under its threshold: where it stands, « Prête dès 7 jours dans le mois ».
  if (heroProgress(t, year: year) case final p?) {
    return StatsFrame(
      key: key,
      title: words.cardTitle(t, CardId.hero),
      children: [
        _ProgressLine(
          key: const Key('stats.progress.hero'),
          label: compact ? null : words.readyFrom(t, CardId.hero, p),
          text: words.progressLine(t, CardId.hero, p),
          progress: p,
          color: _firstColor(t),
        ),
      ],
    );
  }
  Widget frame(HeroText h, [Widget? under]) => underCard
      // Its example under a card not ready (histoire 9).
      ? StatsExampleFrame(
          key: key,
          pill: words.t('statsPage.example'),
          title: words.exampleTitle(CardId.hero),
          children: [
            Text(h.title.toUpperCase(), style: AppFonts.pixel(fontSize: 9, color: AppColors.textMuted)),
            StatsHero(value: h.value, side: h.side),
            ?under,
          ],
        )
      : StatsFrame(
          key: key,
          title: h.title,
          children: [StatsHero(value: h.value, side: h.side), ?under],
        );
  if (!t.occasional) {
    // Every day · kinds: the month's top colour, and the shares.
    final m = monthTop(t, year: year);
    if (m == null || m.progress != null || m.shares.isEmpty) return null;
    return frame(
      words.heroTop(t, m),
      compact
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _Shares(
                key: const Key('stats.shares'),
                legends: [for (final (l, _) in m.shares) l],
                counts: {for (final (l, n) in m.shares) l.id: n},
              ),
            ),
    );
  }
  if (!_inTimes(t)) {
    if (t.scale) {
      // In days, at a level: the month's days, and its dots day by day.
      final m = monthVsLast(t, year: year);
      if (m == null || m.progress != null) return null;
      final last = m.until ?? DateTime.utc(m.month.year, m.month.month + 1, 0).day;
      return frame(
        words.heroMonthDays(t, m),
        compact
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 8),
                child: StatsDotStrip(dots: [
                  for (var day = 1; day <= last; day++)
                    if (t.legendOn(DateTime.utc(m.month.year, m.month.month, day)) case final l? when !l.nothing)
                      _colorOf(l.color)
                    else
                      null,
                ]),
              ),
      );
    }
    // In days, kinds: its days a week.
    final w = perWeekOf(t, year: year);
    return w == null ? null : frame(words.heroPerWeek(t, w));
  }
  // In times: since the last time (unless the estimate on says what comes),
  // then its tiles, and what they are made of.
  final r = rhythmCard(t, year: year, legendId: t.page.rhythmLegendId, counted: counted);
  final ready = r?.progress == null ? r : null;
  final many = t.scale ? howMany(t, year: year) : null;
  final since = [for (final s in sinceLast(t)) if (s.daysAgo != null) s];
  if (since.isEmpty) return null;
  final tiles = words.heroTiles(t, year: year, rhythm: ready, figures: figures(t, year: year), many: many);
  final note = compact ? null : words.heroNote(t, rhythm: ready, many: many);
  // The estimate on, with its window, says what comes: it is the hero. Too
  // irregular, too few gaps or past, it says why, and since the last time
  // stays.
  final e = extras.estimate;
  final saysWhen = e != null && e.on && e.from != null && !e.passed;
  // Its rhythm's colour's last time (« Crise »), not another colour's (« Traces »).
  final subject = {for (final l in r?.subject ?? const <LegendModel>[]) l.color.toUpperCase()};
  final ofSubject = [for (final x in since) if (subject.contains(x.legend.color.toUpperCase())) x];
  final pool = ofSubject.isEmpty ? since : ofSubject;
  final last = saysWhen ? null : words.heroSince(t, pool.reduce((a, b) => b.daysAgo! < a.daysAgo! ? b : a));
  return Column(
    key: key,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (last != null) ...[
        StatsFrame(title: last.title, children: [StatsHero(value: last.value, side: last.side)]),
        const SizedBox(height: 10),
      ],
      _FigureTiles(tiles: tiles),
      if (note != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(note, style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted)),
        ),
    ],
  );
}

/// Only when, counted in times (Migraine, Cycle): its episodes, not its days.
bool _inTimes(TrackerDays t) => rhythmUnitOf(t) == RhythmUnit.times;

/// The days of [month] noted, in order.
List<DateTime> _daysIn(TrackerDays t, DateTime month) =>
    [for (final d in t.days) if (d.year == month.year && d.month == month.month) d]..sort();

/// [month]'s colours, each the first legend of its colour, with its days, in
/// the legend's order; colours not seen that month left out.
List<(LegendModel, int)> _perColour(TrackerDays t, DateTime month) {
  final counts = <LegendModel, int>{};
  for (final d in _daysIn(t, month)) {
    final l = legendOfColor(t.legends, t.legendOn(d)!.color) ?? t.legendOn(d)!;
    counts[l] = (counts[l] ?? 0) + 1;
  }
  return [for (final l in t.legends) if (counts[l] case final n?) (l, n)];
}

/// The first days of a tracker's month (histoire 1, écran 7): « AOÛT »,
/// « 4 nuits notées : 8 h 1 fois, 7 h 3 fois. » and its dots; then
/// « BIENTÔT, EN GRATUIT », the comparison's progress and when it comes.
Widget _monthSoFar({
  required TrackerDays t,
  required MonthVsLast m,
  required StatsWords words,
  required bool example,
  required bool compact,
}) {
  final days = _daysIn(t, m.month);
  final each = _perColour(t, m.month);
  final prev = DateTime(m.month.year, m.month.month - 1);
  final prevNoted = t.scale ? t.inScaleIn(prev) : t.notedIn(prev);
  final need = m.progress!.need;
  return Column(
    key: Key(example ? 'stats.example.monthVsLast' : 'stats.card.monthVsLast'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (days.isNotEmpty) ...[
        StatsFrame(
          title: words.month(m.month),
          children: [
            Text(words.monthSoFar(t, days.length, each), style: AppFonts.dot(fontSize: 14, color: AppColors.text)),
            if (!compact) StatsDotStrip(dots: [for (final d in days) _colorOf(t.legendOn(d)!.color)]),
          ],
        ),
        const SizedBox(height: 10),
      ],
      StatsFrame(
        key: const Key('stats.monthSoon'),
        title: words.t('statsPage.title.soon'),
        children: [
          _ProgressLine(
            key: const Key('stats.progress.monthVsLast'),
            label: words.cardTitle(t, CardId.monthVsLast),
            text: words.progressLine(t, CardId.monthVsLast, m.progress!),
            progress: m.progress!,
            color: AppColors.accent,
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              words.monthSoon(t, m.month, need, then: prevNoted < need),
              style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted),
            ),
          ),
        ],
      ),
    ],
  );
}

/// The figures, as the validated mockup draws them (Charles, 2026-12-11:
/// « pk moi j'ai pas les 3 blocs en haut ? »): side by side, of one height,
/// each its big number and its words under it; « Voir ces jours » under them.
class _FigureTiles extends StatelessWidget {
  final List<({String value, String label, String? note})> tiles;
  final Widget? seeDays;

  const _FigureTiles({super.key, required this.tiles, this.seeDays});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(builder: (context, box) {
          // Each tile's room for its words: its share of the row, less its gaps, padding and border.
          final inner = (box.maxWidth - 8 * (tiles.length - 1)) / tiles.length - 14;
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, tile) in tiles.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: MergeSemantics(
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
                        decoration: BoxDecoration(
                          color: AppColors.shell,
                          border: Border.all(color: AppColors.shellBorder),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                tile.value,
                                maxLines: 1,
                                textAlign: TextAlign.center,
                                style: AppFonts.dot(fontSize: 24, color: AppColors.text),
                              ),
                            ),
                            const SizedBox(height: 2),
                            _WholeWords(tile.label, width: inner, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted)),
                            if (tile.note case final note?)
                              _WholeWords(note, width: inner, style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
          }),
          ?seeDays,
        ],
      );
}

/// Centred words that never break inside a word: in a large text, a word
/// wider than its tile (« habituelle » at 2×) shrinks the whole text to fit
/// it, rather than splitting as « ha / bituelle ».
class _WholeWords extends StatelessWidget {
  final String text;
  final TextStyle style;

  /// The room it has: the tiles measure it, as their [IntrinsicHeight] allows
  /// no [LayoutBuilder] inside.
  final double width;
  const _WholeWords(this.text, {required this.style, required this.width});

  @override
  Widget build(BuildContext context) {
        final scaler = MediaQuery.textScalerOf(context);
        var effective = DefaultTextStyle.of(context).style.merge(style);
        if (MediaQuery.boldTextOf(context)) effective = effective.merge(const TextStyle(fontWeight: FontWeight.bold));
        var widest = 0.0;
        for (final word in text.split(' ')) {
          final painter = TextPainter(
            text: TextSpan(text: word, style: effective),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          widest = math.max(widest, painter.width);
          painter.dispose();
        }
        final fit = widest > width ? width / widest : 1.0;
        final size = style.fontSize!;
        return Text(
          text,
          textAlign: TextAlign.center,
          style: style,
          textScaler: fit < 1 ? TextScaler.linear(scaler.scale(size) / size * fit * 0.98) : null,
        );
  }
}

/// Only when, in days, two colours or more: the rhythm's choice of colour
/// sits in « Ce que disent … », and its progress with it while it is on its
/// way (the page puts its example under that card).
bool rhythmPickable(TrackerDays t) =>
    t.occasional && inSentences(t, CardId.rhythm) && [for (final l in _shown(t)) if (!l.nothing) l].length >= 2;

Widget _seeDays(Key key, StatsWords words, VoidCallback onTap) => Align(
      alignment: Alignment.centerLeft,
      child: PressScale(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // A finger's target (44 pt), the words at its middle.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Align(
            alignment: Alignment.centerLeft,
            widthFactor: 1,
            heightFactor: 1,
            child: Text(words.t('statsPage.seeDays'), style: AppFonts.dot(fontSize: 12, color: AppColors.accent)),
          ),
        ),
      ),
    );

Color _colorOf(String hex) => LegendPreview.colorOf(hex);

Color _firstColor(TrackerDays t) => t.legends.isEmpty ? AppColors.accent : _colorOf(t.legends.first.color);

/// The legends a chart draws: the first of each colour.
List<LegendModel> _shown(TrackerDays t) => [for (final l in t.legends) if (identical(legendOfColor(t.legends, l.color), l)) l];

/// The rhythm's subject in a sentence: its one colour, or the tracker.
LegendModel _subjectAsLegend(TrackerDays t, RhythmCard r) => r.subject.length == 1
    ? r.subject.single
    : LegendModel(id: '', pageId: t.page.id, color: '', label: t.page.title, position: 0, createdAt: '');

/// The rhythm subject's colour: its first legend's, else the tracker's first.
Color _subjectColor(TrackerDays t, RhythmCard r) => r.subject.isEmpty ? _firstColor(t) : _colorOf(r.subject.first.color);

/// « Les 60 derniers jours (et la suite) » (lot 3): a strip of days, the
/// subject's in their colour, the window to come dotted in the subject's,
/// the others empty as the grid draws them; three dates under it (the first
/// day, the middle, today) and its key.
class _Band extends StatelessWidget {
  final TrackerDays t;
  final StatsWords words;
  final List<BandDay> days;
  final LegendModel subject;
  final Color color;
  const _Band({super.key, required this.t, required this.words, required this.days, required this.subject, required this.color});

  static const _perRow = 30;

  @override
  Widget build(BuildContext context) {
    final window = days.any((d) => d.window);
    final title = words.bandTitle(days.last.day.isAfter(t.today));
    final windowDays = [for (final d in days) if (d.window) d.day];
    // A screen reader hears the band in words: its subject's days, the window.
    final label = [
      words.bandLabel(title, subject.label, days.where((d) => d.legend != null).length),
      if (windowDays.isNotEmpty) words.bandWindowLabel(windowDays.first, windowDays.last),
    ].join(' ');
    // As the Cycle mockup: rows of 30 dots, each with its first day — the 60
    // days to today, then the suite, filled to its 30 days.
    final rows = <List<BandDay>>[
      for (var i = 0; i < days.length; i += _perRow) days.sublist(i, math.min(i + _perRow, days.length)),
    ];
    final last = rows.last;
    if (last.first.day.isAfter(t.today)) {
      while (last.length < _perRow) {
        final d = last.last.day;
        last.add(BandDay(DateTime.utc(d.year, d.month, d.day + 1), null, false));
      }
    }
    final dateStyle = AppFonts.dot(fontSize: 10, color: AppColors.textMuted);
    var margin = 44.0;
    for (final row in rows) {
      var effective = DefaultTextStyle.of(context).style.merge(dateStyle);
      if (MediaQuery.boldTextOf(context)) effective = effective.merge(const TextStyle(fontWeight: FontWeight.bold));
      final painter = TextPainter(
        text: TextSpan(text: words.dateShort(row.first.day), style: effective),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      margin = math.max(margin, painter.width.ceilToDouble() + 6);
      painter.dispose();
    }
    String iso(DateTime d) => d.toIso8601String().substring(0, 10);
    Widget dot(BandDay d, double size) {
      if (d.legend != null) {
        final today = d.day == t.today;
        return Container(
          key: Key('stats.band.day.${iso(d.day)}'),
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: _colorOf(d.legend!.color),
            shape: BoxShape.circle,
            border: today ? Border.all(color: AppColors.text, width: 1) : null,
          ),
        );
      }
      if (d.window) {
        return SizedBox(
          key: Key('stats.band.window.${iso(d.day)}'),
          width: size,
          height: size,
          child: CustomPaint(painter: _DashedRing(color: color)),
        );
      }
      // Today an open ring; a day to come lighter than a day past.
      final future = d.day.isAfter(t.today);
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: future ? null : AppColors.dotEmpty,
          shape: BoxShape.circle,
          border: Border.all(color: d.day == t.today ? AppColors.textMuted : AppColors.dotBorder, width: d.day == t.today ? 1.2 : 1),
        ),
      );
    }
    final content = Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title.toUpperCase(), style: AppFonts.pixel(fontSize: 9, color: AppColors.textMuted)),
          const SizedBox(height: 6),
          for (final (i, row) in rows.indexed)
            Padding(
              key: Key('stats.band.row.$i'),
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(width: margin, child: Text(words.dateShort(row.first.day), maxLines: 1, style: dateStyle)),
                  Expanded(
                    child: LayoutBuilder(builder: (context, box) {
                      final cell = box.maxWidth / _perRow;
                      final size = math.min(8.0, cell - 1.5);
                      return Row(
                        children: [for (final d in row) SizedBox(width: cell, child: Center(child: dot(d, size)))],
                      );
                    }),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                _Dot(color: color, size: 8),
                const SizedBox(width: 4),
                Flexible(child: Text(subject.label, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted))),
              ]),
              if (window)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(width: 8, height: 8, child: CustomPaint(painter: _DashedRing(color: color))),
                  const SizedBox(width: 4),
                  Flexible(child: Text(words.t('statsPage.band.window'), style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted))),
                ]),
            ],
          ),
        ],
      ),
    );
    return Semantics(container: true, label: label, child: ExcludeSemantics(child: content));
  }
}

/// A day of the window, as the mockup: a dashed ring in [color].
class _DashedRing extends CustomPainter {
  final Color color;
  const _DashedRing({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final r = size.shortestSide / 2 - 0.5;
    final c = size.center(Offset.zero);
    const dashes = 8;
    for (var i = 0; i < dashes; i++) {
      final from = i * 2 * math.pi / dashes;
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), from, math.pi / dashes, false, paint);
    }
  }

  @override
  bool shouldRepaint(_DashedRing old) => old.color != color;
}

/// « 4 / 7 nuits » and a bar in the tracker's first colour.
class _ProgressLine extends StatelessWidget {
  final String text;
  final Progress progress;
  final Color color;

  /// What is on its way, at the left; [text] (« 4 / 7 nuits ») then at the right.
  final String? label;
  const _ProgressLine({super.key, required this.text, required this.progress, required this.color, this.label});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label == null)
            Text(text, style: AppFonts.dot(fontSize: 14, color: AppColors.text))
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(label!, style: AppFonts.dot(fontSize: 14, color: AppColors.text))),
                const SizedBox(width: 8),
                Text(text, style: AppFonts.dot(fontSize: 13, color: AppColors.textMuted)),
              ],
            ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Container(
              height: 6,
              color: AppColors.dotEmpty,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: progress.need == 0 ? 0 : (progress.have / progress.need).clamp(0.0, 1.0),
                child: Container(color: color),
              ),
            ),
          ),
        ],
      );
}

/// A colour's dot and its label before a sentence.
class _Labelled extends StatelessWidget {
  final LegendModel legend;
  final String text;
  const _Labelled({required this.legend, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 3), child: _Dot(color: _colorOf(legend.color))),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${legend.label}  ', style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
                  TextSpan(text: text, style: AppFonts.dot(fontSize: 13, color: AppColors.textMuted)),
                ]),
              ),
            ),
          ],
        ),
      );
}

/// A row of « Chaque couleur »: dot, label, its days, its detail at the right.
class _ColourRow extends StatelessWidget {
  final LegendModel legend;
  final String days, detail;
  final String? under;
  const _ColourRow({super.key, required this.legend, required this.days, required this.detail, this.under});

  /// [text] on one line as a Text lays it out here: the inherited style,
  /// the text size, bold text when it is on.
  static double _width(BuildContext context, String text, TextStyle style) {
    var effective = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) effective = effective.merge(const TextStyle(fontWeight: FontWeight.bold));
    final painter = TextPainter(
      text: TextSpan(text: text, style: effective),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final labelStyle = AppFonts.dot(fontSize: 13, color: AppColors.text);
    final detailStyle = AppFonts.dot(fontSize: 12, color: AppColors.textMuted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: LayoutBuilder(builder: (context, constraints) {
        // On one row when the label, its days and the detail fit; else (a
        // large text, a long label) the detail goes under the label, which
        // keeps its line.
        final label = 10 + 8 + _width(context, legend.label, labelStyle);
        final withDays = label + 8 + _width(context, days, labelStyle);
        final oneRow = withDays + 10 + _width(context, detail, detailStyle) <= constraints.maxWidth;
        // Longer still: the label alone on its line, its days with the detail under it.
        final daysBeside = oneRow || withDays <= constraints.maxWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _Dot(color: _colorOf(legend.color)),
                const SizedBox(width: 8),
                // The only flexible child: its days and its detail sit flush right.
                Expanded(child: Text(legend.label, style: labelStyle)),
                if (daysBeside) ...[const SizedBox(width: 8), Text(days, style: labelStyle)],
                if (oneRow) ...[
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 170),
                    child: Text(detail, textAlign: TextAlign.right, style: detailStyle),
                  ),
                ],
              ],
            ),
            if (!oneRow)
              Padding(
                padding: const EdgeInsets.only(left: 18, top: 2),
                child: Text(daysBeside ? detail : '$days · $detail', style: detailStyle),
              ),
            if (under != null)
              Padding(
                padding: const EdgeInsets.only(left: 18, top: 2),
                child: Text(under!, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted)),
              ),
          ],
        );
      }),
    );
  }
}

class _Dot extends StatelessWidget {
  final Color color;
  final double size;
  final Border? border;
  const _Dot({required this.color, this.size = 10, this.border});

  @override
  Widget build(BuildContext context) => Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle, border: border));
}

/// « Pas noté » as the grid draws its empty dots, outlined: on a card the
/// fill alone can be the card's own colour (dark themes).
BoxDecoration get _notNotedLook => BoxDecoration(color: AppColors.dotEmpty, border: Border.all(color: AppColors.dotBorder));

/// Each colour's share in one bar, then each colour with its count.
class _Shares extends StatelessWidget {
  final List<LegendModel> legends;
  final Map<String, int> counts;
  const _Shares({super.key, required this.legends, required this.counts});

  @override
  Widget build(BuildContext context) {
    final shown = [for (final l in legends) if ((counts[l.id] ?? 0) > 0) l];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (shown.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 10,
              child: Row(children: [for (final l in shown) Expanded(flex: counts[l.id]!, child: Container(color: _colorOf(l.color)))]),
            ),
          ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          children: [
            for (final l in legends)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Dot(color: _colorOf(l.color), size: 8),
                  const SizedBox(width: 4),
                  Text('${l.label} ${counts[l.id] ?? 0}', style: AppFonts.dot(fontSize: 12, color: AppColors.text)),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

/// The colours of a chart, and « pas noté » drawn as the empty dots.
class _Key extends StatelessWidget {
  final List<LegendModel> legends;
  final String notNoted;
  const _Key({required this.legends, required this.notNoted});

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 10,
        runSpacing: 4,
        children: [
          for (final (color, label, border) in [
            for (final l in legends) (_colorOf(l.color), l.label, null),
            (AppColors.dotEmpty, notNoted, _notNotedLook.border as Border?),
          ])
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [_Dot(color: color, size: 8, border: border), const SizedBox(width: 4), Text(label, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted))],
            ),
        ],
      );
}

/// « Mois par mois »: a bar per month, each colour's share of its days and
/// (every day) the days not noted; with values, the month's average (0 to
/// 10 h) in its nearest level's colour.
class _MonthBars extends StatelessWidget {
  final TrackerDays t;
  final List<MonthBars> bars;
  final List<String> names;
  const _MonthBars({super.key, required this.t, required this.bars, required this.names});

  static const _height = 72.0;

  @override
  Widget build(BuildContext context) {
    final shown = _shown(t);
    final most = bars.fold<int>(1, (n, b) => math.max(n, b.counts.values.fold<int>(0, (a, c) => a + c) + b.notNoted));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final b in bars)
          Expanded(
            child: Column(
              children: [
                SizedBox(
                  height: _height,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      widthFactor: 0.62,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (b.notNoted > 0) Container(height: _height * b.notNoted / most, decoration: _notNotedLook),
                            for (final l in shown.reversed)
                              if ((b.counts[l.id] ?? 0) > 0) Container(height: _height * b.counts[l.id]! / most, color: _colorOf(l.color)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(names[b.month.month - 1], style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
              ],
            ),
          ),
      ],
    );
  }
}

/// « Jour de la semaine »: each weekday's colours over the 12 months.
class _Weekdays extends StatelessWidget {
  final TrackerDays t;
  final Map<int, Map<String, int>> counts;

  /// Sommeil: each day's average night — one bar at its height, in its
  /// nearest level's colour (« Par jour de la semaine (durée moyenne) »).
  final Map<int, ({int minutes, LegendModel nearest})?>? averages;
  final List<String> names;
  const _Weekdays({super.key, required this.t, required this.counts, required this.names, this.averages});

  static const _height = 64.0;

  @override
  Widget build(BuildContext context) {
    final shown = _shown(t);
    final totals = {for (var d = 1; d <= 7; d++) d: counts[d]!.values.fold<int>(0, (a, c) => a + c)};
    final most = totals.values.fold<int>(1, math.max);
    // The average bars: from a quarter-step under the shortest level to the
    // longest, so an hour's difference shows.
    final values = [for (final l in t.levels) ?valueOf(t, l)?.value];
    final top = values.isEmpty ? 1 : values.reduce(math.max);
    final floor = values.isEmpty ? 0 : values.reduce(math.min) - (top - values.reduce(math.min)) / 4;
    Widget bar(int d) {
      final avg = averages?[d];
      if (averages != null) {
        return Container(
          key: Key('stats.weekday.bar.$d'),
          height: avg == null ? 0 : _height * ((avg.minutes - floor) / (top - floor)).clamp(0.05, 1.0),
          color: avg == null ? AppColors.dotEmpty : _colorOf(avg.nearest.color),
        );
      }
      return Column(
        key: Key('stats.weekday.bar.$d'),
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final l in shown.reversed)
            if ((counts[d]![l.id] ?? 0) > 0) Container(height: _height * counts[d]![l.id]! / most, color: _colorOf(l.color)),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var d = 1; d <= 7; d++)
          Expanded(
            child: Column(
              children: [
                SizedBox(
                  height: _height,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      widthFactor: 0.55,
                      child: ClipRRect(borderRadius: BorderRadius.circular(3), child: bar(d)),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(names[d - 1], style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
                // Its days under its letter, as the mockups (« L 13 »).
                Text('${totals[d]}', key: Key('stats.weekday.count.$d'), style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
              ],
            ),
          ),
      ],
    );
  }
}

/// « Rythme de … » (only when): the whole tracker or one of its colours,
/// never its « rien » colour.
class _SubjectPicker extends StatelessWidget {
  final TrackerDays t;
  final StatsWords words;
  final ValueChanged<String?> onSubject;
  const _SubjectPicker({required this.t, required this.words, required this.onSubject});

  @override
  Widget build(BuildContext context) {
    final choices = [for (final l in _shown(t)) if (!l.nothing) l];
    final current = choices.where((l) => l.id == t.page.rhythmLegendId).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: PopupMenuButton<String>(
        key: const Key('stats.subject'),
        onSelected: (id) => onSubject(id.isEmpty ? null : id),
        color: AppColors.shell,
        itemBuilder: (_) => [
          PopupMenuItem(value: '', child: Text(words.t('statsPage.rhythm.all'), style: AppFonts.dot(fontSize: 13, color: AppColors.text))),
          for (final l in choices)
            PopupMenuItem(
              value: l.id,
              child: Row(children: [_Dot(color: _colorOf(l.color)), const SizedBox(width: 8), Text(l.label, style: AppFonts.dot(fontSize: 13, color: AppColors.text))]),
            ),
        ],
        child: Row(
          children: [
            Flexible(
              child: Text(
                current == null ? words.t('statsPage.rhythm.all') : words.t('statsPage.rhythm.of').replaceAll('{label}', current.label),
                style: AppFonts.dot(fontSize: 13, color: AppColors.accent),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(Icons.arrow_drop_down, size: 18, color: AppColors.accent),
          ],
        ),
      ),
    );
  }
}

/// « Les dernières fois »: date, intensity, the gap before, the first, the one
/// going on; a gap set aside greyed, with « Le compter ».
class _Recent extends StatelessWidget {
  final TrackerDays t;
  final StatsWords words;
  final List<EpisodeLine> recent;
  final ValueChanged<DateTime>? onCount;
  const _Recent({required this.t, required this.words, required this.recent, required this.onCount});

  /// The date column: as wide as the list's longest date and a 6 pt gap
  /// (« 17 septembre » no longer breaks in two nor touches its dot), 74 at
  /// least so the dots line up as before, half the row at most when the
  /// text is very large.
  double _dateWidth(BuildContext context, TextStyle style, double rowWidth) {
    final scaler = MediaQuery.textScalerOf(context);
    // Measured as the Text lays it out: the inherited style merged under its
    // own, and the system's bold text when it is on.
    var effective = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) effective = effective.merge(const TextStyle(fontWeight: FontWeight.bold));
    var widest = 74.0;
    for (final e in recent) {
      final painter = TextPainter(text: TextSpan(text: words.date(e.start), style: effective), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)..layout();
      widest = math.max(widest, painter.width.ceilToDouble() + 6);
      painter.dispose();
    }
    return math.min(widest, rowWidth * 0.5);
  }

  @override
  Widget build(BuildContext context) {
    final dateStyle = AppFonts.dot(fontSize: 12, color: AppColors.text);
    return Padding(
        padding: const EdgeInsets.only(top: 8),
        // In the largest text the row is shared: the date half at most, the
        // gap column (« Le compter » under its count) a third at most, the
        // rest for the level between — nothing overflows.
        child: LayoutBuilder(builder: (context, constraints) {
          final row = constraints.maxWidth;
          final dateWidth = _dateWidth(context, dateStyle, row);
          return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // As the mockups draw it, a table: the date, the day's dot and
            // its level (« en cours » after it), the gap at the right — « la
            // 1re », « 22 j », a gap set aside greyed « 59 j · ignoré ».
            for (final (i, e) in recent.reversed.indexed)
              Container(
                key: Key('stats.recent.${e.start.toIso8601String().substring(0, 10)}'),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: i == recent.length - 1
                    ? null
                    : BoxDecoration(border: Border(bottom: BorderSide(color: Color.lerp(AppColors.shellBorder, AppColors.shell, 0.4)!))),
                // On one line with the gap; « Le compter » under it.
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: dateWidth, child: Text(words.date(e.start), style: dateStyle)),
                    if (t.page.template == 'cycle')
                      // Cycle, as its mockup: a dot for each day of the episode.
                      Expanded(
                        child: Wrap(
                          spacing: 3,
                          runSpacing: 3,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (var day = e.start; !day.isAfter(e.end); day = DateTime.utc(day.year, day.month, day.day + 1))
                              Padding(
                                key: Key('stats.recent.dot.${day.toIso8601String().substring(0, 10)}'),
                                padding: const EdgeInsets.only(top: 4),
                                child: StatsDot(
                                  color: switch (t.legendOn(day)) { final l? when !l.nothing => _colorOf(l.color), _ => null },
                                  size: 8,
                                ),
                              ),
                            if (e.ongoing)
                              Text(words.t('statsPage.rhythm.ongoing'), style: AppFonts.dot(fontSize: 12, color: AppColors.text)),
                          ],
                        ),
                      )
                    else ...[
                      if (e.intensity != null) ...[
                        Padding(padding: const EdgeInsets.only(top: 5), child: _Dot(color: _colorOf(e.intensity!.color), size: 8)),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          [if (e.intensity != null) e.intensity!.label, if (e.ongoing) words.t('statsPage.rhythm.ongoing')].join(' · '),
                          style: AppFonts.dot(fontSize: 12, color: AppColors.text),
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    // The gap column, at the right: its count, and under a gap
                    // set aside its « Le compter » (a finger's 44 pt). A third
                    // of the row at most: the largest text never overflows.
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: row * 0.35),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            e.first
                                ? words.t('statsPage.rhythm.first')
                                : [
                                    if (e.gapBefore != null) words.t('statsPage.rhythm.gap').replaceAll('{n}', '${e.gapBefore}'),
                                    if (e.ignored) words.t('statsPage.rhythm.ignored'),
                                  ].join(' · '),
                            textAlign: TextAlign.right,
                            style: AppFonts.dot(
                              fontSize: 12,
                              color: e.ignored ? Color.lerp(AppColors.textMuted, AppColors.shell, 0.45) : AppColors.textMuted,
                            ),
                          ),
                          if (e.ignored && onCount != null)
                            PressScale(
                              key: Key('stats.count.${e.start.toIso8601String().substring(0, 10)}'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () => onCount!(e.start),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  widthFactor: 1,
                                  heightFactor: 1,
                                  child: Text(
                                    words.t('statsPage.rhythm.count'),
                                    textAlign: TextAlign.right,
                                    style: AppFonts.dot(fontSize: 12, color: AppColors.accent),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (onCount != null)
              if ([for (final e in recent.reversed) if (e.ignored && e.gapBefore != null) e.gapBefore!]
                  case final gaps when gaps.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(words.ignoredWhy(gaps), style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted)),
              ),
          ],
        );
        }),
    );
  }
}
