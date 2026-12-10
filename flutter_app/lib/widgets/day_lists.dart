import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:provider/provider.dart';

import '../data/zoom.dart';
import '../models/cell_change.dart';
import '../providers/language_provider.dart';
import '../theme/app_theme.dart';
import 'tracker_grid.dart';

/// The zoom's two closer views (chantier 7, spec « La vue Mois », « La vue
/// Semaine »): a month as one row per day, a week as seven tall rows. Both
/// draw from a [DayReader] and fade by the alpha of their colours, never by
/// an `Opacity` layer per row: during a path every frame redraws them.

/// What a day shows: its colour, its legend's label, its comment.
typedef DayInfo = ({String? color, String? label, String? comment});

/// A day of the tracker shown, by date (any year).
typedef DayReader = DayInfo Function(DateTime day);

Color _hex(String hex) => Color(int.parse('FF${hex.replaceFirst('#', '')}', radix: 16));

/// [c] with its alpha times [f].
Color _fade(Color c, double f) => c.withValues(alpha: c.a * f.clamp(0.0, 1.0));

/// A day that has not come yet is drawn at 45 %.
const double _future = 0.45;

/// How one row of the month moves and fades on the month → week path; the
/// month's rows are still otherwise.
class RowMotion {
  /// Moved by [translate] after a [scale] about the row's top-left.
  final Offset translate;
  final double scale;

  /// Alpha of the row's text and bands, of its dot, of the target's light.
  final double text;
  final double dot;
  final double highlight;

  const RowMotion({required this.translate, required this.scale, required this.text, required this.dot, required this.highlight});

  static const still = RowMotion(translate: Offset.zero, scale: 1, text: 1, dot: 1, highlight: 0);
}

/// Where everything sits in a month view of [width] × the rows' height:
/// every x is a centre or a left edge measured from the row's left.
class MonthListLayout {
  final double width;
  final double rowHeight;
  final double fontSize;
  final double dotSize;

  /// Centres of the day number, the weekday letter and the dot.
  final double numberX;
  final double letterX;
  final double dotX;

  /// Left edges (and width) of the label and the comment.
  final double labelX;
  final double labelWidth;
  final double commentX;

  const MonthListLayout._({
    required this.width,
    required this.rowHeight,
    required this.fontSize,
    required this.dotSize,
    required this.numberX,
    required this.letterX,
    required this.dotX,
    required this.labelX,
    required this.labelWidth,
    required this.commentX,
  });

  /// The rows fill the height; text 0.52 × row in 9–13.5 px, dot 0.68 × row
  /// in 9–18 px; columns: 4 px, number 1.9 em, letter 1.1 em, dot, label
  /// 3.8 em, comment to 8 px from the right, 6 px between.
  factory MonthListLayout.of(Size size, int days) {
    final rh = size.height / days;
    final fs = (rh * 0.52).clamp(9.0, 13.5);
    final dz = (rh * 0.68).clamp(9.0, 18.0);
    const gap = 6.0;
    final numberW = 1.9 * fs, letterW = 1.1 * fs, labelW = 3.8 * fs;
    const numberLeft = 4.0;
    final letterLeft = numberLeft + numberW + gap;
    final dotLeft = letterLeft + letterW + gap;
    final labelLeft = dotLeft + dz + gap;
    return MonthListLayout._(
      width: size.width,
      rowHeight: rh,
      fontSize: fs,
      dotSize: dz,
      numberX: numberLeft + numberW / 2,
      letterX: letterLeft + letterW / 2,
      dotX: dotLeft + dz / 2,
      labelX: labelLeft,
      labelWidth: labelW,
      commentX: labelLeft + labelW + gap,
    );
  }

  Offset dotCentre(int day) => Offset(dotX, (day - 0.5) * rowHeight);
  Offset numberCentre(int day) => Offset(numberX, (day - 0.5) * rowHeight);
}

/// Where everything sits in a week view: seven rows of the height's
/// seventh, the dot 0.28 × row in 16–26 px.
class WeekListLayout {
  final double rowHeight;
  final double dotSize;

  /// The dot's centre, from the row's left and the row's top.
  final double dotX;
  final double dotY0;

  /// The comment's lines at text scale 1.
  final int commentLines;

  const WeekListLayout._({required this.rowHeight, required this.dotSize, required this.dotX, required this.dotY0, required this.commentLines});

  static const double padLeft = 8, padTop = 8, padRight = 10, padBottom = 6, dateWidth = 42, gap = 10, dotTop = 2;

  factory WeekListLayout.of(Size size) {
    final rh = size.height / 7;
    final dz = (rh * 0.28).clamp(16.0, 26.0);
    return WeekListLayout._(
      rowHeight: rh,
      dotSize: dz,
      dotX: padLeft + dateWidth + gap + dz / 2,
      dotY0: padTop + dotTop + dz / 2,
      commentLines: math.max(1, ((rh - 36) / 18).floor()),
    );
  }

  Offset dotCentre(int index) => Offset(dotX, index * rowHeight + dotY0);
}

/// A day's dot as the grid draws it, at [size]: empty with its border, or
/// its colour; today's accent ring 2 px outside; [alpha] on everything.
class _ListDot extends StatelessWidget {
  final Key dotKey;
  final double size;
  final String? color;
  final bool faded;
  final bool today;
  final double alpha;
  final Key? ringKey;

  /// The Cycle's estimated window over this day: a dotted ring in this
  /// colour inside the dot, as the grid draws it (null: none).
  final Color? window;
  final Key? windowKey;

  const _ListDot({
    required this.dotKey,
    required this.size,
    required this.color,
    required this.faded,
    required this.today,
    required this.alpha,
    this.ringKey,
    this.window,
    this.windowKey,
  });

  @override
  Widget build(BuildContext context) {
    Color look(Color c) => faded ? Color.lerp(c, AppColors.backdrop, TrackerGrid.fade)! : c;
    final fill = look(color == null ? AppColors.dotEmpty : _hex(color!));
    final ring = size + 4;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            key: dotKey,
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _fade(fill, alpha),
              border: color == null ? Border.all(color: _fade(look(AppColors.dotBorder), alpha), width: 0.5) : null,
            ),
            child: window == null ? null : CustomPaint(key: windowKey, painter: DottedRing(_fade(look(window!), alpha))),
          ),
          if (today)
            Positioned(
              left: -2,
              top: -2,
              width: ring,
              height: ring,
              child: DecoratedBox(
                key: ringKey,
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _fade(AppColors.accent, alpha), width: 1.5)),
              ),
            ),
        ],
      ),
    );
  }
}

