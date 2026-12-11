import 'dart:math' as math;

import '../models/legend_model.dart';
import '../models/page_model.dart';
import '../providers/language_provider.dart';
import 'rhythm.dart';
import 'stats.dart';
import 'stats_cards.dart';
import 'stats_links.dart';
import 'stats_questions.dart';
import 'tracker_catalogue.dart';
import 'tracker_shape.dart';

/// The words of the Stats page (chantier 5, lot 2, task 5), in four
/// languages: one's own tracker's labels stay as written — never agreed in
/// gender or number, never elided (« L1 ou L2 : 8 jours sur 8 ») — and a
/// template with its shape speaks in its own words (Sommeil in nights and
/// hours).

/// A line of the free list: a stat's title, and its muted line under it.
typedef FreeLine = ({String title, String? sub});


/// A Premium hero's words: its title, its big value, what sits beside it.
typedef HeroText = ({String title, String value, String? side});


/// An entry of « Ce que disent vos nuits »: its sentence, then its counts.
typedef EntryText = ({String headline, String? counts});

class StatsWords {
  final Language lang;
  StatsWords(this.lang);

  String t(String key) => LanguageProvider.textOf(lang, key) ?? key;
  String _fill(String key, Map<String, Object> values) {
    var s = t(key);
    for (final e in values.entries) {
      s = s.replaceAll('{${e.key}}', '${e.value}');
    }
    return s;
  }

  /// The gaps set aside, in one sentence: « Écarts de 52, 74 et 110 j
  /// ignorés… » — one note under « Les dernières fois », never one per gap.
  String ignoredWhy(List<int> gaps) {
    final head = gaps.take(gaps.length - 1).join(t('statsPage.comma'));
    final n = gaps.length == 1 ? '${gaps.single}' : '$head${t('statsPage.link.and')}${gaps.last}';
    return _fill(gaps.length == 1 ? 'statsPage.rhythm.ignoredWhy' : 'statsPage.rhythm.ignoredWhy.many', {'n': n});
  }

  /// [n] with its noun, one or other: « 1 jour », « 8 nuits ».
  String count(int n, String unit) => '$n ${unitWord(n, unit)}';
  String unitWord(int n, String unit) => t('statsPage.unit.$unit.${_one(n) ? 'one' : 'other'}');

  /// The singular's numbers: 1, and 0 too in French (« 0 jour », CLDR).
  bool _one(int n) => n == 1 || (n == 0 && lang == Language.fr);

  /// Minutes as each language writes a duration.
  String duration(int minutes) {
    final h = minutes ~/ 60, m = minutes % 60;
    final mm = m.toString().padLeft(2, '0');
    return switch (lang) {
      Language.fr => h == 0 ? '$m min' : (m == 0 ? '$h h' : '$h h $mm'),
      Language.en => h == 0 ? '${m}m' : (m == 0 ? '${h}h' : '${h}h ${m}m'),
      Language.zhCN => h == 0 ? '$m分钟' : (m == 0 ? '$h小时' : '$h小时$m分'),
      Language.zhTW => h == 0 ? '$m分鐘' : (m == 0 ? '$h小時' : '$h小時$m分'),
    };
  }

  String decimal(double x) {
    final s = x.toStringAsFixed(1);
    return lang == Language.fr ? s.replaceAll('.', ',') : s;
  }

  /// A whole number bare (« 3 »), else one decimal (« 2,6 »).
  /// French says « 1,5 jour » under 2, « 2 jours » from 2; English « 1 day »
  /// only for 1 — the figure as shown, rounded.
  bool _shownUnder2(double x) {
    final r = (x * 10).round() / 10;
    return lang == Language.fr ? r < 2 : r == 1;
  }

  String number(double x) {
    // One decimal at most, and none when it rounds to a whole: « 6 », « 4,2 ».
    final r = (x * 10).round() / 10;
    return r == r.roundToDouble() ? '${r.round()}' : decimal(r);
  }

  /// The day of a month as a sentence says it: « 1er », « 1st », « 23rd ».
  String dayOfMonth(int n) => switch (lang) {
        Language.fr => n == 1 ? '1er' : '$n',
        Language.en => '$n${n % 100 >= 11 && n % 100 <= 13 ? 'th' : const {1: 'st', 2: 'nd', 3: 'rd'}[n % 10] ?? 'th'}',
        _ => '$n',
      };

  String month(DateTime m) => t('date.month.${m.month}');

  /// « de juin », « d'avril » in French; the month alone elsewhere.
  String ofMonth(DateTime m) {
    final name = month(m);
    if (lang != Language.fr) return name;
    return RegExp('^[aeiouyâéèêô]').hasMatch(name) ? "d'$name" : 'de $name';
  }
  String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
  String date(DateTime d) => switch (lang) {
        Language.fr => '${dayOfMonth(d.day)} ${month(d)}',
        Language.en => '${month(d)} ${d.day}',
        _ => '${d.month}月${d.day}日',
      };

  /// A date, with its year when not [today]'s.
  String dateIn(DateTime d, DateTime today) => d.year == today.year
      ? date(d)
      : switch (lang) {
          Language.fr => '${date(d)} ${d.year}',
          Language.en => '${month(d)} ${d.day}, ${d.year}',
          _ => '${d.year}年${date(d)}',
        };

  /// « A ou B », « A or B », « A或B ».
  String _or(List<String> items) => items.join(t('statsPage.or'));

  /// The noun a tracker counts in: nights for Sommeil with its shape, else days.
  /// The noun of [d]'s days: nights for a Sommeil that keeps its shape.
  String unitOf(TrackerDays d) => _template(d)?.id == 'sleep' ? 'night' : 'day';

  TrackerTemplate? _template(TrackerDays d) {
    final shape = shapeOf(d.page, d.legends);
    return shape.badge == ShapeBadge.template ? shape.template : null;
  }

  /// Under the title: where the words come from; in a store trial its day
  /// instead (« Modèle Sommeil · essai, jour 4 »), for only when that it is
  /// (« Tracker perso · seulement quand ça arrive »).
  String badge(TrackerDays d, {int? trialDay}) {
    final shape = shapeOf(d.page, d.legends);
    final name = shape.template?.title(lang) ?? '';
    final suffix = trialDay != null
        ? _fill('statsPage.badge.trial', {'n': trialDay})
        : d.occasional
            ? t('statsPage.badge.occasional')
            : null;
    if (suffix != null) {
      final head = switch (shape.badge) {
        ShapeBadge.template => _fill('statsPage.badge.templateName', {'name': name}),
        ShapeBadge.left => _fill('statsPage.badge.left', {'name': name}),
        ShapeBadge.custom => t('statsPage.badge.customName'),
      };
      return '$head · $suffix';
    }
    return switch (shape.badge) {
      ShapeBadge.template => _fill('statsPage.badge.template', {'name': name}),
      ShapeBadge.left => _fill('statsPage.badge.left', {'name': name}),
      ShapeBadge.custom => t('statsPage.badge.custom'),
    };
  }

  /// The badge's border: dashed but for a template with its shape.
  bool badgeDashed(TrackerDays d) => shapeOf(d.page, d.legends).badge != ShapeBadge.template;

  String title(String card) => t('statsPage.title.$card');

