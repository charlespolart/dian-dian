# Voir un tracker par mois et par semaine (chantier 7) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Three fixed levels for a tracker (Année, Mois, Semaine) joined by one fixed path that the pinch, the selector and a month's letter move along; pages that turn under the finger at every level; a left bar that folds and unfolds with a swipe.

**Architecture:** Pure rules and words in `lib/data/zoom.dart`; the two new views (`MonthList`, `WeekList`) and the paths' geometry and painter as their own widgets files; a `ZoomController` (the acquired period, read by the bar) and a `ZoomStage` (draws the views, plays the paths and the pages, reads the fingers through one raw `Listener`) that replaces the grid area of `TrackerScreen`. The year view stays `TrackerGrid`, unchanged in its look; during the year ↔ month path the year is drawn by a `CustomPainter` from the same geometry. Cells are read and written by date, so a week across two years reads and writes the right year.

**Tech Stack:** Flutter/Dart, provider, flutter_test. No new dependency.

**Spec:** `docs/superpowers/specs/2026-11-25-tracker-zoom-design.md` (the trial page, version 2, https://claude.ai/artifact/TonXNPhgKSxYvDwVet948j, holds the path's formulas used below; its « ESSAI » settings are not in the app).

## Global Constraints

- Never run `dart format` in `flutter_app` (hand-laid code up to ~140 columns). Gates: `cd flutter_app && flutter analyze` clean and `flutter test` green.
- Never set, read or test the VIP flag; Premium in tests only via `PremiumProvider.applyServerPremium(true)`. Before each commit: `git diff | grep '^[+-]' | grep -i vip` shows nothing new.
- Every new word in four languages (fr, en, zh-CN, zh-TW). French puts ` ` before « : ». App Chinese never uses 您. English spells « color ».
- Colours derived from the theme mix toward the theme's background (the grid's backdrop `Color.alphaBlend(AppColors.screen, AppColors.shell)`), never toward white or black; checked in the seven themes, light and dark.
- Every duration lives in `lib/theme/motion.dart` and is read through `AppMotion.of` (zero under reduced motion): « Réduire les animations : le changement est immédiat, sans fondu ni déplacement, au doigt comme au bouton ».
- Values pinned by the spec: dead zone 5 % (`ln 1.05`); path complete when the spread doubles or halves (`ln 2`, « Moyen »); release finishes when `q ≥ 0.5`, in `120 + 280 × remaining` ms, `Curves.easeOutCubic`; selector or letter: 440 ms `Curves.easeInOutCubic`; two levels: 320 ms `Curves.easeInCubic` then 320 ms `Curves.easeOutCubic`; a gesture starts beyond 9 px, sideways when more horizontal than vertical; a page turns past 30 % of the width, or past 30 px with more than 0.35 px/ms in that direction over the last 100 ms; month view row = grid height ÷ days, text `0.52 × row` in 9–13.5 px, dot `0.68 × row` in 9–18 px; week view dot `0.28 × row` in 16–26 px; future days at 45 % opacity; the target lights up (`accentSoft` fill, `accent` outline) and fades out by `t = 0.4`.
- Sounds: no new cue. Zoom acquired → `panelOpen` toward a closer level, `panelClose` toward a wider one; crossing the half during a pinch → the light vibration of `select` alone (`AudioService.feel(Haptic.light)`); page turned (swipe, arrows, Aujourd'hui) → `stepNext` / `stepPrev`; bar folded or unfolded by a swipe → `panelClose` / `panelOpen`; « C'est déjà toute l'année » and a pinch that goes back → nothing.
- Usages noted (tips' record, never removed): `zoom.pinch`, `zoom.selector`, `zoom.letter`, `page.swipe`, `page.arrows`, `sidebar.swipe`, `sidebar.chevron`, `view.zoomed`.
- Nothing on the server; neither the level nor the bar's state is kept: a tracker always opens on the year, bar unfolded.
- Month and Week views are free: no wall, no lock.
- Commits on `feat/tracker-zoom` (check `git branch --show-current` first), messages without attribution lines. Changelog entries under « Unreleased ».

## Review Focus

- A second finger landing during a page swipe, or a third finger during a pinch: the swipe drops back at once and the pinch takes over; extra fingers change nothing; a finger left after a pinch does nothing until all are up (Task 8 test « a second finger turns a swipe into a pinch; a third changes nothing »).
- A tap landing while a path or a page plays by itself, or at the end of a pinch or swipe: ignored, never a coloured day nor an editor (Task 8 test « no day is coloured by a gesture, nor while a path plays »).
- The tracker's data changing mid-path (a remote edit, the full copy arriving, a colour from the editor): the path keeps going and lands on the fresh data, no exception (Task 7 test « data changing mid-path »).
- Months of 28 to 31 days and weeks across two months or two years (February 2027; the week of 1 March 2027; the week of 28 December 2026): every row lands on its week row or leaves with the spacing, and the right year is read and written (Task 6 and Task 9 tests).
- A pointer cancelled by the system (app sent to the background, a call) mid-pinch or mid-swipe: the view goes back, nothing is acquired (Task 8 test « a cancelled pointer acquires nothing »).

---

### Task 1: The zoom's rules and words

**Files:**
- Create: `flutter_app/lib/data/zoom.dart`
- Modify: `flutter_app/lib/data/tips.dart` (class `Usage`), `flutter_app/lib/theme/motion.dart`, `flutter_app/lib/providers/language_provider.dart` (four maps)
- Test: `flutter_app/test/zoom_test.dart`

**Interfaces:**
- Produces (all in `zoom.dart`, dates are UTC midnights):
  - `enum ZoomLevel { year, month, week }` with `int get depth` (0, 1, 2).
  - `class ZoomPeriod` — `final ZoomLevel level; final int year; final int month; final DateTime monday;` constructors `ZoomPeriod.year(int year)`, `ZoomPeriod.month(int year, int month)`, `ZoomPeriod.week(DateTime anyDay)` (its Monday; `year`/`month` are its Thursday's, ISO-like); `ZoomPeriod shifted(int dir)`; `List<DateTime> get days` (month: every day; week: 7 days; year: empty); `bool contains(DateTime day)`; `DateTime get start` (1 January, the 1st, the Monday); value equality.
  - `DateTime mondayOf(DateTime day)`; `DateTime dayOf(int year, int month, int day)` (= `DateTime.utc`).
  - `ZoomPeriod todayPeriod(ZoomLevel level, DateTime today)`.
  - `DateTime defaultWeek(int year, int month, DateTime today)` — today's Monday when (year, month) is today's month, else the Monday of the 1st.
  - `int pageDirection(ZoomPeriod from, ZoomPeriod to)` — sign of `to.start − from.start`.
  - `double pinchProgress(double spreadRatio)` — `q = (|ln s| − ln 1.05) / (ln 2 − ln 1.05)` clamped to [0, 1].
  - `int? pinchDirection(double spreadRatio)` — null inside the dead zone, 1 spreading, −1 pinching.
  - `bool pageTurns({required double offset, required double width, required double velocity})` — velocity in px/ms, signed like the offset.
  - `bool foldCommits({required double moved, required double velocity})` — `moved` in [0, 1] of the bar's travel, velocity px/ms toward the end: `moved >= 0.5 || (moved >= 0.15 && velocity > 0.35)`.
  - `double smoothstep(double a, double b, double x)` (the trial's `smooth`), `double along(double e) => 1 − (1 − e)²`.
  - Words: `String periodLabel(Language lang, ZoomPeriod p)`, `String weekOfLabel(Language lang, DateTime monday)`, `String monthName(Language lang, int month)`, `String monthShort(Language lang, int month)`, `String weekdayShort(Language lang, int weekday)`, `String weekdayLetter(Language lang, int weekday)`.
- `Usage.zoomPinch = 'zoom.pinch'`, `zoomSelector = 'zoom.selector'`, `zoomLetter = 'zoom.letter'`, `pageSwipe = 'page.swipe'`, `pageArrows = 'page.arrows'`, `sidebarSwipe = 'sidebar.swipe'`, `sidebarChevron = 'sidebar.chevron'`, `viewZoomed = 'view.zoomed'`.
- `AppMotion.zoomPath` (440 ms), `AppMotion.zoomStep` (320 ms), `static Duration zoomRelease(double remaining)` (`120 + 280 × remaining` ms), `static Duration pageSettle(double remaining)` (`120 + 220 × remaining` ms, the turn and the fold finishing), `AppMotion.pageBack` (200 ms), `AppMotion.hintLinger` (1300 ms, the end message after the release).
- Language keys (all four maps): `date.monthShort.1..12`, `date.weekdayShort.1..7`, `date.weekdayLetter.1..7`, `zoom.year`, `zoom.month`, `zoom.week`, `zoom.yearShort`, `zoom.monthShort`, `zoom.weekShort`, `zoom.hint.into`, `zoom.hint.intoRelease`, `zoom.hint.backYear`, `zoom.hint.backYearRelease`, `zoom.hint.backMonth`, `zoom.hint.backMonthRelease`, `zoom.hint.weekOf`, `zoom.closest`, `zoom.wholeYear`, `zoom.addComment`, `zoom.tapToColor`, `zoom.notYet`, `zoom.openMonth`, `zoom.levels`.

Copy (fr / en / zh-CN / zh-TW):

| key | fr | en | zh-CN | zh-TW |
|---|---|---|---|---|
| `date.monthShort.N` | janv. févr. mars avr. mai juin juil. août sept. oct. nov. déc. | Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec | 1月 … 12月 | 1月 … 12月 |
| `date.weekdayShort.N` | lun. mar. mer. jeu. ven. sam. dim. | Mon Tue Wed Thu Fri Sat Sun | 周一 … 周日 | 週一 … 週日 |
| `date.weekdayLetter.N` | L M M J V S D | M T W T F S S | 一 二 三 四 五 六 日 | 一 二 三 四 五 六 日 |
| `zoom.year` / `month` / `week` | ANNÉE / MOIS / SEMAINE | YEAR / MONTH / WEEK | 年 / 月 / 周 | 年 / 月 / 週 |
| `zoom.yearShort` / `monthShort` / `weekShort` | A / M / S | Y / M / W | 年 / 月 / 周 | 年 / 月 / 週 |
| `zoom.hint.into` | Écartez encore : {target} | Spread more: {target} | 继续张开：{target} | 繼續張開：{target} |
| `zoom.hint.intoRelease` | Lâchez : {target} | Let go: {target} | 松手：{target} | 放開：{target} |
| `zoom.hint.backYear` | Rapprochez encore : l'année | Pinch more: the year | 继续捏合：全年 | 繼續捏合：全年 |
| `zoom.hint.backYearRelease` | Lâchez : retour à l'année | Let go: back to the year | 松手：回到全年 | 放開：回到全年 |
| `zoom.hint.backMonth` | Rapprochez encore : le mois | Pinch more: the month | 继续捏合：整月 | 繼續捏合：整月 |
| `zoom.hint.backMonthRelease` | Lâchez : retour au mois | Let go: back to the month | 松手：回到整月 | 放開：回到整月 |
| `zoom.hint.weekOf` | semaine du {date} | week of {date} | {date}这一周 | {date}這一週 |
| `zoom.closest` | C'est la vue la plus proche | This is the closest view | 已经是最近的视图 | 已經是最近的檢視 |
| `zoom.wholeYear` | C'est déjà toute l'année | This is already the whole year | 已经是全年了 | 已經是全年了 |
| `zoom.addComment` | + commentaire | + comment | + 备注 | + 備註 |
| `zoom.tapToColor` | Toucher pour colorier | Tap to color | 点一下来涂色 | 點一下來塗色 |
| `zoom.notYet` | Pas encore noté | Not noted yet | 还没记录 | 還沒記錄 |
| `zoom.openMonth` | Ouvrir {month} | Open {month} | 打开{month} | 打開{month} |
| `zoom.levels` | Vue | View | 视图 | 檢視 |

(If the app already names a day's comment differently in Chinese — grep the editor's comment label — `zoom.addComment` uses that word.)

Period labels (`periodLabel`, upper case in fr/en):

| period | fr | en | zh |
|---|---|---|---|
| year 2026 | `2026` | `2026` | `2026` |
| November 2026 | `NOVEMBRE 2026` | `NOVEMBER 2026` | `2026年11月` |
| week of 23 Nov 2026 | `23 – 29 NOV. 2026` | `23 – 29 NOV 2026` | `2026年11月23日–29日` |
| week of 30 Nov 2026 | `30 NOV. – 6 DÉC. 2026` | `30 NOV – 6 DEC 2026` | `2026年11月30日–12月6日` |
| week of 28 Dec 2026 | `28 DÉC. 2026 – 3 JANV. 2027` | `28 DEC 2026 – 3 JAN 2027` | `2026年12月28日–2027年1月3日` |

`weekOfLabel`: fr `23 nov.`, en `23 Nov`, zh `11月23日` (the `{date}` of `zoom.hint.weekOf`).

- [ ] **Step 1: Write the failing tests** in `flutter_app/test/zoom_test.dart`:

```dart
test('periods: a week is its Monday, its year and month are its Thursday\'s', () {
  final w = ZoomPeriod.week(DateTime.utc(2027, 1, 1));
  expect([w.monday, w.year, w.month], [DateTime.utc(2026, 12, 28), 2026, 12]);
  expect(ZoomPeriod.week(DateTime.utc(2026, 12, 31)).shifted(1), ZoomPeriod.week(DateTime.utc(2027, 1, 4)));
  expect(ZoomPeriod.week(DateTime.utc(2027, 1, 4)).year, 2027);
  expect(ZoomPeriod.month(2026, 12).shifted(1), ZoomPeriod.month(2027, 1));
  expect(ZoomPeriod.month(2027, 1).shifted(-1), ZoomPeriod.month(2026, 12));
  expect(ZoomPeriod.year(2026).shifted(-1), ZoomPeriod.year(2025));
  expect(ZoomPeriod.month(2027, 2).days.length, 28);
  expect(ZoomPeriod.month(2028, 2).days.length, 29);
  expect(ZoomPeriod.week(DateTime.utc(2026, 11, 30)).days.last, DateTime.utc(2026, 12, 6));
});

test('the week the selector opens: today\'s in today\'s month, else the one of the 1st', () {
  final today = DateTime.utc(2026, 11, 24);
  expect(defaultWeek(2026, 11, today), DateTime.utc(2026, 11, 23));
  expect(defaultWeek(2026, 12, today), DateTime.utc(2026, 11, 30));
  expect(defaultWeek(2024, 11, today), DateTime.utc(2024, 10, 28));
  expect(todayPeriod(ZoomLevel.week, today), ZoomPeriod.week(DateTime.utc(2026, 11, 23)));
});

test('the pinch: nothing inside 5 %, done when the spread doubles or halves, never beyond', () {
  expect(pinchDirection(1.04), isNull);
  expect(pinchDirection(1 / 1.04), isNull);
  expect([pinchDirection(1.06), pinchDirection(0.9)], [1, -1]);
  expect(pinchProgress(1.05), 0);
  expect(pinchProgress(2), closeTo(1, 1e-9));
  expect(pinchProgress(0.5), closeTo(1, 1e-9));
  expect(pinchProgress(3), 1);
  expect(pinchProgress(1.6), closeTo(0.6537, 1e-3));
  expect(pinchProgress(1.2), closeTo(0.2072, 1e-3));
});

test('a page turns past 30 % of the width, or past 30 px with momentum the same way', () {
  expect(pageTurns(offset: -121, width: 400, velocity: 0), isTrue);
  expect(pageTurns(offset: -119, width: 400, velocity: 0), isFalse);
  expect(pageTurns(offset: 31, width: 400, velocity: 0.36), isTrue);
  expect(pageTurns(offset: 31, width: 400, velocity: -0.5), isFalse);
  expect(pageTurns(offset: 29, width: 400, velocity: 2), isFalse);
});

test('the bar finishes folding past half its travel, or a quarter of it… with momentum', () {
  expect(foldCommits(moved: 0.5, velocity: 0), isTrue);
  expect(foldCommits(moved: 0.2, velocity: 0.4), isTrue);
  expect(foldCommits(moved: 0.2, velocity: 0.3), isFalse);
  expect(foldCommits(moved: 0.1, velocity: 3), isFalse);
});

test('the period in words, in the four languages', () {
  for (final (lang, labels) in [
    (Language.fr, ['2026', 'NOVEMBRE 2026', '23 – 29 NOV. 2026', '30 NOV. – 6 DÉC. 2026', '28 DÉC. 2026 – 3 JANV. 2027']),
    (Language.en, ['2026', 'NOVEMBER 2026', '23 – 29 NOV 2026', '30 NOV – 6 DEC 2026', '28 DEC 2026 – 3 JAN 2027']),
    (Language.zhCN, ['2026', '2026年11月', '2026年11月23日–29日', '2026年11月30日–12月6日', '2026年12月28日–2027年1月3日']),
  ]) {
    expect([
      for (final p in [ZoomPeriod.year(2026), ZoomPeriod.month(2026, 11), ZoomPeriod.week(DateTime.utc(2026, 11, 23)),
        ZoomPeriod.week(DateTime.utc(2026, 11, 30)), ZoomPeriod.week(DateTime.utc(2026, 12, 28))]) periodLabel(lang, p)
    ], labels, reason: '$lang');
  }
  expect(weekOfLabel(Language.fr, DateTime.utc(2026, 11, 23)), '23 nov.');
});

test('every zoom word in the four languages, French colons unbreakable, no 您', () {
  final keys = [for (final k in LanguageProvider.keysOf(Language.fr)) if (k.startsWith('zoom.') || k.startsWith('date.monthShort.') || k.startsWith('date.weekdayShort.') || k.startsWith('date.weekdayLetter.')) k];
  expect(keys, hasLength(23 + 12 + 7 + 7));
  for (final lang in Language.values) {
    for (final k in keys) {
      expect(LanguageProvider.textOf(lang, k), isNotNull, reason: '$lang $k');
      expect(LanguageProvider.textOf(lang, k), isNot(contains('您')));
    }
  }
  for (final k in keys) {
    expect(LanguageProvider.textOf(Language.fr, k), isNot(contains(' :')), reason: k);
  }
});

test('the usage names the tips will read, and the zoom\'s durations', () {
  expect([Usage.zoomPinch, Usage.zoomSelector, Usage.zoomLetter, Usage.pageSwipe, Usage.pageArrows, Usage.sidebarSwipe, Usage.sidebarChevron, Usage.viewZoomed],
      ['zoom.pinch', 'zoom.selector', 'zoom.letter', 'page.swipe', 'page.arrows', 'sidebar.swipe', 'sidebar.chevron', 'view.zoomed']);
  expect([AppMotion.zoomPath, AppMotion.zoomStep, AppMotion.zoomRelease(1), AppMotion.zoomRelease(0), AppMotion.pageSettle(0.5)],
      [const Duration(milliseconds: 440), const Duration(milliseconds: 320), const Duration(milliseconds: 400), const Duration(milliseconds: 120), const Duration(milliseconds: 230)]);
});
```

- [ ] **Step 2: Run** `cd flutter_app && flutter test test/zoom_test.dart` — Expected: FAIL (compile errors: `zoom.dart` missing).
- [ ] **Step 3: Implement** `zoom.dart`, the eight `Usage` names, the `AppMotion` durations (doc comments say what each times) and the 49 keys in the four maps. Day arithmetic in UTC (`DateTime.utc(y, m, d + n)`), never `Duration(days:)` on local dates.
- [ ] **Step 4: Run** `flutter test test/zoom_test.dart` — Expected: PASS; `flutter analyze` clean.
- [ ] **Step 5: Commit** `git add -A flutter_app/lib/data/zoom.dart flutter_app/lib/data/tips.dart flutter_app/lib/theme/motion.dart flutter_app/lib/providers/language_provider.dart flutter_app/test/zoom_test.dart && git commit -m "Zoom, task 1: the periods (a week is its Monday, its Thursday's year), the pinch's progress, the page's and the bar's rules, the words in four languages, the usage names, the durations"`

### Task 2: `accentSoft` and `weekend` from each theme

**Files:**
- Modify: `flutter_app/lib/theme/app_theme.dart`
- Test: `flutter_app/test/app_theme_test.dart` (create if absent; else add a group)

**Interfaces:**
- Produces: `AppThemeColors.backdrop` (`Color.alphaBlend(screen, shell)`), `AppThemeColors.accentSoft` (= `Color.lerp(backdrop, accent, 0.16)`), `AppThemeColors.weekend` (= `Color.lerp(backdrop, textWarm, 0.07)`), and the static `AppColors.backdrop`, `AppColors.accentSoft`, `AppColors.weekend`.

- [ ] **Step 1: Write the failing test** `'accentSoft and weekend sit between the grid\'s backdrop and the accent or warm text, in every theme'`: for each `AppThemeType`, every channel of `accentSoft` lies between `backdrop` and `accent` (inclusive), likewise `weekend` between `backdrop` and `textWarm`; both differ from `backdrop`; a dark theme (`backdrop.computeLuminance() < 0.5`) keeps both below 0.5 luminance; Default's `weekend` is within 6 per channel of the trial's `#F8F4E8`.
- [ ] **Step 2: Run** `flutter test test/app_theme_test.dart` — Expected: FAIL (getters missing).
- [ ] **Step 3: Implement** the three getters on `AppThemeColors` and their `AppColors` statics. Replace the existing inline `Color.alphaBlend(AppColors.screen, AppColors.shell)` in `tracker_grid.dart` with `AppColors.backdrop`.
- [ ] **Step 4: Run** the test and `flutter analyze` — Expected: PASS, clean.
- [ ] **Step 5: Commit** `Zoom, task 2: accentSoft and weekend drawn from each theme toward its backdrop`.

The look is checked on screen in Task 5 (seven themes); a mix ratio changed there is a ledger ruling.

### Task 3: Cells read and written by date; the day editor crosses years

**Files:**
- Modify: `flutter_app/lib/providers/cells_provider.dart`, `flutter_app/lib/widgets/grid_geometry.dart` (`stepDay`), `flutter_app/lib/widgets/cell_editor_dialog.dart`
- Test: `flutter_app/test/cells_provider_test.dart`, the existing `stepDay` test file (grep `stepDay(` in `test/`), `flutter_app/test/tracker_screen_test.dart` (editor cases)

**Interfaces:**
- Produces: `CellModel? getCell(int month, int day, {int? year})`, `String? getCellColor(int month, int day, {int? year})`, `Future<void> setCell(int month, int day, String color, {String? comment, int? year})`, `Future<void> deleteCell(int month, int day, {int? year})` — `year` defaults to the current year; the current year pointer never moves. `({int year, int month, int day}) stepDay(int year, int month, int day, int delta)` — never null, crosses 31 December ↔ 1 January (doc comment updated: CONFIRMATION point 27 done).
- The editor keeps its own `_year`; title, reads and writes use it.

- [ ] **Step 1: Write the failing tests:**
  - cells_provider_test `'a day of another year is read and written there, the current year stays'`: provider with copy for 2026 and 2027, `setContext(year: 2026)`; `await setCell(1, 1, '#A1', year: 2027)` → `cellsFor('p0', 2027)!.get(1, 1)!.color == '#A1'`, `cellsFor('p0', 2026)!.get(1, 1) == null`, `currentYear == 2026`, `lastChange!.year == 2027`, the recorded change carries `'year': 2027`; `getCell(1, 1, year: 2027)` finds it; `deleteCell(1, 1, year: 2027)` removes it and records `cell.clear` with 2027.
  - stepDay `'the day after 31 December is 1 January of the next year, and back'`: `stepDay(2026, 12, 31, 1) == (year: 2027, month: 1, day: 1)`, `stepDay(2027, 1, 1, -1) == (year: 2026, month: 12, day: 31)`, `stepDay(2027, 2, 28, 1) == (year: 2027, month: 3, day: 1)` (replace the old « null out of the year » expectations).
  - tracker_screen_test `'the editor\'s arrow crosses into the next year and colours that year\'s day'`: harness with days for 2026 and 2027, open `CellEditorDialog.show(year: 2026, month: 12, day: 31)`, tap the `>` arrow of the editor's `SwipeNav` → title shows `1 Jan 2027`; choose legend `Sport` and save → `harness.cells.cellsFor('p0', 2027)!.get(1, 1)` coloured, `cells.currentYear == 2026`.
- [ ] **Step 2: Run** the three files — Expected: FAIL.
- [ ] **Step 3: Implement.** `setCell`/`deleteCell` resolve `final y = year ?? _currentYear` and use it everywhere `_currentYear` was used (entry, change, record). Editor: `late int _year = widget.year`; every `cells.getCell/setCell/deleteCell` passes `year: _year`; `_navigateDay` takes the returned year; the title uses `_year`. Grep the editor for any other read of the provider's current year (`cells.cells`, `currentYear`) and pass `_year` there too.
- [ ] **Step 4: Run** the three files, then `flutter test` — Expected: PASS, whole suite green.
- [ ] **Step 5: Commit** `Zoom, task 3: cells read and written by their own year; the day editor crosses 31 December`.

### Task 4: The year grid gives its layout and its month letters to the zoom

**Files:**
- Modify: `flutter_app/lib/widgets/tracker_grid.dart`
- Test: `flutter_app/test/tracker_grid_test.dart` (create if absent)

**Interfaces:**
- Produces: `static ({TrackerGridGeometry geometry, double labelSize}) TrackerGrid.layout(BoxConstraints constraints, TextScaler textScaler)` — the exact computation `build` uses today (build calls it); `static const List<String> TrackerGrid.monthLetters` (the twelve initials, was `_monthLabels`); new optional fields `final void Function(int month)? onMonthTap;` and `final String Function(int month)? monthTapLabel;`. When `onMonthTap` is set, each header cell (column width × row height, CONFIRMATION point 2) carries an opaque `GestureDetector(key: Key('grid.month.$month'), onTap: …)` inside `Semantics(button: true, label: monthTapLabel?.call(month))`, laid over the chrome (the chrome stays under `IgnorePointer`).

- [ ] **Step 1: Write the failing tests:** `'layout is the one the grid draws with'` (pump a `TrackerGrid` in a 360×600 box; `TrackerGrid.layout(BoxConstraints.tight(Size(360, 600)), TextScaler.noScaling).geometry.size` equals the grid's `SizedBox` size); `'a month letter opens its month when asked'` (tap `Key('grid.month.11')` → `onMonthTap` got 11; without `onMonthTap`, no such key); `'the letters are buttons for a screen reader'` (semantics label from `monthTapLabel`, `isButton`).
- [ ] **Step 2: Run** — Expected: FAIL.
- [ ] **Step 3: Implement** by extracting the first lines of `build` into `layout` (behaviour unchanged) and adding the header tap row.
- [ ] **Step 4: Run** the file and `flutter test` — Expected: PASS.
- [ ] **Step 5: Commit** `Zoom, task 4: the year grid's layout shared, its month letters tappable`.

### Task 5: The month view and the week view

**Files:**
- Create: `flutter_app/lib/widgets/day_lists.dart`
- Test: `flutter_app/test/day_lists_test.dart`

**Interfaces:**
- Consumes: Task 1 words, Task 2 colours, `DotPop` and `CellChange` (existing).
- Produces:
  - `typedef DayInfo = ({String? color, String? label, String? comment});` `typedef DayReader = DayInfo Function(DateTime day);`
  - `class MonthListLayout { final double rowHeight, fontSize, dotSize, numberX, letterX, dotX, labelX, commentX; factory MonthListLayout.of(Size size, int days); Offset dotCentre(int day); Offset numberCentre(int day); }` — row `rowHeight = H / days`; `fontSize = clamp(0.52 × row, 9, 13.5)`; `dotSize = clamp(0.68 × row, 9, 18)`; columns from the row's left: padding 4, day number `1.9 × fs` (text centred in it), gap 6, weekday letter `1.1 × fs`, gap 6, dot `dotSize`, gap 6, label `3.8 × fs`, gap 6, comment to `width − 8`.
  - `class WeekListLayout { final double rowHeight, dotSize, dotX, dotY0; final int commentLines; factory WeekListLayout.of(Size size); Offset dotCentre(int index); }` — `rowHeight = H / 7`; `dotSize = clamp(0.28 × row, 16, 26)`; row padding L8 T8 R10 B6; date column 42 px, gap 10; dot top at 8 + 2; `commentLines = max(1, ((row − 36) / 18).floor())`.
  - `class RowMotion { final Offset translate; final double scale; final double text; final double dot; final double highlight; static const still; }`
  - `MonthList({Key? key, required int year, required int month, required DayReader read, required DateTime today, required void Function(DateTime day, Offset global) onDay, CellChange? pop, double parts = 1, double dots = 1, RowMotion Function(int day)? rowMotion})` (rows `Key('month.row.$day')`; tests find the views by type: during a swipe two of them live side by side).
  - `WeekList({Key? key, required DateTime monday, required DayReader read, required DateTime today, required void Function(DateTime day, Offset global) onDay, CellChange? pop, double parts = 1, double dots = 1, bool Function(DateTime day)? solo})` (rows `Key('week.row.$i')`, `i` 0 = Monday).
- Month row, left to right: day number (pixel `0.82 × fs`, `textMuted`), weekday letter (pixel `0.75 × fs`, `textMuted`), dot (empty: `dotEmpty` + 0.5 px `dotBorder`; today: a 1.5 px `accent` ring 2 px outside), legend label (DotGothic `fs`, `text`, one line, ellipsis), comment preview (DotGothic `fs`, `text` at 0.9, one line, « … »). No comment badge. Bands behind the row: `weekend` on Saturday and Sunday, a dashed `screenBorder` line under each Sunday but the month's last day, `accentSoft` on today (`Key('month.today')`); a future day's whole row at 0.45 opacity. Text scale clamped to `max(1, 0.8 × row / fs)` so a line never overflows its row. `parts` fades weekday, label, comment and bands; `dots` fades dots and day numbers; `rowMotion(day)` (the month → week path) transforms each row about its top-left and gives its `text`, `dot` and `highlight` (`accentSoft` fill + 1.5 px `accent` outline, `Key('month.target.$day')`).
- Week row: day abbreviation upper case (pixel 9, `textMuted`), the date (pixel 17, `text`), the month abbreviation (pixel 9, `textMuted`) on the first row and on a 1st; the dot; the label upper case (pixel 10.5, `text`; « PAS ENCORE NOTÉ » from `zoom.notYet` in `textMuted` for a past empty day, nothing for a future day); the comment in full (DotGothic 12.5, line height 1.45, `commentLines` lines, ellipsis), else `zoom.addComment` in `textMuted` for a coloured day, `zoom.tapToColor` for a past empty day, nothing for a future one. Bands: `weekend` Saturday–Sunday, `accentSoft` today, dashed line between rows; future rows at 0.45. `parts` fades all but the dots; `dots` fades the dots, except days for which `solo` is true (their dot fades with `parts`).
- Whole row is the target: `GestureDetector(behavior: opaque, onTapUp: (d) => onDay(day, d.globalPosition))`, inside `Semantics(button: true, label: '<long date>, <label>, <comment>')` (long date from `LanguageProvider.formatLongDate`).
- A `pop` for a day of the view (same year, month, day) draws a `DotPop` of the row's dot size over its dot.

- [ ] **Step 1: Write the failing tests** (`MaterialApp` + `LanguageProvider` fr, box 360×600, today 24 Nov 2026, a reader over a map):
  - `'November: one row per day filling the height, sizes from the row'` — 30 rows `month.row.*`; row 1 height 20; `MonthListLayout.of(Size(360, 600), 30)` gives `fontSize 10.4`, `dotSize 13.6`; February 2027 at 280 px tall → 28 rows of 10, `fontSize 9` (floor), `dotSize 9` (floor).
  - `'a row: its number, its weekday letter, its label, its comment cut on one line'` — row 2 (Monday) shows `2`, `L`, `Bien`, and a 200-character comment laid out with `maxLines: 1` and `TextOverflow.ellipsis`; no `Key('dot.comment')` anywhere.
  - `'the marks: weekend bands, a line after Sunday, today\'s band and ring, the future faded'` — `Key('month.weekend.7')` and `.8` exist (7–8 Nov 2026 are Saturday, Sunday), not `.9`; `Key('month.sunday.8')` exists, `Key('month.sunday.30')` absent when the 30th is the last day; `Key('month.today')` on row 24; the `Opacity` above row 25 is 0.45, above row 24 is 1.
  - `'a touch anywhere on a row gives its day and where'` — tap near the right end of row 12 → `onDay(DateTime.utc(2026, 11, 12), _)`.
  - `'the week of 30 November: Monday to Sunday, the month written on the first row and on the 1st'` — rows dated 30 to 6; row 0 shows `LUN.`, `30`, `nov.`; row 1 shows `MAR.`, `1`, `déc.`; row 2 shows no month.
  - `'a week row without comment: « + commentaire », « Toucher pour colorier », or nothing to come'` — coloured 30 Nov without comment → `+ commentaire`; empty past day → `PAS ENCORE NOTÉ` and `Toucher pour colorier`; future day → neither.
  - `'a long comment takes the lines the row allows'` — box 360×700 → `WeekListLayout.commentLines == 3`; the comment `Text` has `maxLines: 3`.
  - `'the views in Chinese and at text 1.3 on a small phone: nothing overflows'` — zh-CN and `textScaleFactorTestValue = 1.3`, box 280×480, 31-day month and week; `tester.takeException()` is null; labels of 40 Chinese characters ellipsize.
  - `'the path\'s fades: parts and dots apart'` — `MonthList(parts: 0, dots: 1)`: the `Opacity` over the weekday letter is 0, over the dot 1; `WeekList(parts: 1, dots: 0, solo: (d) => d.month == 12)`: dot of row 0 at 0, dot of row 1 (1 Dec) at 1.
- [ ] **Step 2: Run** `flutter test test/day_lists_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** `day_lists.dart` (rows as `Positioned` children of a `Stack` of the box's size, each wrapped by its `Transform` when `rowMotion` is set).
- [ ] **Step 4: Run** the file and `flutter analyze` — Expected: PASS, clean.
- [ ] **Step 5: Look.** Temporary test rendering the month and the week of November 2026 (a few comments, a coloured today) in the seven themes at 390×700 to PNG (recipe: `reference_simulators` memory — FontLoader for Silkscreen and DotGothic16, `AppColors.setTheme`, `toImage` in `runAsync`, a PIL sheet), look at the sheet: bands readable but quiet, today distinct, dark themes never lit up toward white. Adjust Task 2's ratios if needed (ledger ruling), delete the temporary test and the PNGs.
- [ ] **Step 6: Commit** `Zoom, task 5: the month view (a row per day) and the week view (seven rows, the comments in full)`.

### Task 6: The paths: where everything is at `t`

**Files:**
- Create: `flutter_app/lib/widgets/zoom_paths.dart`
- Test: `flutter_app/test/zoom_paths_test.dart`

**Interfaces:**
- Consumes: `TrackerGridGeometry`, `TrackerGrid.layout`, `TrackerGrid.monthLetters` (Task 4), `MonthListLayout`, `WeekListLayout`, `RowMotion` (Task 5), `smoothstep`, `along` (Task 1), `DottedRing`, `CommentBadge`.
- Produces:
  - `class ColumnFrame { final Offset translate; final double scale; final double text; final double dots; final double dotScale; final double badge; final double highlight; }`
  - `class YearMonthPath { YearMonthPath({required TrackerGridGeometry grid, required Offset origin, required MonthListLayout list, required int month, required double width}); ColumnFrame column(int j, double e); double parts(double e); double dots(double e); Offset dotAt(int month, int day, double e); }` — `j` 0 is the day numbers, 1–12 the months; `origin` is the grid's top-left in the stage (centred, as the static year is).
  - `class MonthWeekPath { MonthWeekPath({required MonthListLayout month, required int year, required int monthNo, required WeekListLayout week, required DateTime monday}); RowMotion row(int day, double e); double parts(double e); double dots(double e); bool solo(DateTime day); }`
  - `class YearPathPainter extends CustomPainter { YearPathPainter({required Animation<double> t, required YearMonthPath Function(Size size) path, required int year, required DayReader read, required DateTime today, required TextStyle labelStyle, required TextScaler textScaler, bool Function(DateTime day)? outlined, Color? outlineColor}) }` — repaints on `t`; paints, per column, inside `translate(column left + frame.translate) · scale(frame.scale)`: the target's highlight (rounded rect inset `(-2, 0, -2, 2)`, radius 8, `accentSoft` + 1.5 px `accent`, alpha `highlight`), the letter (alpha `text`), each day's dot like the grid draws it (empty with border, colour, today's ring, the window's dotted ring) at alpha `dots`, scaled by `dotScale` about its centre, its comment badge at alpha `badge`. Text painters laid out once per paint.

The formulas (the trial's, in the grid's own geometry; `G` grid, `O` origin, `L` list, `jt` = the month, `colLeft(0) = 0`, `colLeft(m) = G.labelColWidth + (m − 1) × G.cellSize`, `w(0) = G.labelColWidth`, `w(m) = G.cellSize`):

```
K   = L.rowHeight / G.rowHeight            p = along(e)            k = 1 + (K − 1) × p
ty  = p × (−O.dy − L.rowHeight)            (header row lands one row above day 1)
target jt:   tx = p × (L.dotX − (O.dx + colLeft(jt)) − K × w(jt) / 2)
numbers 0:   tx = p × (L.numberX − (O.dx + colLeft(0)) − K × w(0) / 2)
other j:     left = O.dx + colLeft(jt) + tx(jt) + (j − jt) × k × G.cellSize + sign(j − jt) × 0.6 × width × p
             tx = left − (O.dx + colLeft(j))      (every month keeps the scaled pitch beside the target, then is pushed away)
away = 1 − smoothstep(0, 0.5, e)           late = 1 − smoothstep(0.85, 1, e)
target:   text = 1 − smoothstep(0, 0.35, e); dots = late; dotScale = 1 + (L.dotSize / (G.dotSize × K) − 1) × p;
          badge = away; highlight = 1 − smoothstep(0, 0.4, e)
numbers:  text = late
others:   text = dots = badge = away
parts(e) = smoothstep(0.45, 1, e)          dots(e) = smoothstep(0.75, 0.95, e)

month → week (M month layout, W week layout, row of day d at top (d − 1) × M.rowHeight, i = days from Monday):
K2 = W.dotSize / M.dotSize                 k = 1 + (K2 − 1) × p
tx = p × (W.dotX − K2 × M.dotX)            ty = p × (W.dotY0 + i × W.rowHeight − ((d − 1) × M.rowHeight + K2 × M.rowHeight / 2))
in the week:  text = 1 − smoothstep(0, 0.45, e); dot = late; highlight = 1 − smoothstep(0, 0.4, e)
outside:      text = dot = 1 − smoothstep(0, 0.5, e)
solo(day) = the day is not in the path's month (its dot comes with the text)
```

- [ ] **Step 1: Write the failing tests** (grid from `TrackerGrid.layout(BoxConstraints.tight(Size(300, 640)), TextScaler.noScaling)`, centred origin; list `MonthListLayout.of(Size(300, 640), 30)`):
  - `'year → month: at 0 nothing moves; at 1 each dot of the month sits on its row\'s dot, at the list\'s size'` — `column(11, 0)` is identity with all opacities 1; for d in [1, 15, 30]: `dotAt(11, d, 1)` within 0.01 px of `list.dotCentre(d)`; the dot's drawn diameter at 1 (`G.dotSize × K × dotScale`) equals `list.dotSize`.
  - `'the day numbers land on the list\'s numbers'` — transformed centre of day 15 in column 0 at `e = 1` equals `list.numberCentre(15)`.
  - `'the other months part to both sides and are gone by half-way'` — `column(10, 0.5).text == 0`, `.dots == 0`; at `e = 1` column 10's right edge is left of 0 and column 12's left edge is beyond `width`; the target's letter is 0 from `e = 0.35`, its highlight 0 from `e = 0.4`, its dots 1 at `e = 0.85` and 0 at 1; badges 0 from 0.5.
  - `'positions run ahead of the fades'` — `along(0.5) == 0.75`; `parts(0.45) == 0`, `parts(1) == 1`, `dots(0.75) == 0`, `dots(0.95) == 1`.
  - `'month → week: the week\'s rows land on the week, the others keep the spacing and leave'` — November 2026 → week of 23 Nov (`WeekListLayout.of(Size(300, 640))`): row 25's dot centre at `e = 1` (row origin + translate + scale × in-row dot offset) equals `week.dotCentre(2)`; row 22 (the Sunday before) lands one week row above row 0 and has `text == dot == 0` from 0.5; row 23's text 0 from 0.45, its dot 1 at 0.85.
  - `'a week across two months: the days of the other month have no starting row'` — November → week of 30 Nov: `solo(DateTime.utc(2026, 12, 1))` true, `solo(DateTime.utc(2026, 11, 30))` false.
  - `'February 2027 → the week of 1 March 2027'` — rows 22–28 land on week rows 0–6 shifted by their offset (22 Feb is a Monday): row 22 on `week.dotCentre(0)`; `solo(DateTime.utc(2027, 3, 1))` true.
  - `'the painter paints every e without throwing'` — paint `YearPathPainter` at e 0, 0.3, 0.6, 1 into a `PictureRecorder` canvas.
- [ ] **Step 2: Run** `flutter test test/zoom_paths_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** `zoom_paths.dart` from the formulas above.
- [ ] **Step 4: Run** the file and `flutter analyze` — Expected: PASS, clean.
- [ ] **Step 5: Commit** `Zoom, task 6: the two paths — every column and row at t, the year drawn by a painter on its way to the month`.

### Task 7: The stage: the controller, the views, the paths played by the selector, the letters, the arrows and Aujourd'hui

**Files:**
- Create: `flutter_app/lib/widgets/zoom_stage.dart`
- Test: `flutter_app/test/zoom_stage_test.dart`

**Interfaces:**
- Consumes: Tasks 1, 4, 5, 6.
- Produces:
  - `enum ZoomCause { pinch, selector, letter, swipe, arrows, today }`; `class ZoomChange { final ZoomPeriod from, to; final ZoomCause cause; }`
  - `class ZoomController extends ChangeNotifier { ZoomController(ZoomPeriod initial, {required String pageId, required DateTime Function() now}); ZoomPeriod get period; ValueListenable<double> get wideness; bool get busy; bool get tapsBlocked; void zoomTo(ZoomLevel level, {ZoomCause cause = ZoomCause.selector, int? month}); void shift(int dir); void goTo(ZoomPeriod to); void Function(ZoomChange change)? onChanged; VoidCallback? onHalf; int get arrowDirection; }`
    - `period` is the acquired one: it changes, and `onChanged` fires once, at the touch of the selector, a letter, an arrow or Aujourd'hui, and at a release that finishes a pinch or a swipe.
    - `wideness` is 0 at the year, 1 at the month and the week, and follows the path's `t` between the year and the month (the shell's width reads it).
    - `zoomTo` from the year opens `month` (a letter), else the last month opened in that year since the app started (a static map per `pageId`, memory only), else today's month number in that year; from the month to the week: `defaultWeek`; from the week to the month: the week's `month`; two levels pass through the month. Nothing while `busy` or at the same level.
    - `shift(±1)` (the period row's arrows and its own swipe, cause `arrows`) and `goTo` (cause `today`) change the page at once, the stage sliding it with the existing `SlideSwitcher` (`arrowDirection` = the last page change's sign).
    - Without a stage attached, `zoomTo` acquires at once (no path).
  - `class ZoomStage extends StatefulWidget { const ZoomStage({super.key, required ZoomController controller, required Widget Function(BuildContext context, int year, bool live) yearView, required DayReader read, required void Function(DateTime day, Offset global) onDay, required TextStyle Function(double size) labelStyle, CellChange? pop, bool Function(DateTime day)? outlined, Color? outlineColor}); }` and `class ZoomStageState` with `@visibleForTesting double? get debugPath` (the path's `t` while a path is on screen, else null).
- The stage paints, inside `ClipRect`: idle → `SlideSwitcher(direction: controller.arrowDirection, child: KeyedSubtree(key: ValueKey(period), child: page))` where a year page is `Center(yearView(context, year, true))`, a month `MonthList`, a week `WeekList`; a year ↔ month path → `CustomPaint(key: Key('zoom.path.year'), painter: YearPathPainter(...))` under `MonthList(parts, dots)` ; a month ↔ week path → `Stack(key: Key('zoom.path.month'))` of `MonthList(rowMotion)` under `WeekList(parts, dots, solo)`. One `AnimationController` per path; `animateTo` with the spec's durations and curves (Task 1). Under reduced motion no path is drawn: the new view shows at once.
- The selector, a letter, two levels: target lit from the start (highlight frames as at the finger); taps ignored while `busy`.

- [ ] **Step 1: Write the failing tests** (a `ZoomStage` in a 360×640 box with a fake `yearView` that draws a `TrackerGrid` for the year, a map reader, today 24 Nov 2026, `onChanged` recorded):
  - `'the selector plays the path to the month in 440 ms and acquires at the touch'` — `zoomTo(month)` → `period == ZoomPeriod.month(2026, 11)` and one `ZoomChange(cause: selector)` before any pump; after 220 ms `debugPath` is strictly between 0 and 1 and `Key('zoom.path.year')` shows; after 440 ms + 1 frame a `MonthList` shows, no path.
  - `'year to week: two steps of 320 ms through the month, one change'` — `zoomTo(week)` → after 320 ms + 1 frame the month → week path shows; after 640 ms + 1 frame `WeekList` of 23 Nov; `onChanged` called once with `to == ZoomPeriod.week(23 Nov)`.
  - `'a letter opens its month; the selector reopens the last month opened in that year'` — `zoomTo(month, cause: letter, month: 2)` → February 2026, cause letter; back to the year; `zoomTo(month)` → February 2026; in a new controller for another page → November.
  - `'the year opened from 2024 opens November 2024'` — controller at `ZoomPeriod.year(2024)`, `zoomTo(month)` → `ZoomPeriod.month(2024, 11)`.
  - `'the shell widens with the path'` — `wideness` 0 at the year; ≈ `debugPath` mid-path; 1 at the month and the week.
  - `'reduced motion: the new view at once, no path'` — `MediaQuery(disableAnimations: true)`; `zoomTo(month)` then one pump → `MonthList`, `debugPath == null`.
  - `'arrows and Aujourd\'hui turn the page at once'` — at November 2026 month, `shift(1)` → `ZoomPeriod.month(2026, 12)`, cause arrows, `arrowDirection == 1`; `goTo(ZoomPeriod.month(2025, 3))` → cause today, `arrowDirection == -1`.
  - `'data changing mid-path'` (Review Focus) — start `zoomTo(month)`, after 200 ms rebuild the stage with a reader where 12 Nov is coloured, pump to the end → no exception, row 12's dot coloured.
- [ ] **Step 2: Run** `flutter test test/zoom_stage_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement** `zoom_stage.dart` (paths and pages; the gestures come in Task 8: give the stage its `Listener` now, empty).
- [ ] **Step 4: Run** the file and `flutter analyze` — Expected: PASS, clean.
- [ ] **Step 5: Commit** `Zoom, task 7: the stage — the views, the path played by the selector and the letters, the pages turned by the arrows and Aujourd'hui, the shell's width along the path`.

### Task 8: The fingers on the stage: pinch, page swipe, and taps that never colour by mistake

**Files:**
- Modify: `flutter_app/lib/widgets/zoom_stage.dart`
- Test: `flutter_app/test/zoom_stage_test.dart`

**Interfaces:**
- Consumes: Task 7.
- Produces: the stage's raw `Listener(behavior: HitTestBehavior.opaque)`; the hint pill `Key('zoom.hint')` at the stage's top centre (shell fill, `screenBorder` border, pixel 9.5 `text`; « on »: `accent` fill, `AppColors.backdrop` text); `controller.tapsBlocked` true from the moment a sequence becomes a pinch or a swipe, or a second finger lands, until the next sequence's first finger, and always while `busy`.
- Rules (spec, « Au doigt » and « Glisser d'un mois ou d'une semaine à l'autre », CONFIRMATION points 1 and 3):
  - One finger: pending until it moves 9 px; then a swipe when `|dx| > |dy| × 1.2`, else nothing for the rest of the sequence (no scroll, no zoom). In all three views.
  - Swipe: the page follows the finger, the neighbour page (`period.shifted(dir)`) beside it; release → `pageTurns` (velocity over the last 100 ms) → acquire, cause `swipe`, settle in `AppMotion.pageSettle(remaining)` `easeOutCubic`; else back in `AppMotion.pageBack`. No limit.
  - A second finger: drops a swipe back at once and starts a pinch; `d0 = max(24, spread)`, the target picked once at the fingers' midpoint (year: the month column under it, clamped 1–12; month: the Monday of the row's day; week: none). Only the spread counts. A third finger changes nothing; a finger left after a pinch does nothing until all are up.
  - Pinch: `pinchDirection` out of the dead zone starts the path toward the target (`into`) or the wider level (`back`); at the ends (spreading in the week, pinching in the year) no path, the hint says `zoom.closest` or `zoom.wholeYear` and stays `AppMotion.hintLinger` after the release. Progress `q = pinchProgress(s)` sets `t` (`q` toward the closer level, `1 − q` toward the wider). Hint: `zoom.hint.into` / `intoRelease` with the month's name (`monthName`, lower case in fr) or `weekOfLabel` in `zoom.hint.weekOf`; `backYear(Release)` / `backMonth(Release)`; « on » once `q ≥ 0.5`. Crossing `q = 0.5` either way calls `onHalf`. Going back past the start and the dead zone the other way ends this path (nothing acquired) and starts the other one when it exists (month: from toward the week to toward the year).
  - Release: `q ≥ 0.5` → acquire (cause `pinch`) then finish from where it is in `AppMotion.zoomRelease(remaining)`; else back in the same timing; the hint goes. A cancelled pointer (`onPointerCancel`) goes back, acquires nothing.

- [ ] **Step 1: Write the failing tests** (pinch helpers: two `tester.startGesture` at the midpoint ± 20 px, `moveBy` each finger outward or inward):
  - `'spreading on November opens it: the hint says how far, past half it says let go'` — spread 40 → 48: hint `Écartez encore : novembre`, `debugPath ≈ 0.207`; → 64: hint `Lâchez : novembre`, path ≈ 0.654, `onHalf` called once; release → `period == month(2026, 11)` at once, cause pinch, after `zoomRelease(0.346)` + 1 frame `MonthList`.
  - `'not far enough, it comes back; the period never changed'` — spread to 48, release → no change, after 120 + 280 × 0.207 ms + 1 frame the year, `debugPath == null`.
  - `'inside the dead zone nothing moves'` — spread 40 → 41: no hint, no path.
  - `'pinching on the year: « C\'est déjà toute l\'année », for a while after the release'` — pinch 40 → 30: hint text; release; after 1200 ms still there; after 1400 ms gone; nothing acquired, no `onHalf`.
  - `'in the month, the fingers change their mind: toward the week, then toward the year'` — start at November month; spread 40 → 52 (path toward the week, target the week of the midpoint row); then to 32: the path is the month → year one (`Key('zoom.path.year')`), hint `Rapprochez encore : l\'année`.
  - `'a swipe turns the page with the next one under the finger'` — month November: drag −150 px slowly → mid-drag two `MonthList`s visible (November and December); release → `period == month(2026, 12)`, cause swipe; a −60 px slow drag comes back; a −40 px flick at 0.5 px/ms turns; a vertical drag does nothing. Year view: a −150 px drag turns to 2027.
  - `'a second finger turns a swipe into a pinch; a third changes nothing'` (Review Focus) — one finger drags −30 px, a second lands: the neighbour page is gone, the current page back at 0; pinch proceeds; a third finger landing and moving changes neither `debugPath` nor the hint.
  - `'no day is coloured by a gesture, nor while a path plays'` (Review Focus) — `onDay` counter: two fingers down and up inside the dead zone over two dots → 0; a 12 px horizontal swipe released over a dot → 0; a tap during the release animation → 0; a plain tap afterwards → 1.
  - `'a cancelled pointer acquires nothing'` (Review Focus) — pinch past half, cancel one pointer (`TestGesture.cancel`) → the path goes back, no `onChanged`; same for a swipe past 30 %.
  - `'reduced motion: past half at the release, the new view at once'` — `disableAnimations`; spread to 64: hint shown, no path drawn; release → `MonthList` on the next frame.
- [ ] **Step 2: Run** `flutter test test/zoom_stage_test.dart` — Expected: the new tests FAIL.
- [ ] **Step 3: Implement** the gestures in the stage.
- [ ] **Step 4: Run** the file, then `flutter test` — Expected: PASS, suite green.
- [ ] **Step 5: Commit** `Zoom, task 8: the fingers — the pinch on its fixed path with its hint and the half felt, the page under the finger, no colour from a gesture`.

### Task 9: The tracker screen: the stage in the shell, the period and the selector in the bar

**Files:**
- Modify: `flutter_app/lib/screens/tracker_screen.dart`
- Test: `flutter_app/test/tracker_screen_test.dart`

**Interfaces:**
- Consumes: everything above. `widget.now` is today for the stage and the selector.
- Changes:
  - `late final ZoomController _zoom = ZoomController(ZoomPeriod.year(widget.initialYear), pageId: widget.pageId, now: widget.now)`; `_year` follows `_zoom.period.year`. `_changeYear` goes; its callers use `_zoom.shift`.
  - `_onZoom(ZoomChange c)`: sound (depth deeper → `panelOpen`, wider → `panelClose`, same level → `stepNext`/`stepPrev` by `pageDirection`); usage (`pinch` → `zoom.pinch`, `selector` → `zoom.selector`, `letter` → `zoom.letter`, `swipe` → `page.swipe`, `arrows` → `page.arrows`) plus `view.zoomed` whenever `to.level != year`; when `to.year != _year`: `setState`, `CellsProvider.setYear`, `SyncService.ensureYear`, `widget.onYearChanged` (« l'année suit »); leaving the year clears `_highlight` (« Voir ces jours » belongs to the year). `_zoom.onHalf` → `AudioService.feel(Haptic.light)`.
  - `_onDay(DateTime day, Offset at)` — one handler for the grid, the month rows and the week rows: returns at once when `_zoom.tapsBlocked`; else today's rule with the day's own year (`getCell(m, d, year:)`, `setCell(…, year:)`, `CellEditorDialog.show(year: day.year)`).
  - `_gridArea` builds `ZoomStage` (yearView = today's `TrackerGrid`, its getters reading `cellsFor(_page.id, year)`; `live` gets anchors, chrome, pop, onBox, dayLook, outlined; `onMonthTap: (m) => _zoom.zoomTo(ZoomLevel.month, cause: ZoomCause.letter, month: m)`; `monthTapLabel` from `zoom.openMonth` and `monthName`). The reader gives the legend label with `legendOfColor`.
  - Bar: the year row becomes the period row (`Key('zoom.period')`): unfolded, `SwipeNav` with the period's label centred on up to two lines (`Flexible`); folded, the label turned on its side without arrows. Under it the selector (`Key('zoom.level.year|month|week')`): three stacked buttons, `ANNÉE / MOIS / SEMAINE` unfolded, `A / M / S` folded; the active one `tabActive` with a 2 px `tabActiveBorder`, the others `tab` with a 1 px `tabBorder`; `Semantics(button, selected)` inside a `Semantics(label: zoom.levels)` group. The legend list keeps `Expanded` and gives up the height.
  - Aujourd'hui: `todayPeriod(level, now)`; if it differs, `_zoom.goTo`, then `ensureYear(today.year)`, then the editor on today.
  - Width: portrait `maxW = lerp(yearMaxW, constraints.maxWidth, wideness)`; landscape `shellW = lerp(yearShellW, availableW − 240, wideness)` where `availableW` is the safe area's width; both read in a builder on `_zoom.wideness` (no `AnimatedContainer` on these widths any more). Folding the bar in the month or the week keeps the shell's width (the grid takes the room).
  - Tips: `_dotRect` already returns null once the year grid is unmounted — check it with a test.
  - The neighbour year (CONFIRMATION point 5): since chantier 10 the phone's full copy holds every year, so a page of another year reads it at once; before the first copy, `SyncService.ensureYear` (called when the year follows) fills it in, the page arriving empty then filling. No other preload.
- [ ] **Step 1: Write the failing tests** (harness `now: () => DateTime(2026, 11, 24)`, phone portrait 390×844 unless said):
  - `'a tracker opens on the year: its period and the year level marked'` — `find.text('2026')` in `Key('zoom.period')`; `Key('zoom.level.year')` selected.
  - `'MOIS opens this month, with its sound and its usages'` — tap `MOIS` → after settle a `MonthList` shows, period `NOVEMBRE 2026`, `panelOpen` played, journal has `zoom.selector` and `view.zoomed`.
  - `'a month letter opens its month'` — tap `Key('grid.month.2')` → `FÉVRIER 2026`, `zoom.letter` noted.
  - `'the arrows turn the months, and the year follows into January'` — at the month, `SwipeNav.onNext` twice → `JANVIER 2027`; `onYearChanged` got 2027; `cells.currentYear == 2027`; `stepNext` played twice; `page.arrows` noted.
  - `'a row coloured with the brush, the editor on a row without'` — month view, pick `Sport` as brush, tap row 12 → `cells.getCell(11, 12)` coloured, `fill.brush` noted; brush off, tap row 13 → `CellEditorDialog` for 13 Nov 2026.
  - `'the week of 28 December: the 1st of January is 2027\'s'` (Review Focus) — go to that week (selector week then arrows), brush, tap row 4 → `cellsFor('p0', 2027)!.get(1, 1)` coloured, 2026 unchanged.
  - `'Aujourd\'hui from March 2025 goes to November 2026 and opens today'` — `CellEditorDialog` for 24 Nov 2026; period `NOVEMBRE 2026`.
  - `'the shell takes the whole width in the month, the year\'s width at the year'` — shell rect width at the year < 390 − 8 − 1; at the month == 390 − 8 within 1 px; folding the bar there keeps it.
  - `'landscape: the month spreads over what the left panel leaves'` — 1180×820 tablet landscape, month → shell width ≈ 1180 − 240 − paddings.
  - `'folded, the selector is A · M · S and still works'` — fold, tap `M` → month.
  - `'leaving the year ends « Voir ces jours » and the tips\' dot targets'` — highlight set, zoom to month → no highlight banner; `_dotRect` null (via the `otherDay` tip having no target).
  - `'the smallest phone at text 1.3: year, month and week, bar unfolded and folded, nothing overflows'` — 320×568, `textScaleFactorTestValue = 1.3`, each level both bar states → `tester.takeException()` null.
  - Existing tests calling `SwipeNav.onNext` on the year keep passing (2027 shown).
- [ ] **Step 2: Run** `flutter test test/tracker_screen_test.dart` — Expected: the new tests FAIL.
- [ ] **Step 3: Implement** the changes above.
- [ ] **Step 4: Run** the file, then `flutter test` and `flutter analyze` — Expected: PASS, clean.
- [ ] **Step 5: Look.** Temporary test rendering the tracker screen (phone portrait 390×844 and 320×568, tablet landscape 1180×820; Default and Midnight) at the year, the month, the week, mid-path year → month (`t` 0.3, 0.6) and month → week (0.5), bar unfolded and folded: check the period on two lines, the stacked selector, the legend giving way, the path's columns parting and landing, the hint pill. Fix what looks wrong (ledger), delete the test and PNGs.
- [ ] **Step 6: Commit** `Zoom, task 9: the tracker screen — the stage in the shell, the period and the selector in the bar, the year that follows, the day's own year, the shell's width`.

### Task 10: The bar folded and unfolded with a swipe; the edge's way back leaves the folded bar alone

**Files:**
- Modify: `flutter_app/lib/screens/tracker_screen.dart`, `flutter_app/lib/widgets/back_swipe.dart`, `flutter_app/lib/main.dart` (the tracker's `BackSwipe`)
- Test: `flutter_app/test/tracker_screen_test.dart`, `flutter_app/test/back_swipe_test.dart` (create if absent)

**Interfaces:**
- Produces:
  - `AnimationController _fold` (1 unfolded, 0 folded) replaces `_showLegendLabels` (now `_fold.value >= 0.5`); the bar's width `lerp(collapsedW, expandedW, fold)`; the chevron animates `_fold` over `AppMotion.base` and notes `sidebar.chevron`.
  - Content that goes (legend, Éditer, Aujourd'hui, stats) fades `1 − smoothstep(0, 0.45, distance from its own end)` and swaps layout at the half; the chevron, the period row and the selector swap at the half without fading.
  - The bar sits in a `GestureDetector(onHorizontalDragStart/Update/End)` under `MediaQuery(gestureSettings: DeviceGestureSettings(touchSlop: 9))` (decides like the grid: beyond 9 px, the axis that gets there first — the legend's vertical scroll keeps vertical starts). A drag starting inside `Key('zoom.period')` is ignored (the row's own swipe changes the period). The width follows the finger (`fold −= dx / (expandedW − collapsedW)`); the release finishes with `foldCommits` in `AppMotion.pageSettle(remaining)` `easeOutCubic` (sound `panelClose`/`panelOpen`, usage `sidebar.swipe`) or goes back in `AppMotion.pageBack` (no sound).
  - `static final TrackerScreen.foldedBar = ValueNotifier<Rect?>(null)` — the folded bar's global rect, set after layout while folded, null when unfolded or when the screen goes.
  - `BackSwipe({…, bool Function(Offset global)? excludes})` — a pointer landing where `excludes` is true never goes back; `main.dart` passes `(p) => TrackerScreen.foldedBar.value?.contains(p) ?? false` to the tracker's `BackSwipe`.
- [ ] **Step 1: Write the failing tests:**
  - `'a swipe left on the bar folds it, right unfolds it, each with its sound and usage'` — drag from the legend area −60 px → after settle folded (`Icons.chevron_right` shown, `A` visible), `panelClose`, `sidebar.swipe`; drag +60 px from the folded bar → unfolded, `panelOpen`.
  - `'the bar follows the finger, and a short slow drag goes back'` — mid-drag −20 px: bar width strictly between 32 and 90; release slowly at −20 → back to 90, no sound.
  - `'a drag on the period row changes the period, never folds'` — drag −60 px on `Key('zoom.period')` → year 2027, bar still unfolded.
  - `'a vertical drag on a long legend scrolls it; a tap on a legend still picks the brush'` — 20 legends: drag up 80 px → the list scrolled, bar unfolded; tap the first legend → brush selected.
  - `'the chevron notes its usage'` — tap the chevron → `sidebar.chevron`.
  - back_swipe_test `'a pointer landing where excludes says no never goes back'` — `excludes: (p) => p.dx < 40`: down at (20, 300), move +80 → `onBack` not called; `excludes` absent → called.
  - tracker_screen_test `'folded, the bar unfolds from its inner edge and the way back ignores it'` — wrap the harness in `BackSwipe(excludes: …foldedBar…)`; fold; down at the bar's left + 6 px (within 24 px of the screen edge), drag +80 → unfolded, `onBack` not called; down at x = 4 (the outer margin) → `onBack` called.
- [ ] **Step 2: Run** both files — Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** both files, `flutter test`, `flutter analyze` — Expected: PASS, clean.
- [ ] **Step 5: Commit** `Zoom, task 10: the bar folded and unfolded by a swipe on it, the edge's way back leaving the folded bar alone`.

### Task 11: The record of what was built

**Files:**
- Modify: `flutter_app/CHANGELOG.md` (Unreleased), `docs/FABLE.md` (row 7 built, the device checks: the pinch's feel on the slowest Android, the bar's unfold under Android gesture navigation, the letters' 20–25 px targets on the smallest phone), `docs/superpowers/specs/2026-11-25-tracker-zoom-design.md` (a « Construit » note: what was built, the rulings that changed something), `docs/REGISTRE.md` (the tips' record line: since chantier 7, eight more gesture names; neither the level nor the bar's state kept).

- [ ] **Step 1:** Write the four entries (French in the docs, English in the CHANGELOG as its other entries).
- [ ] **Step 2: Run** `cd flutter_app && flutter analyze && flutter test` — Expected: clean, green.
- [ ] **Step 3: Commit** `Zoom, task 11: changelog, FABLE row 7, the spec's built note, the register's tips record`.

---

## Après la relecture des choix

Relecture des choix par un sous-agent Opus, le 2026-12-08. Ces points priment sur le texte des tâches.

1. **T9, tickers** : `_TrackerScreenState` passe à `TickerProviderStateMixin` ; `_zoom` et `_fold` libérés dans `dispose` (`_reveal` prend déjà le seul ticker).
2. **`_fold` passe en T9** (T10 garde le glissement et `BackSwipe`). Toute largeur lit `lerp(_sidebarCollapsed, expandedW, _fold.value)` : la barre, le `maxW` portrait, la coque paysage ; le booléen ne sert qu'à la mise en page du contenu. La coque est le `child` d'un seul `AnimatedBuilder(Listenable.merge([_fold, _zoom.wideness]))`.
3. **Paysage (T9)** : un `LayoutBuilder` dans `_buildLandscapeLayout`, sous la `SafeArea`. Le panneau de gauche garde l'x que l'année lui donne (calculé barre dépliée) ; la coque ne grandit que vers la droite, jusqu'à 4 px du bord. Test à 900×600 : bord gauche identique à l'année et au mois, bord droit à 896. (Sinon la bannière se recharge à chaque zoom et le 320×50 est rogné.)
4. **« Voir ces jours » n'est plus effacé en quittant l'année** : seul son × le ferme. `dayLook` passe au peintre, à `MonthList` et à `WeekList` (point estompé de `TrackerGrid.fade` vers `backdrop`) ; le test T9 est réécrit dans ce sens.
5. **Rien ne saute à t = 0** : `TrackerGrid` reçoit un `DateTime? today` que la scène remplit avec `now()` ; le peintre reçoit `chrome` (lettres, numéros, anneau) et `dayLook` ; `_openToday` et `_todayDot` lisent `widget.now()`. Nouveau test T7 : le peintre tenu à t = 0 et l'année fixe, rendus par `toImage`, égaux à 2 près par canal.
6. **La cible ne s'éclaire qu'à l'aller** : `highlight = (1 − smoothstep(0, 0.4, e)) × lit` ; `lit` vaut 1 vers le niveau proche, `e / e_lâcher` pendant le retour d'un pincement lâché avant la moitié, 0 sur un chemin vers le niveau large.
7. **Les numéros sur le chemin** : le `ColumnFrame` de la colonne 0 reçoit `textScale = 1 + (0.82 × L.fontSize / (labelSize × K) − 1) × p`. `numberX`, `letterX`, `dotX` et `dotY0` sont des centres.
8. **Le pop** : `lastChange` filtré par page seulement (plus par `_year`), pour le 1ᵉʳ janvier 2027 colorié dans la semaine du 28 décembre.
9. **Les doigts (T8)** : (a) un doigt qui dépasse 9 px, dans n'importe quel sens, bloque les touchers de la séquence ; (b) « de côté » = `|dx| > |dy|`, sans le facteur 1,2 ; (c) `onMonthTap` passe par la même garde `tapsBlocked` ; (d) `busy` couvre aussi un pincement ou un glissement au doigt et leur fin : `zoomTo`, `shift` et `goTo` ne font rien, et une séquence commencée pendant `busy` est ignorée entière.
10. **Le `SlideSwitcher` au repos n'anime que `arrows` et `today`.** Pour toute autre cause, la scène le remonte sous `KeyedSubtree(key: ValueKey(_jumps))`, `_jumps` incrémenté à chaque fois.
11. **La semaine garde son mois d'origine** : `ZoomPeriod.week(day, {int? year, int? month})`. Ouverte par le sélecteur, le pincement, les deux niveaux ou Aujourd'hui, elle porte le mois d'où elle vient ; par flèches ou glissement, celui de son jeudi. L'égalité porte sur le niveau et le lundi. Test : depuis janvier 2027, SEMAINE puis MOIS revient à janvier 2027.
12. **La période dans la barre** : jusqu'à trois lignes explicites (début / fin / année), chacune dans un `FittedBox(scaleDown)`, jamais d'ellipse. Pliée, la même forme courte à la verticale, bornée en hauteur.
13. **Pliage (T10)** : `dragStartBehavior: DragStartBehavior.down`, le point de pose testé contre le rect de `Key('zoom.period')` ; `foldedBar` devient `static bool Function(Offset)? foldedBarHit`, calculé au toucher depuis la `RenderBox` de la barre et `_fold.value < 0.5`, effacé par son seul propriétaire ; `TipId.backEdge` rend null tant que la barre n'est pas dépliée.
14. **Coût par image** : pendant un chemin, les listes estompent par l'alpha des couleurs plutôt que par des `Opacity` fractionnaires, et les tests lisent cet alpha. Le peintre met ses `TextPainter` en page une fois par taille.
15. **Tests corrigés** : (a) T1 : 20 clés `zoom.*`, `hasLength(20 + 12 + 7 + 7)` ; (b) T5 : février 2027 : `month.sunday.21` présent, `.28` absent ; (c) T6 : vérifier `left(12) − right(11) == 0.6 × width` et un alpha de 0 ; (d) T6 : semaine du 22 févr. 2027 (ligne 22 sur `dotCentre(0)`, ligne 28 sur `dotCentre(6)`, aucun `solo`) et mars 2027 vers la semaine du 29 mars (`solo` du 1ᵉʳ avril) ; (e) T9 : `tabletPortrait` par défaut ; largeur testée en 600×900 (année ≈ 521 < 591, mois 592) ; le test 320×568 à 1,3 charge Silkscreen et DotGothic16 par `FontLoader` ; (f) T8 : l'étiquette part sans fondu à `hintLinger` ; (g) T3 : les attentes de `grid_geometry_test` prennent `year:` ; (h) « jour passé » = jusqu'à aujourd'hui inclus.
16. **Review Focus en plus** : la fermeture depuis le mois passe par le fondu (test : `anchors.gridGeometry == null`) ; le sélecteur ou une flèche touchés pendant un geste ; les deux bascules vue fixe ↔ chemin ; la bannière en paysage ; Réduire les animations : page et barre suivent le doigt, la fin et le retour durent zéro par `AppMotion.of`, avec un test en T8 et en T10.
17. **Découpage** : 7a `ZoomController` seul (tests unitaires), 7b la scène ; 8a un doigt et `tapsBlocked`, 8b le pincement et l'étiquette ; 9a la scène dans l'écran (`_onDay`, l'année qui suit, Aujourd'hui, `today`, `dayLook`, le pop), 9b la barre (période, sélecteur, largeurs, `_fold`). Les tâches gardent leur numéro pour les scripts ; chaque moitié a son commit.

Choix confirmés : `ZoomController` + `ZoomStage` ; le peintre seulement sur le chemin année ↔ mois ; un `Transform` par ligne ; le `Listener` brut + `tapsBlocked` dans un seul `_onDay` ; les cases par année et l'éditeur qui passe le 31 décembre ; le `SlideSwitcher` court pour les flèches et Aujourd'hui ; « PAS ENCORE NOTÉ » ; les deux années dans l'étiquette ; les numéros centrés ; la borne d'échelle du texte ; la map statique par page ; `foldCommits` ; `accentSoft` 0,16 et `weekend` 0,07 ; la pastille effacée à mi-chemin ; les années voisines tirées de la copie complète ; `d0 = max(24, écart)` ; `touchSlop` 9 pour la barre.