/// The app's own words on one line, made smaller rather than cut.
Widget _whole(Text text) => FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: text);

/// The pop of a day just changed, over its dot (as the grid does).
Widget? _pop(CellChange? pop, DateTime day, String? color, double size) {
  if (pop == null || pop.year != day.year || pop.month != day.month || pop.day != day.day) return null;
  final shown = pop.erased ? pop.color : color;
  if (!pop.erased && shown == null) return null;
  return IgnorePointer(
    child: DotPop(key: ValueKey(pop.seq), color: shown == null ? AppColors.dotEmpty : _hex(shown), erased: pop.erased, size: size, change: pop),
  );
}

/// A comment cut short in the month or week shown inside [area] (global):
/// its text did not fit its lines (tip 7). Walks the elements under [root]:
/// never during a build.
bool commentsCut(BuildContext root, Rect area) {
  var cut = false;
  void visit(Element e) {
    if (cut) return;
    final key = e.widget.key;
    if (key is ValueKey<String> && (key.value.startsWith('month.comment.') || key.value.startsWith('week.comment.'))) {
      final r = e.renderObject;
      if (r is RenderParagraph && r.attached && r.hasSize && r.didExceedMaxLines) {
        final at = r.localToGlobal(Offset.zero) & r.size;
        if (area.inflate(0.5).contains(at.topLeft) && area.inflate(0.5).contains(at.bottomRight)) cut = true;
      }
      return;
    }
    e.visitChildren(visit);
  }

  if (root.mounted) (root as Element).visitChildren(visit);
  return cut;
}