  /// [id]'s title in [d]'s words: a template's own card by its template,
  /// « Combien de fois » for kinds, « Rythme de … » for a chosen subject.
  String cardTitle(TrackerDays d, CardId id) => switch (id) {
        CardId.special => title(switch (d.page.template) {
            'sleep' => 'shortNights',
            'spending' => 'noSpendDays',
            _ => 'longestWithoutRest',
          }),
        CardId.howMany => d.occasional && d.scale && rhythmUnitOf(d) == RhythmUnit.days
            ? whenTitle(d)
            : title(d.scale ? 'howMany' : 'howManyKinds'),
        CardId.rhythm => switch (d.legends.where((l) => l.id == d.page.rhythmLegendId && !l.nothing).firstOrNull) {
            final l? when d.occasional => _fill('statsPage.rhythm.of', {'label': l.label}),
            _ => title('rhythm'),
          },
        CardId.estimate => title(_cycle(d) ? 'estimateCycle' : 'estimate'),
        CardId.hero => title('hero.${heroKind(d)}'),
        CardId.sentences => sentencesTitle(d),
        CardId.monthByMonth => monthChartTitle(d),
        CardId.monthLevel when chartsInHours(d) => t('statsPage.nightsAverage.title'),
        CardId.weekday when chartsInHours(d) => title('weekday.sleep'),
        _ => title(id.name),
      };

  /// The month chart in the tracker's words, as the mockups: « Nuits notées
  /// par mois, par durée » (Sommeil), « Jours de lecture par mois » (only
  /// when, a template's days), « Jours notés par mois, par niveau / par
  /// couleur ».
  String monthChartTitle(TrackerDays d) {
    final id = _template(d)?.id;
    if (id == 'sleep') return title('monthByMonth.sleep');
    if (d.occasional && const {'exercise', 'reading', 'study', 'spending'}.contains(id)) {
      return _fill('statsPage.title.monthByMonth.with', {'with': t('statsPage.with.$id')});
    }
    return title(d.scale ? 'monthByMonth.scale' : 'monthByMonth.kinds');
  }

  /// The hero a tracker gets when its month level is not it: every day ·
  /// kinds (« kinds »), only when in days at a level (« month ») or in kinds
  /// (« week »), in times (« times »).
  String heroKind(TrackerDays d) => !d.occasional
      ? 'kinds'
      : rhythmUnitOf(d) == RhythmUnit.times
          ? 'times'
          : (d.scale ? 'month' : 'week');

  /// « Ce que disent vos nuits », « Ce que dit votre lecture », « Ce que dit
  /// Énergie ».
  String sentencesTitle(TrackerDays d) => switch (_template(d)?.id) {
        final id? when const {'sleep', 'mood', 'exercise', 'reading', 'habits', 'cycle', 'study', 'spending', 'emotions'}.contains(id) =>
          t('statsPage.title.sentences.$id'),
        _ => _fill('statsPage.title.sentences.other', {'name': d.page.title}),
      };

  /// What Premium adds, named in the free list on the person's own days:
  /// [id]'s title (Sommeil's month by month as its nights in hours), then
  /// its progress under its threshold, or since when a card without
  /// threshold counts the days (« Mois par mois — depuis le 1er janvier »).
  /// A stat of the free list: its title in the tracker's words, and under
  /// it its progress, since when it counts, or what it tells.
  FreeLine freeItem(TrackerDays d, CardId id, {required int year, Set<DateTime> counted = const {}}) {
    // Sommeil's « Votre nuit moyenne, mois par mois » (the mockup): its month's average, in hours.
    final hours = id == CardId.monthLevel && chartsInHours(d);
    final title = cardTitle(d, id);
    if (readiness(d, id, year: year, legendId: d.occasional ? d.page.rhythmLegendId : null, counted: counted) case final p?) {
      return (title: title, sub: progressLine(d, id, p));
    }
    final from = hours || const [CardId.monthByMonth, CardId.weekday, CardId.colours, CardId.counts].contains(id)
        // Month by month, as its chart: from the year shown's start (or the tracker's).
        ? countedFrom(d, year: year, yearShown: id == CardId.monthByMonth || hours)
        : null;
    final since = from == null ? null : _fill('statsPage.since.from', {'date': dateIn(from, d.today)});
    if (hours) return (title: title, sub: since == null ? t('statsPage.inHours') : _fill('statsPage.inHoursSince', {'since': since}));
    return (title: title, sub: since ?? _tells(id, d));
  }

  /// A Premium card not ready, at the left of its progress: « Prête dès 7
  /// nuits dans le mois » (the mockup), « Prête dès 3 écarts ».
  String readyFrom(TrackerDays d, CardId id, Progress p) {
    final unit = switch (id) {
      CardId.trend => 'recentMonth',
      CardId.rhythm || CardId.estimate => 'gap',
      CardId.howMany => 'day',
      _ => unitOf(d),
    };
    // Counted in the month: the month's average, and the hero but the days a week.
    final inMonth = id == CardId.monthLevel || (id == CardId.hero && !(d.occasional && !d.scale));
    return _fill(inMonth ? 'statsPage.readyFrom.month' : 'statsPage.readyFrom', {'n': count(p.need, unit)});
  }

  /// Over the example under a card not ready: « À quoi elle ressemblera »
  /// (« il », a link).
  String exampleTitle(CardId id) => t(id == CardId.links ? 'statsPage.example.underLink' : 'statsPage.example.under');

  /// What a ready stat tells, in the free list (« combien, quand, et depuis quand »).
  String? _tells(CardId id, TrackerDays d) => switch (id) {
        CardId.hero => t('statsPage.tells.hero.${heroKind(d)}'),
        CardId.monthLevel || CardId.trend || CardId.howMany || CardId.special || CardId.monthByMonth || CardId.weekday ||
        CardId.rhythm || CardId.colours || CardId.counts || CardId.estimate || CardId.links =>
          t('statsPage.tells.${id.name}'),
        _ => null,
      };

  /// The free list's lines for [id] (lot 3's [extras]): the estimate only
  /// when on — its progress, or the card ready and regular; each link by its
  /// other tracker, or where the closest pair stands; any other card, its
  /// [freeItem] ([counted]: the gaps counted back, « Le compter »).
  List<FreeLine> freeItems(
    TrackerDays d,
    CardId id, {
    required int year,
    StatsExtras extras = StatsExtras.none,
    Set<DateTime> counted = const {},
  }) =>
      switch (id) {
        CardId.estimate => switch (extras.estimate) {
            Estimate(on: true, :final progress?) => [(title: cardTitle(d, id), sub: progressLine(d, id, progress))],
            Estimate(on: true, irregular: false) => [(title: cardTitle(d, id), sub: _tells(id, d))],
            _ => const [],
          },
        CardId.links when extras.links.links.isNotEmpty => [for (final o in extras.linkedTo(d)) freeLink(o)],
        CardId.links => switch (extras.links.nearest) {
            final n? when extras.links.without.isEmpty => [(title: cardTitle(d, id), sub: linkProgress(n, d))],
            _ => [(title: cardTitle(d, id), sub: _tells(id, d))],
          },
        _ => [freeItem(d, id, year: year, counted: counted)],
      };

  /// The band for a screen reader: « Les 60 derniers jours et la suite :
  /// Abondantes, 8 jours. » and its window, « Fenêtre probable : du 21 mars
  /// au 23 mars. »
  String bandLabel(String title, String subject, int n) => _fill('statsPage.band.label', {'title': title, 'subject': subject, 'n': count(n, 'day')});
  String bandWindowLabel(DateTime from, DateTime to) => _fill('statsPage.band.labelWindow', {'from': date(from), 'to': date(to)});