/// A day in words for a screen reader: its date, its legend, its comment.
String spokenDay(Language lang, DateTime day, DayInfo info) =>
    [LanguageProvider.formatLongDate(lang, day), ?info.label, ?info.comment].where((s) => s.isNotEmpty).join(', ');

/// A row for a screen reader: a button with its day in words, and its
/// tap (from the row's centre, where the editor is born).
Widget _spoken({required String label, required void Function(Offset at) tap, required Widget child}) => Builder(
      builder: (context) => Semantics(
        container: true,
        button: true,
        excludeSemantics: true,
        label: label,
        onTap: () {
          final box = context.findRenderObject() as RenderBox?;
          tap(box == null || !box.hasSize ? Offset.zero : box.localToGlobal(box.size.center(Offset.zero)));
        },
        child: child,
      ),
    );

bool _isFuture(DateTime day, DateTime today) => day.isAfter(dayOf(today.year, today.month, today.day));

bool _isToday(DateTime day, DateTime today) => day.year == today.year && day.month == today.month && day.day == today.day;

/// A dashed line along the bottom of a row.
class _DashedLine extends CustomPainter {
  final Color color;
  const _DashedLine(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final y = size.height - 0.5;
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, size.width), y), paint);
    }
  }

  @override
  bool shouldRepaint(_DashedLine old) => old.color != color;
}

/// A month, one row per day (spec « La vue Mois »).
class MonthList extends StatelessWidget {
  final int year;
  final int month;
  final DayReader read;
  final DateTime today;
  final void Function(DateTime day, Offset global) onDay;
  final CellChange? pop;

  /// The year → month path: [parts] fades the weekday letters, labels,
  /// comments and bands; [dots] the dots and the day numbers.
  final double parts;
  final double dots;

  /// The month → week path: how each row moves (null: still).
  final RowMotion Function(int day)? rowMotion;

  /// « Voir ces jours dans la grille » carried into the month (null: plain).
  final DayLook Function(DateTime day)? dayLook;

  /// The Cycle's estimated window: its days, and its colour (else accent).
  final bool Function(DateTime day)? outlined;
  final Color? outlineColor;

  const MonthList({
    super.key,
    required this.year,
    required this.month,
    required this.read,
    required this.today,
    required this.onDay,
    this.pop,
    this.parts = 1,
    this.dots = 1,
    this.rowMotion,
    this.dayLook,
    this.outlined,
    this.outlineColor,
  });

  @override
  Widget build(BuildContext context) {
    final lang = Provider.of<LanguageProvider>(context).lang;
    final n = ZoomPeriod.month(year, month).days.length;
    return LayoutBuilder(builder: (context, constraints) {
      final l = MonthListLayout.of(constraints.biggest, n);
      final fs = l.fontSize;
      // A line never overflows its row: the text grows with the system's
      // setting only as far as the row allows.
      final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: math.max(1.0, 0.8 * l.rowHeight / fs));
      // The label column fits the month's longest label (« 9 h et + »,
      // « Tristesse » were cut on a phone, the row empty after them): at
      // least 3.8 em, at most 60 % of the room after the dot; the comments
      // follow it, in one column.
      final labels = {for (var d = 1; d <= n; d++) ?read(dayOf(year, month, d)).label};
      // Measured as the row's Text lays it out: on the ambient style, in the
      // system's bold text when it is on.
      var style = DefaultTextStyle.of(context).style.merge(AppFonts.dot(fontSize: fs));
      if (MediaQuery.boldTextOf(context)) style = style.merge(const TextStyle(fontWeight: FontWeight.bold));
      var widest = 0.0;
      for (final label in labels) {
        final p = TextPainter(text: TextSpan(text: label, style: style), textScaler: scaler, maxLines: 1, textDirection: TextDirection.ltr)..layout();
        widest = math.max(widest, p.width);
        p.dispose();
      }
      final labelWidth = math.max(l.labelWidth, math.min(widest.ceilToDouble() + 1, 0.6 * math.max(0.0, l.width - 8 - l.labelX)));
      return Stack(
        clipBehavior: Clip.none,
        children: [
          for (var d = 1; d <= n; d++) _row(context, lang, l, scaler, d, n, labelWidth),
        ],
      );
    });
  }

  /// The target week's light on row [d]: accentSoft inside, and one accent
  /// outline around the lit rows together (spec « Au doigt »).
  Widget _target(int d, int n, double light) {
    bool lit(int day) => day >= 1 && day <= n && rowMotion!(day).highlight > 0;
    final side = BorderSide(color: _fade(AppColors.accent, light), width: 1.5);
    return DecoratedBox(
      key: Key('month.target.$d'),
      decoration: BoxDecoration(
        color: _fade(AppColors.accentSoft, light),
        border: Border(top: lit(d - 1) ? BorderSide.none : side, bottom: lit(d + 1) ? BorderSide.none : side, left: side, right: side),
      ),
    );
  }

  Widget _row(BuildContext context, Language lang, MonthListLayout l, TextScaler scaler, int d, int n, double labelWidth) {
    final day = dayOf(year, month, d);
    final info = read(day);
    final motion = rowMotion?.call(d) ?? RowMotion.still;
    final rowFade = _isFuture(day, today) ? _future : 1.0;
    final text = parts * motion.text * rowFade;
    final number = dots * motion.text * rowFade;
    final dot = dots * motion.dot * rowFade;
    final band = parts * motion.text * rowFade;
    final fs = l.fontSize;
    final weekday = day.weekday;
    final isToday = _isToday(day, today);
    Widget at(double left, double width, Widget child) => Positioned(left: left, width: width, top: 0, bottom: 0, child: child);

    Widget content = Stack(
      clipBehavior: Clip.none,
      children: [
        if (weekday >= 6) Positioned.fill(child: ColoredBox(key: Key('month.weekend.$d'), color: _fade(AppColors.weekend, band))),
        if (isToday) Positioned.fill(child: ColoredBox(key: const Key('month.today'), color: _fade(AppColors.accentSoft, band))),
        if (motion.highlight > 0) Positioned.fill(child: _target(d, n, motion.highlight)),
        if (weekday == 7 && d < n)
          Positioned.fill(child: CustomPaint(key: Key('month.sunday.$d'), painter: _DashedLine(_fade(AppColors.screenBorder, band)))),
        at(l.numberX - 0.95 * fs, 1.9 * fs, Center(
          child: Text('$d', textScaler: scaler, maxLines: 1, style: AppFonts.pixel(fontSize: 0.82 * fs, color: _fade(AppColors.textMuted, number))),
        )),
        at(l.letterX - 0.55 * fs, 1.1 * fs, Center(
          child: Text(weekdayLetter(lang, weekday), textScaler: scaler, maxLines: 1, style: AppFonts.pixel(fontSize: 0.75 * fs, color: _fade(AppColors.textMuted, text))),
        )),
        at(l.dotX - l.dotSize / 2, l.dotSize, Center(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              _ListDot(
                dotKey: Key('month.dot.$d'),
                size: l.dotSize,
                color: info.color,
                faded: dayLook?.call(day) == DayLook.faded,
                today: isToday,
                alpha: dot,
                ringKey: const Key('month.todayRing'),
                window: (outlined?.call(day) ?? false) ? outlineColor ?? AppColors.accent : null,
                windowKey: Key('month.window.$d'),
              ),
              ?_pop(pop, day, info.color, l.dotSize),
            ],
          ),
        )),
        at(l.labelX, labelWidth, Align(
          alignment: Alignment.centerLeft,
          child: Text(info.label ?? '', textScaler: scaler, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false,
              style: AppFonts.dot(fontSize: fs, color: _fade(AppColors.text, text))),
        )),
        Positioned(
          left: l.commentX + labelWidth - l.labelWidth,
          right: 8,
          top: 0,
          bottom: 0,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(info.comment ?? '', key: Key('month.comment.$d'), textScaler: scaler, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false,
                style: AppFonts.dot(fontSize: fs, color: _fade(AppColors.text, text * 0.9))),
          ),
        ),
      ],
    );
    content = _spoken(
      label: spokenDay(lang, day, info),
      tap: (at) => onDay(day, at),
      child: GestureDetector(
        key: Key('month.row.$d'),
        behavior: HitTestBehavior.opaque,
        onTapUp: (t) => onDay(day, t.globalPosition),
        child: content,
      ),
    );
    if (rowMotion != null) {
      content = Transform(
        transform: Matrix4.translationValues(motion.translate.dx, motion.translate.dy, 0)..scaleByDouble(motion.scale, motion.scale, 1, 1),
        child: content,
      );
    }
    return Positioned(left: 0, top: (d - 1) * l.rowHeight, width: l.width, height: l.rowHeight, child: content);
  }
}