  /// A link's days for the grid: its condition's days « on », named by it.
  GridHighlight linkHighlight(TrackerLink l) => GridHighlight(days: l.days, title: linkSide(l.condition));

  /// [id]'s [days] for the grid, with its title and noun.
  GridHighlight highlightOf(TrackerDays d, CardId id, Set<DateTime> days) => GridHighlight(days: days, title: cardTitle(d, id), nights: unitOf(d) == 'night');

  /// The grid's banner: the card, its days in the year shown, then in the
  /// other years (« … : 8 jours en 2026 · 10 jours en 2025 »).
  String gridBanner(GridHighlight h, {required int year}) {
    final others = {for (final d in h.days) d.year}..remove(year);
    final list = [
      for (final y in [year, ...others.toList()..sort()])
        _fill('statsPage.grid.in', {'n': count(h.days.where((d) => d.year == y).length, h.nights ? 'night' : 'day'), 'year': '$y'}),
    ].join(' · ');
    return _fill('statsPage.grid.banner', {'title': h.title, 'list': list});
  }

  /// The safety net's sentence: « Lecture reste vide certains jours où vous
  /// coloriez Humeur (9 jours en 3 semaines). Une case vide sur Lecture, ça
  /// veut dire… ».
  String netQuestion(PageModel page, SafetyNet n) => _fill('statsPage.net.question', {'name': page.title, 'other': n.other.title, 'n': count(n.days, 'day')});

  /// « Rien ce jour-là », in its template's words while its legend keeps the
  /// template's shape (Lecture: « Pas lu ce jour-là »).
  String netNothing(PageModel page, List<LegendModel> legends) {
    final shape = shapeOf(page, legends);
    final own = shape.badge == ShapeBadge.template ? LanguageProvider.textOf(lang, 'statsPage.net.nothing.${shape.template!.id}') : null;
    return own ?? t('statsPage.net.nothing');
  }

  /// The existing trackers' question: « Comment coloriez-vous Pilule ? ».
  String formQuestion(PageModel page) => _fill('statsPage.form.question', {'name': page.title});

  /// Where [id] stands under its threshold, in its unit: « 4 / 7 nuits ».
  String progressLine(TrackerDays d, CardId id, Progress p) => progress(p, switch (id) {
        CardId.trend => 'recentMonth',
        CardId.rhythm || CardId.estimate => 'gap',
        CardId.howMany => 'day',
        CardId.special => unitOf(d),
        _ => unitOf(d),
      });

  String figures(TrackerDays d, Figures f) {
    if (d.occasional) {
      final c = count(f.count, f.unit == RhythmUnit.times ? 'time' : 'day');
      return f.since == null ? c : _fill('statsPage.figures.occasional', {'count': c, 'since': f.since!});
    }
    final noted = _fill('statsPage.noted.${_one(f.noted) ? 'one' : 'other'}', {'n': f.noted});
    return _fill('statsPage.figures.daily', {'noted': noted, 'streak': f.streak, 'best': f.best, 'percent': f.percent});
  }

  /// The figures as the Stats page's tiles, as the validated mockup draws
  /// them (Charles, 2026-12-11): each its number and its words; the streak
  /// says the record under it when the record is longer.
  List<({String value, String label, String? note})> figureTiles(TrackerDays d, Figures f) {
    if (d.occasional) {
      final unit = f.unit == RhythmUnit.times ? 'time' : 'day';
      return [
        (value: '${f.count}', label: unitWord(f.count, unit), note: null),
        if (f.since != null) (value: _fill('statsPage.tile.days', {'n': f.since!}), label: t('statsPage.tile.since.$unit'), note: null),
      ];
    }
    return [
      (value: '${f.noted}', label: t('statsPage.tile.noted.${unitOf(d)}.${_one(f.noted) ? 'one' : 'other'}'), note: null),
      (value: '${f.streak}', label: t('statsPage.tile.streak'), note: f.best > f.streak ? _fill('statsPage.tile.best', {'n': f.best}) : null),
      (value: _fill('statsPage.tile.percent', {'n': f.percent}), label: t('statsPage.tile.year'), note: null),
    ];
  }

  /// « 11 nov. », « Nov 11 », « 11月11日 ».
  String dateShort(DateTime d) => switch (lang) {
        Language.fr => '${d.day} ${t('date.monthShort.${d.month}')}',
        Language.en => '${t('date.monthShort.${d.month}')} ${d.day}',
        _ => date(d),
      };

  /// A month in a strip's margin: « oct. », « Oct », « 10月 ».
  String monthShort(DateTime m) => switch (lang) {
        Language.fr || Language.en => t('date.monthShort.${m.month}'),
        _ => month(m),
      };

  /// The Premium hero of an every day · scale tracker (« NOVEMBRE, EN
  /// MOYENNE », « 8 h 10 », « par nuit · sur 21 nuits »).
  HeroText heroLevel(TrackerDays d, MonthLevel l) {
    final m = month(l.month);
    final title = _fill('statsPage.hero.average', {'Month': _cap(m), 'month': m});
    final over = count(l.inScale, unitOf(d));
    if (l.minutes != null) {
      return (title: title, value: duration(l.minutes!), side: _fill('statsPage.hero.per.${unitOf(d)}', {'count': over}));
    }
    final side = identical(l.above, l.below)
        ? _fill('statsPage.hero.over', {'count': over})
        : _fill('statsPage.hero.between', {'a': l.above!.label, 'b': l.below!.label, 'n': l.nearest.label, 'count': over});
    return (title: title, value: l.nearest.label, side: side);
  }

  /// Every day · kinds: « NOVEMBRE », its top colour, « 12 jours sur 20 notés ».
  HeroText heroTop(TrackerDays d, MonthTop m) {
    final (top, n) = m.shares.first;
    return (title: _cap(month(m.month)), value: top.label, side: _fill('statsPage.hero.top', {'count': count(n, 'day'), 'noted': m.noted}));
  }

  /// Only when, in days, at a level: « NOVEMBRE », « 10 jours », « sur 23
  /// jours · 14 sur 31 en octobre ».
  HeroText heroMonthDays(TrackerDays d, MonthVsLast m) {
    int daysOf(DateTime x) => DateTime.utc(x.year, x.month + 1, 0).day;
    final days = m.until ?? daysOf(m.month);
    final side = m.previous == null
        ? _fill('statsPage.hero.monthDays', {'days': days})
        : _fill('statsPage.hero.monthDays.against', {
            'days': days,
            'p': m.previousCount,
            'pdays': daysOf(m.previous!),
            'prev': month(m.previous!),
          });
    return (title: _cap(month(m.month)), value: count(m.count, 'day'), side: _withOf(d, side));
  }

  /// Only when, in days, kinds: « EN MOYENNE », « 2,8 jours », « de sport
  /// par semaine, depuis le 24 août (37 jours sur 92) ».
  HeroText heroPerWeek(TrackerDays d, PerWeek w) => (
        title: t('statsPage.hero.onAverage'),
        // The plural of the figure shown (« 1,98 » shows « 2 »: « 2 jours »).
        value: _fill('statsPage.hero.perWeek.${_shownUnder2(w.perWeek) ? 'one' : 'other'}', {'n': number(w.perWeek)}),
        side: _withOf(d, _fill('statsPage.hero.perWeek.side', {'date': dateIn(w.from, d.today), 'days': w.days, 'total': w.total})),
      );

  /// Every day with a « rien » colour: « MARS », « 7 jours », « de sport sur
  /// 10 notés · 4,2 par semaine ».
  HeroText heroWith(TrackerDays d, HowMany h) => (
        title: _cap(month(h.month)),
        value: count(h.count, 'day'),
        side: _withOf(d, _fill('statsPage.hero.noted', {'days': h.days, 'rate': number(h.perWeek ?? 0)})),
      );

  /// The days a figure counts, in the template's words (« de lecture ») or,
  /// every day, against its « rien » (« sans « Repos » »); null: just days.
  String? _of(TrackerDays d) {
    // Its template's subject, even once its colours are its own (« Tracker
    // perso, depuis le modèle Sport » still counts days of sport).
    final id = shapeOf(d.page, d.legends).template?.id;
    if (const {'exercise', 'reading', 'study', 'habits', 'spending'}.contains(id)) return t('statsPage.hero.of.$id');
    if (!d.occasional && d.nothing != null) return _fill('statsPage.hero.of.other', {'label': d.nothing!.label});
    return null;
  }

  String _withOf(TrackerDays d, String rest) => switch (_of(d)) {
        final of? => _fill('statsPage.hero.withOf', {'of': of, 'rest': rest}),
        null => rest,
      };

  /// Only when, in times: « DEPUIS LA DERNIÈRE FOIS », « 12 jours », « le
  /// 11 nov., Moyenne ».
  HeroText heroSince(TrackerDays d, SinceLast s) {
    final on = DateTime(d.today.year, d.today.month, d.today.day - s.daysAgo!);
    return (
      title: cardTitle(d, CardId.sinceLast),
      value: s.daysAgo == 0 ? _cap(t('statsPage.since.todayShort')) : count(s.daysAgo!, 'day'),
      side: _fill('statsPage.hero.since.side', {'date': dateShort(on), 'label': s.legend.label}),
    );
  }

  /// Its tiles: the usual gap, an episode's usual length, how many times,
  /// the usual level.
  List<({String value, String label, String? note})> heroTiles(
    TrackerDays d, {
    required int year,
    RhythmCard? rhythm,
    Figures? figures,
    HowMany? many,
  }) =>
      [
        if (rhythm?.habitual case final h?)
          (value: _fill('statsPage.tile.days', {'n': h.round()}), label: t('statsPage.hero.tile.gap'), note: null),
        if (rhythm?.duration case final n? when n > 1)
          (value: _fill('statsPage.tile.days', {'n': n}), label: t('statsPage.hero.tile.duration'), note: null),
        if (figures != null)
          (
            value: '${figures.count}',
            label: d.start != null && d.start!.year == year
                ? _fill('statsPage.hero.tile.timesSince', {'month': month(d.start!)})
                : _fill('statsPage.hero.tile.timesIn', {'year': year}),
            note: null,
          ),
        // Three tiles at most, as the mockups: with the usual length (Cycle),
        // the usual intensity is told in the note under them.
        if (many?.usual case final u? when (rhythm?.duration ?? 0) <= 1)
          (value: u.label, label: t('statsPage.hero.tile.usual'), note: null),
      ];

  /// Under them: « Écart habituel : la médiane de vos 5 écarts, de 9 à 22
  /// jours. Intensité : Forte 2, Moyenne 3, Légère 1. »
  String? heroNote(TrackerDays d, {RhythmCard? rhythm, HowMany? many}) {
    final parts = [
      if (rhythm != null && rhythm.habitual != null)
        _fill(
          rhythm.shortest == rhythm.longest ? 'statsPage.hero.note.gapSame' : 'statsPage.hero.note.gap',
          {'n': rhythm.gaps, 'a': rhythm.shortest, 'b': rhythm.longest},
        ),
      if (many != null && many.usual != null)
        _fill('statsPage.hero.note.levels', {
          'list': [for (final l in d.levels) if ((many.usualCounts[l.id] ?? 0) > 0) '${l.label} ${many.usualCounts[l.id]}'].join(', '),
        }),
    ];
    return parts.isEmpty ? null : parts.join(' ');
  }

  /// A table's right-hand value: « il y a 8 jours », « aujourd'hui ».
  String sinceShort(int daysAgo) => daysAgo == 0
      ? t('statsPage.since.todayShort')
      : _fill('statsPage.since.agoShort.${daysAgo == 1 ? 'one' : 'other'}', {'n': daysAgo});

  /// Only when, at a level: the last time in one sentence (« Migraine : il
  /// y a 12 jours, le 11 nov. (Moyenne). »).
  String sinceSubject(TrackerDays d, SinceLast s) {
    if (s.daysAgo == 0) return _fill('statsPage.since.subjectToday', {'title': d.page.title, 'label': s.legend.label});
    final on = DateTime(d.today.year, d.today.month, d.today.day - s.daysAgo!);
    return _fill('statsPage.since.subject', {
      'title': d.page.title,
      'n': count(s.daysAgo!, 'day'),
      'date': dateShort(on),
      'label': s.legend.label,
    });
  }

  String _noted(TrackerDays d, int n) => '$n ${t('statsPage.tile.noted.${unitOf(d)}.${_one(n) ? 'one' : 'other'}')}';

  /// A month's line: « Mars (jusqu'au 20) : 8 jours notés. » (every day),
  /// « Novembre (jusqu'au 23) : 8 jours. » (only when).
  String monthLine(TrackerDays d, DateTime m, int? until, int n) => _fill('statsPage.month.line', {
        'Month': _cap(month(m)),
        'until': until == null ? '' : _fill('statsPage.month.until', {'d': dayOfMonth(until)}),
        'count': d.occasional ? count(n, 'day') : _noted(d, n),
      });

  /// Under the comparison: « Qu'est-ce qui a changé depuis octobre ? ».
  String monthQuestion(DateTime prev) => _fill('statsPage.month.question', {'prev': month(prev)});

  /// The first days of a month: « 4 nuits notées : 8 h 1 fois, 7 h 3 fois. ».
  String monthSoFar(TrackerDays d, int n, List<(LegendModel, int)> each) => _fill('statsPage.month.sofar', {
        'count': _noted(d, n),
        'list': [for (final (l, k) in each) '${l.label} ${count(k, 'time')}'].join(', '),
      });

  /// When the comparison comes: « Dès 7 nuits en août, puis 7 en septembre. ».
  String monthSoon(TrackerDays d, DateTime m, int need, {required bool then}) =>
      _fill(then ? 'statsPage.soon.then' : 'statsPage.soon.until', {
        'n': need,
        'unit': unitWord(need, unitOf(d)),
        'month': month(m),
        'next': month(DateTime(m.year, m.month + 1)),
      });

  String sinceLast(SinceLast s) {
    final label = s.legend.label;
    if (s.daysAgo == null) return _fill('statsPage.since.never', {'label': label});
    if (s.daysAgo == 0) return _fill('statsPage.since.today', {'label': label});
    return _fill('statsPage.since.ago.${s.daysAgo == 1 ? 'one' : 'other'}', {'label': label, 'n': s.daysAgo!});
  }