/// A week, Monday to Sunday, seven tall rows (spec « La vue Semaine »).
class WeekList extends StatelessWidget {
  final DateTime monday;
  final DayReader read;
  final DateTime today;
  final void Function(DateTime day, Offset global) onDay;
  final CellChange? pop;

  /// The month → week path: [parts] fades everything but the dots, [dots]
  /// the dots — except a [solo] day's, which has no row to come from and
  /// comes with the text.
  final double parts;
  final double dots;
  final bool Function(DateTime day)? solo;
  final DayLook Function(DateTime day)? dayLook;

  /// The Cycle's estimated window: its days, and its colour (else accent).
  final bool Function(DateTime day)? outlined;
  final Color? outlineColor;

  const WeekList({
    super.key,
    required this.monday,
    required this.read,
    required this.today,
    required this.onDay,
    this.pop,
    this.parts = 1,
    this.dots = 1,
    this.solo,
    this.dayLook,
    this.outlined,
    this.outlineColor,
  });

  @override
  Widget build(BuildContext context) {
    final lang = Provider.of<LanguageProvider>(context).lang;
    return LayoutBuilder(builder: (context, constraints) {
      final l = WeekListLayout.of(constraints.biggest);
      final scaler = MediaQuery.textScalerOf(context);
      final days = ZoomPeriod.week(monday).days;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < 7; i++) _row(lang, l, scaler, i, days[i], constraints.maxWidth),
        ],
      );
    });
  }

  Widget _row(Language lang, WeekListLayout l, TextScaler scaler, int i, DateTime day, double width) {
    final info = read(day);
    final future = _isFuture(day, today);
    final rowFade = future ? _future : 1.0;
    final text = parts * rowFade;
    final dot = (solo?.call(day) ?? false ? parts : dots) * rowFade;
    final isToday = _isToday(day, today);
    final coloured = info.color != null;
    final showMonth = i == 0 || day.day == 1;
    // The comment's lines: what the row leaves once the date and the label
    // are set, at the text's own scale.
    final s = scaler.scale(1);
    final lines = math.max(1, ((l.rowHeight - 36 * s) / (18 * s)).floor());
    final String label;
    final String? under;
    if (coloured) {
      label = (info.label ?? '').toUpperCase();
      under = info.comment;
    } else if (!future) {
      label = LanguageProvider.textOf(lang, 'zoom.notYet')!.toUpperCase();
      under = null;
    } else {
      label = '';
      under = null;
    }
    final String? hint = coloured
        ? (info.comment == null || info.comment!.isEmpty ? LanguageProvider.textOf(lang, 'zoom.addComment') : null)
        : (future ? null : LanguageProvider.textOf(lang, 'zoom.tapToColor'));
    final muted = _fade(AppColors.textMuted, text);

    final content = Stack(
      children: [
        if (day.weekday >= 6) Positioned.fill(child: ColoredBox(key: const Key('week.weekend'), color: _fade(AppColors.weekend, text))),
        if (isToday) Positioned.fill(child: ColoredBox(key: const Key('week.today'), color: _fade(AppColors.accentSoft, text))),
        if (i < 6) Positioned.fill(child: CustomPaint(painter: _DashedLine(_fade(AppColors.screenBorder, text)))),
        // Taller text than the row (a large system setting) is cut, never
        // an overflow.
        Positioned.fill(
          child: ClipRect(
            child: OverflowBox(
              alignment: Alignment.topLeft,
              minHeight: 0,
              maxHeight: double.infinity,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(WeekListLayout.padLeft, WeekListLayout.padTop, WeekListLayout.padRight, WeekListLayout.padBottom),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: WeekListLayout.dateWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(weekdayShort(lang, day.weekday).toUpperCase(), textScaler: scaler, maxLines: 1, softWrap: false,
                              style: AppFonts.pixel(fontSize: 9, color: muted).copyWith(height: 1.35)),
                          Text('${day.day}', textScaler: scaler, maxLines: 1, style: AppFonts.pixel(fontSize: 17, color: _fade(AppColors.text, text))),
                          if (showMonth)
                            Text(monthShort(lang, day.month), textScaler: scaler, maxLines: 1, softWrap: false,
                                style: AppFonts.pixel(fontSize: 9, color: muted).copyWith(height: 1.35)),
                        ],
                      ),
                    ),
                    const SizedBox(width: WeekListLayout.gap),
                    Padding(
                      padding: const EdgeInsets.only(top: WeekListLayout.dotTop),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          _ListDot(
                            dotKey: Key('week.dot.$i'),
                            size: l.dotSize,
                            color: info.color,
                            faded: dayLook?.call(day) == DayLook.faded,
                            today: isToday,
                            alpha: dot,
                            window: (outlined?.call(day) ?? false) ? outlineColor ?? AppColors.accent : null,
                            windowKey: Key('week.window.$i'),
                          ),
                          ?_pop(pop, day, info.color, l.dotSize),
                        ],
                      ),
                    ),
                    const SizedBox(width: WeekListLayout.gap),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // A legend's name is the person's: cut when long. The
                          // app's own words are made smaller, never cut.
                          if (label.isNotEmpty && coloured)
                            Text(label, textScaler: scaler, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false,
                                style: AppFonts.pixel(fontSize: 10.5, color: _fade(AppColors.text, text)).copyWith(letterSpacing: 0.4))
                          else if (label.isNotEmpty)
                            _whole(Text(label, textScaler: scaler, maxLines: 1, softWrap: false,
                                style: AppFonts.pixel(fontSize: 10.5, color: muted).copyWith(letterSpacing: 0.4))),
                          if (under != null && under.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(under, key: Key('week.comment.$i'), textScaler: scaler, maxLines: lines, overflow: TextOverflow.ellipsis,
                                style: AppFonts.dot(fontSize: 12.5, color: _fade(AppColors.text, text)).copyWith(height: 1.45)),
                          ] else if (hint != null) ...[
                            const SizedBox(height: 3),
                            _whole(Text(hint, textScaler: scaler, maxLines: 1, softWrap: false,
                                style: AppFonts.dot(fontSize: 12.5, color: muted).copyWith(height: 1.45))),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
    return Positioned(
      left: 0,
      top: i * l.rowHeight,
      width: width,
      height: l.rowHeight,
      child: _spoken(
        label: spokenDay(lang, day, info),
        tap: (at) => onDay(day, at),
        child: GestureDetector(
          key: Key('week.row.$i'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (t) => onDay(day, t.globalPosition),
          child: content,
        ),
      ),
    );
  }
}