  String monthVsLast(TrackerDays d, MonthVsLast c) {
    final m = month(c.month), p = c.previous == null ? '' : month(c.previous!);
    if (d.occasional) {
      final unit = c.unit == RhythmUnit.times ? 'time' : 'day';
      final until = c.until == null ? '' : _fill('statsPage.month.until', {'d': dayOfMonth(c.until!)});
      final prev = c.previous ?? DateTime.utc(c.month.year, c.month.month - 1);
      return _fill('statsPage.month.occasional', {
        'Month': _cap(m), 'month': m, 'until': until, 'count': count(c.count, unit),
        'Prev': _cap(month(prev)), 'prev': month(prev), 'pcount': count(c.previousCount, unit),
      });
    }
    if (d.scale) {
      final top = topWords(d);
      final unit = unitWord(c.top, unitOf(d));
      if (c.previous == null) return _fill('statsPage.month.scale', {'top': top, 'a': c.top, 'b': c.inScale, 'unit': unit, 'month': m});
      return _fill('statsPage.month.scaleAgainst', {'top': top, 'a': c.top, 'b': c.inScale, 'unit': unit, 'month': m, 'c': c.previousTop, 'd': c.previousInScale, 'prev': p});
    }
    String list(Map<String, int> counts) => [for (final l in d.legends) if (counts.containsKey(l.id)) '${l.label} ${counts[l.id]}'].join(', ');
    if (c.previous == null) return _fill('statsPage.month.kinds', {'month': m, 'list': list(c.counts)});
    return _fill('statsPage.month.kindsAgainst', {'month': m, 'list': list(c.counts), 'prev': p, 'plist': list(c.previousCounts)});
  }

  String lastYear(TrackerDays d, LastYear y) {
    if (y.daysLeft != null) return _fill('statsPage.lastYear.wait', {'n': count(y.daysLeft!, 'day')});
    final at = date(y.date);
    if (!y.noted) return _fill(d.occasional ? 'statsPage.lastYear.nothing' : 'statsPage.lastYear.notNoted', {'date': at});
    return _fill('statsPage.lastYear.day', {'date': at, 'label': y.legend?.label ?? '—'});
  }

  String monthLevel(TrackerDays d, MonthLevel l) {
    final m = month(l.month);
    final over = count(l.inScale, unitOf(d));
    if (l.minutes != null) {
      final value = '${l.about ? t('statsPage.about') : ''}${duration(l.minutes!)}';
      return _fill(unitOf(d) == 'night' ? 'statsPage.level.perNight' : 'statsPage.level.perDay', {'Month': _cap(m), 'month': m, 'value': value, 'count': over});
    }
    if (identical(l.above, l.below)) return _fill('statsPage.level.on', {'Month': _cap(m), 'month': m, 'n': l.nearest.label, 'count': over});
    return _fill('statsPage.level.between', {'Month': _cap(m), 'month': m, 'a': l.above!.label, 'b': l.below!.label, 'n': l.nearest.label, 'count': over});
  }

  String trend(TrackerDays d, Trend tr) {
    final from = month(tr.from!), to = month(tr.to!);
    // A value with a level « et + » or « et − » in it: « environ ».
    final about = tr.about ? t('statsPage.about') : '';
    String said(LegendModel l, int? minutes) => minutes == null ? l.label : '$about${duration(minutes)}';
    final a = said(tr.fromNearest!, tr.fromMinutes), b = said(tr.toNearest!, tr.toMinutes);
    final minutes = tr.fromMinutes != null && tr.toMinutes != null;
    // The labels changed, the values hardly: it says so (never « perdu 0 min »).
    if (minutes && tr.kind == TrendKind.changed && (tr.toMinutes! - tr.fromMinutes!).abs() < 5) {
      return _fill('statsPage.trend.stable', {'from': from, 'a': b});
    }
    if (minutes && tr.kind == TrendKind.changed && _template(d)?.id == 'sleep') {
      final delta = '$about${duration((tr.toMinutes! - tr.fromMinutes!).abs())}';
      return _fill(tr.toMinutes! > tr.fromMinutes! ? 'statsPage.trend.gained' : 'statsPage.trend.lost', {'from': from, 'delta': delta});
    }
    return switch (tr.kind) {
      TrendKind.changed => _fill('statsPage.trend.changed', {'From': _cap(from), 'from': from, 'to': to, 'a': a, 'b': b}),
      TrendKind.stable => _fill('statsPage.trend.stable', {'from': from, 'a': a}),
      TrendKind.ends => _fill('statsPage.trend.ends', {'From': _cap(from), 'from': from, 'To': _cap(to), 'to': to, 'a': a, 'b': b, 'n': count(tr.fromDays, unitOf(d)), 'm': count(tr.toDays, unitOf(d))}),
    };
  }

  String _levels(List<(LegendModel, int)> levels) =>
      [for (final (l, n) in levels.take(2)) _fill('statsPage.timesOf', {'label': l.label, 'n': count(n, 'time')})].join(t('statsPage.then'));

  String howMany(TrackerDays d, HowMany h) {
    final m = month(h.month);
    if (d.occasional) {
      final base = _fill('statsPage.howMany.occasional', {'count': count(h.count, h.unit == RhythmUnit.times ? 'time' : 'day'), 'month': m, 'days': count(h.days, 'day')});
      return h.levels.isEmpty ? base : '$base · ${_fill('statsPage.howMany.mostOften', {'list': _levels(h.levels)})}';
    }
    final id = _template(d)?.id;
    final noun = const {'exercise', 'reading', 'study', 'habits', 'spending'}.contains(id)
        ? t('statsPage.with.$id')
        : _fill('statsPage.with.other', {'label': d.nothing?.label ?? ''});
    return _fill('statsPage.howMany.daily', {'noun': noun, 'count': h.count, 'days': h.days, 'month': m, 'rate': number(h.perWeek ?? 0)});
  }

  String? usual(TrackerDays d, HowMany h) {
    if (h.usual == null) return null;
    final list = [for (final l in d.levels) if ((h.usualCounts[l.id] ?? 0) > 0) '${l.label} ${h.usualCounts[l.id]}'].join(', ');
    return _fill('statsPage.howMany.usual', {'label': h.usual!.label, 'list': list});
  }

  String special(TrackerDays d, Special s) => switch (s.kind) {
        SpecialKind.shortNights => _fill('statsPage.special.shortNights', {'label': d.levels.last.label, 'n': count(s.count, 'night'), 'm': s.of}),
        SpecialKind.longestWithoutRest => _fill('statsPage.special.longestWithoutRest', {'label': d.nothing?.label ?? '', 'n': count(s.count, 'day')}),
        SpecialKind.noSpendDays => _fill('statsPage.special.noSpendDays', {'label': d.nothing?.label ?? '', 'n': count(s.count, 'day'), 'm': s.of, 'month': month(s.month!)}),
      };

  String rhythm(TrackerDays d, RhythmCard r) {
    if (r.habitual == null) return progress(r.progress!, 'gap');
    final gap = number(r.habitual!), n = count(r.gaps, 'gap');
    if (r.shortest == r.longest) return _fill('statsPage.rhythm.habitualSame', {'gap': gap, 'n': n});
    return _fill('statsPage.rhythm.habitual', {'gap': gap, 'range': _fill('statsPage.range', {'a': r.shortest, 'b': count(r.longest, 'day')}), 'n': n});
  }

  // --- « Quand vous lisez », the links' lines --------------------------------

  /// « Quand vous lisez » (Lecture), « Quand vous faites du sport », « Quand
  /// vous étudiez », « À quel niveau » (one's own).
  String whenTitle(TrackerDays d) => switch (shapeOf(d.page, d.legends).template?.id) {
        final id? when const {'reading', 'exercise', 'study'}.contains(id) => t('statsPage.title.when.$id'),
        _ => t('statsPage.title.when.other'),
      };

  /// « Le plus souvent 15 min (17 fois), puis 30 min (16 fois), puis 1 h et +
  /// (7 fois), depuis le 24 août. » — each level's days over the 12 months,
  /// most first (a tie: the higher level first); null under 3 days.
  String? whenLine(TrackerDays d, HowMany h, DateTime since) {
    final levels = [for (final l in d.levels) if ((h.usualCounts[l.id] ?? 0) > 0) (l, h.usualCounts[l.id]!)];
    if (levels.fold<int>(0, (n, e) => n + e.$2) < 3) return null;
    final order = {for (final (i, l) in d.levels.indexed) l.id: i};
    levels.sort((a, b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : order[a.$1.id]!.compareTo(order[b.$1.id]!));
    final parts = [
      for (final (i, (l, n)) in levels.indexed)
        _fill(i == 0 ? 'statsPage.when.first' : 'statsPage.when.then', {'label': l.label, 'n': count(n, 'time')}),
    ];
    return _fill('statsPage.when.since', {
      'list': parts.join(lang == Language.zhCN || lang == Language.zhTW ? '，' : ', '),
      'date': date(since),
    });
  }

  /// A pair on its way: « Lien avec Sommeil », « Migraine : 5 / 10 jours »,
  /// « Migraine : jours notés aussi dans Sommeil. Il en faut 10. »
  ({String title, String label, String sub}) linkOnItsWay(PairProgress p, TrackerDays page) {
    final title = _fill('statsPage.link.onItsWay', {'other': p.other.page.title});
    final v = {'have': p.progress.have, 'need': p.progress.need};
    final g = p.group;
    if (g == null) {
      return (title: title, label: _fill('statsPage.link.onItsWay.days', v), sub: _fill('statsPage.link.onItsWay.common', v));
    }
    final also = g.t.page.id == page.page.id ? p.other : page;
    // A whole tracker's days by its name first (« Migraine : 5 / 10 jours »,
    // never « de Alcool »); a side
    // with a colour or a level keeps its name first (« Sans Migraine : … »).
    if (g.colour == null && p.onGroup && g.kind != SideKind.scale) {
      final named = {...v, 'name': g.t.page.title, 'other': also.page.title};
      return (title: title, label: _fill('statsPage.link.onItsWay.daysOf', named), sub: _fill('statsPage.link.onItsWay.groupOf', named));
    }
    return (
      title: title,
      label: _fill('statsPage.link.onItsWay.days', v),
      sub: _fill('statsPage.link.onItsWay.group', {...v, 'side': linkSide(g, on: p.onGroup), 'other': also.page.title}),
    );
  }

  /// The trackers tested without a link, in one line: « Pas de lien net avec
  /// Cycle, Migraine et Sorties, sur 340 à 355 jours notés en commun. »
  String linkWithoutAll(List<({TrackerDays other, int common})> without) {
    if (without.length == 1) return linkWithout(without.single.other, without.single.common);
    final names = [for (final w in without) w.other.page.title];
    final list = '${names.sublist(0, names.length - 1).join(t('statsPage.comma'))}${t('statsPage.link.and')}${names.last}';
    final commons = [for (final w in without) w.common];
    final low = commons.reduce(math.min), high = commons.reduce(math.max);
    final n = low == high ? count(low, 'day') : _fill('statsPage.range.days', {'a': low, 'b': high});
    return _fill('statsPage.link.withoutAll', {'list': list, 'n': n});
  }

  // --- « Ce que disent vos nuits »: each entry, its sentence then its counts --

  /// A sentence closed as its language closes one.
  String _sentence(String s) {
    final zh = lang == Language.zhCN || lang == Language.zhTW;
    final end = zh ? '。' : '.';
    return s.endsWith(end) || s.endsWith('.') ? s : '$s$end';
  }

  String _join(Iterable<String> parts) => parts.join(lang == Language.zhCN || lang == Language.zhTW ? '' : ' ');

  /// A short date's own point closes the sentence (« le 26 févr. », never « févr.. »).
  String _tidy(String s) => s.replaceAll('..', '.');

  /// The scale's top in words: « 8 h ou plus » for a template's values, its
  /// labels otherwise (« Haute ou Bonne »).
  String topWords(TrackerDays d) {
    final values = [for (final l in d.top) valueOf(d, l)];
    if (d.top.length > 1 && values.every((v) => v != null)) {
      return _fill('statsPage.orMore', {'v': duration(values.map((v) => v!.value).reduce(math.min))});
    }
    return _or([for (final l in d.top) l.label]);
  }

  /// A level at the bottom in words: « 5 h ou moins » for a template's bound.
  String _bottomWords(TrackerDays d, LegendModel l) => switch (valueOf(d, l)) {
        (value: final v, bound: true) => _fill('statsPage.orLess', {'v': duration(v)}),
        _ => l.label,
      };

  /// « 25–29 août », « Aug 25–29 », « 8月25日–29日 »; across months « 28 juil. – 2 août ».
  String dayRange(DateTime a, DateTime b) {
    if (a.year == b.year && a.month == b.month && a.day == b.day) return dateShort(a);
    final same = a.year == b.year && a.month == b.month;
    return switch (lang) {
      Language.fr => same ? '${a.day}–${dateShort(b)}' : '${dateShort(a)} – ${dateShort(b)}',
      Language.en => same ? '${dateShort(a)}–${b.day}' : '${dateShort(a)} – ${dateShort(b)}',
      _ => same ? '${dateShort(a)}–${b.day}日' : '${dateShort(a)}–${dateShort(b)}',
    };
  }

  /// The trend: « Depuis septembre, vos nuits ont pris 1 h 35. », then each
  /// month's average and nights (« Septembre : environ 6 h 35 (27 nuits). »)
  /// or, in labels, its days noted (« Septembre : 23 jours notés. »).
  EntryText trendEntry(TrackerDays d, Trend tr) {
    if (tr.kind == TrendKind.ends) return (headline: _sentence(trend(d, tr)), counts: null);
    final from = month(tr.from!), to = month(tr.to!);
    final about = tr.about ? t('statsPage.about') : '';
    String said(LegendModel l, int? minutes) => minutes == null ? l.label : '$about${duration(minutes)}';
    final a = said(tr.fromNearest!, tr.fromMinutes), b = said(tr.toNearest!, tr.toMinutes);
    final minutes = tr.fromMinutes != null && tr.toMinutes != null;
    final unit = unitOf(d);
    final months = {'From': _cap(from), 'from': from, 'To': _cap(to), 'to': to};
    final counts = minutes
        ? _fill('statsPage.trend.counts.minutes', {...months, 'a': a, 'b': b, 'n': count(tr.fromDays, unit), 'm': count(tr.toDays, unit)})
        : _fill('statsPage.trend.counts.days', {...months, 'n': count(tr.fromDays, unit), 'm': tr.toDays, 'mu': count(tr.toDays, unit)});
    final steady = tr.kind == TrendKind.stable || (minutes && (tr.toMinutes! - tr.fromMinutes!).abs() < 5);
    final name = d.page.title;
    final String headline;
    if (minutes) {
      headline = steady || _template(d)?.id == 'sleep'
          ? _sentence(trend(d, tr))
          : _fill('statsPage.trend.minutes', {'name': name, ...months, 'a': a, 'b': b});
    } else {
      headline = steady
          ? _fill('statsPage.trend.labelsStable', {'name': name, ...months, 'a': b})
          : _fill('statsPage.trend.labels', {'name': name, ...months, 'a': a, 'b': b});
    }
    return (headline: headline, counts: counts);
  }

  /// A template's own card: « 5 nuits de 5 h ou moins, toutes en septembre. »
  /// with « La dernière le 26 sept. … »; the longest run without rest and
  /// its last day; the days without spending.
  EntryText specialEntry(TrackerDays d, Special s) {
    switch (s.kind) {
      case SpecialKind.shortNights:
        final label = _bottomWords(d, d.levels.last);
        if (s.count == 0) {
          return (headline: _fill('statsPage.special.short.none', {'label': label, 'm': count(s.of, 'night')}), counts: null);
        }
        final n = count(s.count, 'night');
        final head = s.allIn != null
            ? _fill(
                s.count == 1 ? 'statsPage.special.short.allIn.one' : 'statsPage.special.short.allIn',
                {'n': n, 'label': label, 'month': month(s.allIn!)},
              )
            : _fill('statsPage.special.short.over', {'n': n, 'label': label, 'm': s.of});
        final last = s.count == 1 ? 'statsPage.special.short.last.one' : 'statsPage.special.short.last';
        return (headline: head, counts: s.last == null ? null : _tidy(_fill(last, {'date': dateShort(s.last!)})));
      case SpecialKind.longestWithoutRest:
        return (
          headline: _sentence(special(d, s)),
          counts: s.runEnd == null || s.count == 0 ? null : _tidy(_fill('statsPage.special.runEnd', {'date': dateIn(s.runEnd!, d.today)})),
        );
      case SpecialKind.noSpendDays:
        return (headline: _sentence(special(d, s)), counts: null);
    }
  }

  /// The rhythm of a tracker counted in days: « En général, un jour de sport
  /// tous les 3 jours. », then « De 1 à 6 jours selon les fois (36 écarts).
  /// Plus longue période sans : 5 jours (25–29 août). »
  EntryText rhythmEntry(TrackerDays d, RhythmCard r) {
    final h = number(r.habitual!);
    final every = '$h ${unitWord(h == '1' ? 1 : 2, 'day')}';
    final origin = shapeOf(d.page, d.legends).template?.id;
    final of = const {'exercise', 'reading', 'study'}.contains(origin) ? t('statsPage.hero.of.$origin') : null;
    final headline = of != null
        ? _fill('statsPage.rhythmEntry.of', {'of': of, 'n': every})
        : _fill('statsPage.rhythmEntry.plain', {'n': every});
    final gaps = count(r.gaps, 'gap');
    final range = r.shortest == r.longest
        ? _fill('statsPage.rhythmEntry.same', {'b': count(r.longest, 'day'), 'gaps': gaps})
        : _fill('statsPage.rhythmEntry.range', {'a': r.shortest, 'b': count(r.longest, 'day'), 'gaps': gaps});
    final without = (r.longestWithout ?? 0) > 0 && r.withoutFrom != null
        ? _fill('statsPage.rhythmEntry.without', {'n': count(r.longestWithout!, 'day'), 'range': dayRange(r.withoutFrom!, r.withoutTo!)})
        : null;
    return (headline: headline, counts: _tidy(_join([range, ?without])));
  }

  /// The weekday sentence: Sommeil's « Le dimanche, vos nuits sont les plus
  /// longues. » with « 8 h ou plus : 9 dimanches sur 11. Le jeudi : … »; any
  /// other, its note then the day apart.
  EntryText weekdayEntry(TrackerDays d, WeekdayNote n) {
    final lines = weekdayNote(d, n);
    if (_template(d)?.id == 'sleep' && d.scale && !d.occasional) {
      final values = {
        'On': _cap(_weekdayOn(n.weekday)),
        'on': _weekdayOn(n.weekday),
        'top': topWords(d),
        ..._weekdayCounts(n.said, n.all, n.weekday),
      };
      return (
        headline: _fill('statsPage.weekday.head.sleep', values),
        counts: _join([_fill('statsPage.weekday.counts.top', values), ...lines.skip(1)]),
      );
    }
    return (headline: lines.first, counts: lines.length > 1 ? _join(lines.skip(1)) : null);
  }

  /// A colour's favourite day: « Course revient surtout le dimanche. », « 7
  /// dimanches sur 11. »
  EntryText favouriteEntry(LegendModel l, WeekdayNote n) {
    final v = {'label': l.label, 'on': _weekdayOn(n.weekday), ..._weekdayCounts(n.said, n.all, n.weekday)};
    return (headline: _fill('statsPage.favourite.head', v), counts: _fill('statsPage.favourite.counts', v));
  }

  String progress(Progress p, String unit) => _fill('statsPage.progress', {'have': p.have, 'need': p.need, 'unit': unitWord(p.need, unit)});

  // --- Lot 3: the estimate, the band, the links, the weekday note -----------

  /// A Cycle that keeps its template's shape speaks of « règles ».
  bool _cycle(TrackerDays d) => _template(d)?.id == 'cycle';

  /// The estimate's switch, in the words of the tracker's settings.
  String estimateSwitch(TrackerDays d) => t(_cycle(d) ? 'sheet.estimateCycle' : 'trackerSettings.estimate');

  /// The fixed mention under every estimate.
  /// Under an estimate: « Ni avis médical, ni méthode de contraception » is a
  /// Cycle's, its shape kept or left; any other tracker's says only where it
  /// comes from.
  String mentionOf(TrackerDays d) => t(d.page.template == 'cycle' ? 'statsPage.estimate.mention' : 'statsPage.estimate.mention.other');

  String bandTitle(bool withWindow) => t(withWindow ? 'statsPage.band.titleNext' : 'statsPage.band.title');

  int _daysFrom(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

  /// The estimate card's lines (none under its threshold: the card shows its
  /// progress): the window and how far it is, or why there is none — never
  /// « late » once it passed.
  List<String> estimate(TrackerDays d, Estimate e) {
    final range = _fill('statsPage.range', {'a': e.shortest, 'b': count(e.longest, 'day')});
    if (!e.on) return [t('statsPage.estimate.off'), if (e.irregular) _fill('statsPage.estimate.offIrregular', {'range': range})];
    if (e.progress != null) return const [];
    if (e.irregular) return [_fill('statsPage.estimate.irregular', {'range': range})];
    final last = e.lastStart == null ? '' : dateIn(e.lastStart!, d.today);
    final from = e.from, to = e.to;
    if (e.passed || from == null || to == null) return [_fill('statsPage.estimate.none', {'last': last})];
    final head = from == to
        ? _fill('statsPage.estimate.windowDay', {'from': dateIn(from, d.today)})
        : _fill('statsPage.estimate.window', {'from': dateIn(from, d.today), 'to': dateIn(to, d.today)});
    final a = _daysFrom(d.today, from), b = _daysFrom(d.today, to);
    final when = a > 0
        ? (a == b
            ? _fill('statsPage.estimate.inDay', {'b': count(b, 'day'), 'last': last})
            : _fill('statsPage.estimate.in', {'a': a, 'b': count(b, 'day'), 'last': last}))
        : (b == 0 ? _fill('statsPage.estimate.today', {'last': last}) : _fill('statsPage.estimate.within', {'b': count(b, 'day'), 'last': last}));
    return [head, when];
  }

  /// The estimate's window as the card's big figure, short dates: « Entre
  /// le 28 nov. et le 3 déc. », « Le 3 déc. ».
  String estimateWindow(TrackerDays d, Estimate e) => e.from == e.to
      ? _fill('statsPage.estimate.windowDay', {'from': dateShort(e.from!)})
      : _fill('statsPage.estimate.window', {'from': dateShort(e.from!), 'to': dateShort(e.to!)});

  /// « 9 h et +, 8 h ou 7 h »: a list of labels, the last after « ou ».
  String _orList(List<String> items) => items.length <= 2
      ? items.join(t('statsPage.or'))
      : '${items.sublist(0, items.length - 1).join(t('statsPage.comma'))}${t('statsPage.or')}${items.last}';

  /// A side of a link in words, never with a verb (a tracker's name agrees
  /// with nothing): « Sommeil 9 h et + ou 8 h », « Migraine », « Alcool
  /// Oui » (a colour, with its tracker); its days « off »: « Sommeil 7 h, 6 h
  /// ou 5 h et − », « Sans Migraine », « Alcool Non » (two colours: the
  /// other), « Sans Émotions Joie ».
  String linkSide(LinkSide s, {bool on = true}) {
    if (s.kind == SideKind.scale) {
      final side = [for (final l in s.t.levels) if (s.t.top.contains(l) == on) l];
      final values = [for (final l in side) valueOf(s.t, l)?.value];
      // A template's values: « Sommeil 8 h ou plus », « Sommeil 7 h ou moins ».
      if (side.length > 1 && values.every((v) => v != null)) {
        final words = on
            ? _fill('statsPage.orMore', {'v': duration(values.map((v) => v!).reduce(math.min))})
            : _fill('statsPage.orLess', {'v': duration(values.map((v) => v!).reduce(math.max))});
        return '${s.t.page.title} $words';
      }
      return '${s.t.page.title} ${_orList([for (final l in side) l.label])}';
    }
    final colour = s.colour;
    if (colour == null) return on ? s.t.page.title : _fill('statsPage.link.sans', {'name': s.t.page.title});
    if (on) return '${s.t.page.title} ${colour.label}';
    final rest = [for (final c in sideColours(s.t)) if (!identical(c, colour)) c];
    return rest.length == 1 && s.t.legends.length == 2
        ? '${s.t.page.title} ${rest.single.label}'
        : _fill('statsPage.link.sans', {'name': '${s.t.page.title} ${colour.label}'});
  }

  /// A link's two lines, both counts, then « Ce n'est pas une preuve de cause ».
  List<String> link(TrackerLink l) => [
        _fill('statsPage.link.line', {'cond': linkSide(l.condition), 'out': linkSide(l.outcome), 'a': count(l.onSaid, 'time'), 'b': l.onAll}),
        _fill('statsPage.link.others', {'c': count(l.offSaid, 'time'), 'd': l.offAll, 'n': count(l.common, 'day'), 'cause': t('statsPage.link.notCause')}),
      ];

  /// Where the closest pair stands: the days in common, or its smallest group
  /// named by its labels, « noted also » in the other tracker.
  String linkProgress(PairProgress p, TrackerDays page) {
    final g = p.group;
    if (g == null) return _fill('statsPage.link.progressCommon', {'other': p.other.page.title, 'have': p.progress.have, 'need': p.progress.need});
    final also = g.t.page.id == page.page.id ? p.other : page;
    return _fill('statsPage.link.progressGroup', {'group': linkSide(g, on: p.onGroup), 'have': p.progress.have, 'need': p.progress.need, 'other': also.page.title});
  }

  String linkWithout(TrackerDays other, int common) => _fill('statsPage.link.without', {'other': other.page.title, 'n': count(common, 'day')});

  /// The free announcement: the trackers only, never which way nor a count.
  List<String> linkNews(TrackerDays page, List<TrackerDays> others) => [
        others.length == 1
            ? _fill('statsPage.linkNews.one', {'page': page.page.title, 'other': others.single.page.title})
            : _fill('statsPage.linkNews.many', {
                'list': [for (final o in others) _fill('statsPage.linkNews.pair', {'page': page.page.title, 'other': o.page.title})].join(t('statsPage.linkNews.join')),
              }),
        t('statsPage.linkNews.more'),
      ];

  /// The free list's line for a link that exists.
  FreeLine freeLink(TrackerDays other) => (
        title: _fill('statsPage.link.free', {'other': other.page.title}),
        sub: t('statsPage.link.freeSub'),
      );

  String _weekdayOn(int w) => _fill('statsPage.weekday.on', {'day': t('date.weekday.$w')});
  Map<String, Object> _weekdayCounts(int said, int all, int w) {
    final day = t('date.weekday.$w');
    return {
      'a': '$said ${_fill(said == 1 ? 'statsPage.weekday.one' : 'statsPage.weekday.other', {'day': day})}',
      'b': all,
      'n': said,
      'days': _fill('statsPage.weekday.other', {'day': day}),
    };
  }

  /// « Énergie, le dimanche : Haute ou Bonne, 11 dimanches sur 12. » and the
  /// lowest day; a subject without a top (only when, the days « avec ») by
  /// the tracker's name alone.
  List<String> weekdayNote(TrackerDays d, WeekdayNote n) {
    final scale = !d.occasional && d.nothing == null && d.scale;
    final values = {'name': d.page.title, 'on': _weekdayOn(n.weekday), ..._weekdayCounts(n.said, n.all, n.weekday)};
    return [
      scale ? _fill('statsPage.weekday.noteScale', {...values, 'top': topWords(d)}) : _fill('statsPage.weekday.note', values),
      if (n.lowDay case final low?) _fill('statsPage.weekday.low', {'On': _cap(_weekdayOn(low)), ..._weekdayCounts(n.lowSaid, n.lowAll, low)}),
    ];
  }

  /// « Chaque couleur », as the Sport mockup: its days (« 15 j »), and its
  /// detail — its favourite day with its count (« surtout le dim. (7) »),
  /// else its habitual gap (« tous les 4 j »), else « trop peu de fois ».
  String colourDays(int n) => _fill('statsPage.colour.days', {'n': n});
  String colourDetail({WeekdayNote? favourite, RhythmCard? rhythm}) {
    if (favourite != null) {
      return _fill('statsPage.colour.favourite', {'day': t('date.weekdayShort.${favourite.weekday}'), 'n': favourite.said});
    }
    if (rhythm?.habitual case final h? when rhythm!.progress == null) return _fill('statsPage.colour.every', {'n': number(h)});
    return t('statsPage.colour.rare');
  }

  /// A colour's « jour préféré »: « surtout le dimanche (7 dimanches sur 11) ».
  String favourite(WeekdayNote n) => _fill('statsPage.weekday.favourite', {'on': _weekdayOn(n.weekday), ..._weekdayCounts(n.said, n.all, n.weekday)});
}
