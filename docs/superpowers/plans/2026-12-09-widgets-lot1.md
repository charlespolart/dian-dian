# Widgets, lot 1 (chantier 12) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Five read-only home-screen widgets — 1 Aujourd'hui, 2 Mes trackers, 3 Le mois, 4 L'année (iPhone and Android) and 6 Écran verrouillé (iPhone) — fed by a summary the app writes, opening the app at the right place when tapped.

**Architecture:** Dart builds a JSON summary (open trackers, their days from Dec 25 of last year to Dec 31, the theme's colours, every word in the app's language) and writes it through `home_widget` into the App Group (iOS) or its preferences (Android), then asks the widgets to redraw. The natives only read it: they compute « today » themselves from the local calendar, so midnight moves the widgets without the app. Taps carry a `mydiandian://widget/…` link that a small channel of our own (not `home_widget`'s, which ignores UIScene) hands to the shell, which opens it like a reminder.

**Tech Stack:** Flutter 3.47.5 (provider), `home_widget` ^0.9.1 (data + refresh + installed widgets only); iOS: WidgetKit + SwiftUI + AppIntents in a new extension (iOS 17.0), XCTest in `RunnerTests`; Android: `AppWidgetProvider` + `RemoteViews` showing one bitmap drawn with `Canvas` (classic widgets, no Glance: Glance cannot use the app's fonts, and a bitmap is identical on every API level), JUnit + Robolectric.

**Spec:** `docs/superpowers/specs/2026-12-09-widgets-design.md` (all of it; its « Relecture du 2026-12-09 » settles the tap, StandBy, the estimate and the Android backup). Look: https://claude.ai/artifact/VdYChGARsQ6MSNZCBFyPXs (widgets 1, 2, 3, 4, 6 — sizes, dots, texts).

## Global Constraints

- Summary key `dd_widget_summary` (a JSON string); absent = no session (« Ouvrez Dian Dian »). App Group `group.app.mydiandian`. Extension bundle id `app.mydiandian.widgets`, deployment target 17.0; the app stays 15.0.
- JSON v1: `{"v":1,"theme":{"shell","border","text","accent","dotEmpty","dotBorder"} (all "#RRGGBB"),"words":{…},"trackers":[{"id","name","cycle":bool,"daily":bool,"colors":[{"c":"#RRGGBB","l":label|"","id":legendId|null}],"from":"YYYY-MM-DD","days":[int]}]}` — trackers open (not locked), in list order (`position`); `from` = Dec 25 of the previous year; `days[i]` = index in `colors` of the day `from + i` calendar days, or -1; length 7 + days of the year. `cycle` = `template == 'cycle'`; `daily` = cadence is not `occasional` (null counts daily). A day's label and legend id are those of the tracker's legend of the same colour (case-insensitive), else "" and null (lot 2 colours by legend id).
- Words (key → French; en/zh written per language, never word for word; zh never 您; fr U+00A0 before « : »): `w` 7 short weekdays Mon→Sun (`date.weekdayShort.N`), `W` 7 long (`date.weekday.N`), `wl` 7 letters (`date.weekdayLetter.N`), `m` 12 short months, `M` 12 long, `ml` 12 letters (`TrackerGrid.monthLetters`), `dShort` « {w} {d} », `dMedium` « {w} {d} {m} », `dLong` « {W} {d} {M} » (en « {w} {d} », « {w}, {m} {d} », « {W}, {M} {d} »; zh « {d}日 {w} », « {m}{d}日 {w} », « {M}{d}日 {W} »), `toColour` « À colorier », `allDone` « Tout est colorié », `nothing` « Rien à colorier aujourd'hui », `leftOne` « 1 tracker à colorier », `leftMany` « {n} trackers à colorier », `noTracker` « Créez un tracker dans Dian Dian », `brand` « DIAN DIAN », `a11yDay` « {name}, {date} : {label} », `a11yEmpty` « {name}, {date} : pas encore colorié », `a11yMonthOne`/`a11yMonthMany` « {name}, {month} : 1 jour colorié » / « … : {n} jours coloriés » (`One` for n ≤ 1), `a11yYearOne`/`a11yYearMany` likewise with {year}, `a11yLockOne`/`a11yLockMany` « {done} tracker sur {total} colorié aujourd'hui » / « {done} trackers sur {total} coloriés aujourd'hui ». Translation keys `widget.<word>` in `language_provider.dart`.
- Native-only strings (system language, 4 localisations): gallery names « Aujourd'hui », « Mes trackers », « Le mois », « L'année », « Écran verrouillé » with one-line descriptions; « Ouvrez Dian Dian »; the picker's « Tracker ».
- Kinds: iOS `DianDianToday`, `DianDianTrackers`, `DianDianMonth`, `DianDianYear`, `DianDianLock`; Android `app.mydiandian.widgets.TodayWidget`, `.TrackersWidget`, `.MonthWidget`, `.YearWidget`. Event names: `widget.opened.<today|trackers|month|year|lock>`, `widget.installed.<same>`.
- Links: `mydiandian://widget/<today|month|year|list>?w=<kind>[&t=<trackerId>]`. Channel `app.mydiandian/widget_links`: Dart → native `takeLaunch` (String? once); native → Dart `opened` (String).
- Look (mock-ups, iPhone points): padding 14; names Silkscreen bold 11 (10 in the month widget), other text DotGothic16; big dot 56; week dots 12; row dots 14 at 22-pt rows; month dots 14; year dots 7 with 3-pt gaps; today's ring = a 2-pt gap of `shell` then 1.5 pt of `accent`; empty day = `dotEmpty` with a 1-pt `dotBorder`; « À colorier » = a 1.5-pt dashed `accent` circle; a coming day = `dotEmpty` at 55 %; a day of a `daily: false` tracker without a dot today = plain empty, never dashed.
- Never touch the VIP flag; never `dart format`; Premium in tests only via `PremiumProvider.applyServerPremium(true)`; the iPad Air simulator 34573774-… is never used; tests on iOS use the iPhone 18 Pro simulator `1470734C-1192-4FA0-BCB2-900CA62C39C0`; check `df -h ~` before the Robolectric download.

## Review Focus

1. A day index computed in seconds breaks across DST: « today » on 2026-03-29 or 2026-10-25 (Europe/Paris) must read its own day, not its neighbour — Swift test `testIndexAcrossDst`, Kotlin test `indexAcrossDst` (calendar arithmetic only).
2. Midnight on Dec 31 with the app closed: on Jan 1 the week (Mon Dec 28 → Sun Jan 3) still shows Dec 28–31, the year and month widgets show the new year empty — `testNewYearWeek` / `newYearWeek`.
3. A widget's tracker deleted, locked, of another account, or a Cycle default: falls back to the first open non-Cycle tracker; only Cycle trackers left → « Créez un tracker » state, never a Cycle unchosen — `testFallback` / `fallback`.
4. Logout with widgets on screen: the summary is removed and the widgets redrawn to « Ouvrez Dian Dian » — Dart `'session end removes the summary and refreshes'`, Swift/Kotlin `testNoSummary` / `noSummary`.
5. Theme or language changed in the app with widgets on screen: rewritten within the debounce — Dart `'a theme change and a language change rewrite it'`.
6. Widget 3 or 4 tapped while its tracker is already on screen (or restored at launch on another year): the Month view of this month / the Year view of this year — tracker_screen test `'a widget tap moves the open tracker to its period'` (A1).
7. The first write at session start and after an account switch, with no later change and before the landing's windows are answered — Dart `'a session started with its full copy writes once'` (A2).
8. Android: the widget is drawn as soon as the picker closes, and redrawn after a reconfiguration (A3).
9. Android: reopening the app from Recents after a widget tap does not replay the tap — Kotlin `LinksTest.launchReplay` (A8).
10. The device-check block: a tap with the app killed, on iPhone and Android (Task 8).

## Amendments (choices review, 2026-12-09) — they prevail over the tasks below

A1 (Task 3). A tap must move a tracker already on screen: `TrackerScreen` gets `final int openPeriodTap` and `final ZoomPeriod? openPeriod` (main.dart passes a shell counter `_openPeriodTap` and the target); in `didUpdateWidget`/first build, when the counter changed, `_whenFree()` then `_zoom.goTo(openPeriod)` — month: `ZoomPeriod.month(now.year, now.month)`; year (widget 4, and widget 1/2 when today is coloured): `ZoomPeriod.year(now.year)`. A cold start restoring the last tracker on another year must land on the widget's period too. Test in `tracker_screen_test.dart` (Review Focus 6).
A2 (Task 2). `_widgets.sessionStarted(userId)` is called at the session start beside `_tips.sessionStarted` (main.dart ~1050), not in `_landedReminders`; it writes as soon as the full copy is there (and at once if it already is) and reports the installed widgets. `takeLaunch` stays after the landing. Tests `'a session started with its full copy writes once'`, `'sessionStarted reports installed widgets'`.
A3 (Task 7). `ChooseTrackerActivity` draws the widget (`BaseWidget.update(ctx, mgr, id)`) before `setResult(RESULT_OK)`, also on a reconfiguration; `exported="true"` with an `APPWIDGET_CONFIGURE` intent filter. `widgetFeatures="reconfigurable"` only (no `configuration_optional`: the spec opens the picker at the add).
A4 (Tasks 6–7). Android sizes are not iPhone sizes: the painters lay out in the mock-ups' points and scale uniformly to fit the widget (content centred, the `shell` everywhere), except widget 2, whose bands stretch with the height: fixed fractions of the mock-up's 170 pt — top 14, header 24, four rows of 30, bottom 12 — that `widget_image.xml` reproduces with `layout_weight` for the click rows (`Painter.rowsOf` returns those bands). Options at 0 (first `onUpdate`) fall back to `AppWidgetProviderInfo.minWidth/minHeight`. `PainterTest` also renders at 130×102, 130×220, 276×220 and 276×455 dp.
A5 (Tasks 4–5). The script also: adds `Runner/WidgetLinksPlugin.swift` to Runner; globs `DianDianWidgets/*.swift` and `Localizable.xcstrings` into the extension and shares every Swift file with RunnerTests except `DianDianWidgets.swift` (the `@main` bundle), `Provider.swift` and `TrackerIntent.swift`; puts « Embed Foundation Extensions » before Runner's « Thin Binary »; gives the extension Debug/Release/Profile configurations based on `Flutter/Generated.xcconfig` and an Info.plist with `$(FLUTTER_BUILD_NAME)`/`$(FLUTTER_BUILD_NUMBER)`; adds `fr`, `zh-Hans`, `zh-Hant` to `knownRegions`; sets RunnerTests' deployment target to 17.0. Re-run (idempotent) in Task 5 after creating the files; check that the built `.appex` has the three `.lproj`.
A6 (Task 5). The render test registers the three TTFs in `setUp` (`CTFontManagerRegisterFontsForURL`, from `Bundle.main`'s `Frameworks/App.framework/flutter_assets/assets/fonts/`), draws the `shell` behind the view itself, passes the family as a parameter (views take it instead of reading `widgetFamily` only), and is `@MainActor`. Every configuration has `.contentMarginsDisabled()`. The lock views have `containerBackground(for: .widget)` (`AccessoryWidgetBackground()` for the circle, `Color.clear` for the band).
A7 (Task 7). `flutter_deeplinking_enabled=false` is a `<meta-data>` inside `<activity android:name=".MainActivity">` (FlutterActivity reads its activity's meta-data). A Dart test reads the manifest (as `android_backup_rules_test.dart` does) and `Info.plist` (`FlutterDeepLinkingEnabled` false, scheme `mydiandian`).
A8 (Task 7). `takeLaunch` ignores a launch intent re-delivered from Recents (`FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY`) or after process death (`savedInstanceState != null`), and clears it once taken; the widget intents carry `FLAG_ACTIVITY_CLEAR_TOP | FLAG_ACTIVITY_SINGLE_TOP`. Test `LinksTest.launchReplay`.
A9 (Task 2). `HomeWidget.updateWidget(qualifiedAndroidName: 'app.mydiandian.widgets.TodayWidget')` (and the three others) — `androidName` would throw a PlatformException; `installedKinds` maps the segment after the last dot of `androidClassName` (`.widgets.TodayWidget`). Catch `PlatformException` as well as `MissingPluginException`.
A10 (Task 4). `PrivacyInfo.xcprivacy` in the extension and in Runner, each declaring `NSPrivacyAccessedAPICategoryUserDefaults` with reason `1C8F.1` (Runner's covers home_widget's framework, which ships none).
A11 (Task 6). Every widget test runs under Robolectric (`org.json` is not mocked in plain JUnit); `build.gradle.kts` passes the render dir with `tasks.withType<Test>().configureEach { systemProperty("widgetRenderDir", …) }`; `Fonts.kt` falls back to `Typeface.DEFAULT` when an asset is missing. If Robolectric's graphics cannot run here, the `previewImage` PNGs come from Task 5's iOS renders.
A12 (Task 2). The reported day is kept only when `track` returned true (as `app.open`); the JSON is written only when it differs from the last one written (navigation notifies the providers); a pending write is flushed when the app goes to the background (`onHide`).
A13 (Tasks 1, 4–7). Plurals: `words.zeroIsOne` (fr true, en false, zh true — one text either way) — `One` when n == 1, or n == 0 and `zeroIsOne`.
A14 (Task 3). A tracker without a legend opens the tracker (no today window), not the list; only a missing or locked tracker opens the list.
A15 (Task 7). Time receivers: `TIME_SET`, `TIMEZONE_CHANGED`, `LOCALE_CHANGED` (exempt; `DATE_CHANGED` is not delivered, dropped). Chinese resources in `values-b+zh+Hans` and `values-b+zh+Hant`.
A16 (Task 2). Right after adding `home_widget`: `flutter build apk --debug` and `flutter build ios --simulator --debug`; pin the plugin's dynamic Android versions (Glance, WorkManager) with `constraints { … strictly(…) }` in `build.gradle.kts` at the versions resolved then; check `otool -l` on the built `home_widget.framework` shows AppIntents as `LC_LOAD_WEAK_DYLIB` (else add `-weak_framework AppIntents` for that pod in the Podfile's `post_install`) — the app still launches on iOS 15.
A17 (spec). Measure « which kinds are installed » (iOS cannot count instances): spec « Mesure » amended.

---

### Task 1: The summary and its words (Dart)

**Files:** Create `flutter_app/lib/data/widget_summary.dart`; Modify `flutter_app/lib/providers/language_provider.dart` (keys `widget.*`, four languages); Test `flutter_app/test/widget_summary_test.dart`.

**Interfaces:**
- Produces: `const widgetSummaryKey = 'dd_widget_summary';` `Map<String, dynamic> widgetWords(Language lang);` `Map<String, dynamic> widgetSummary({required List<PageModel> pages, required Iterable<CellModel> Function(String pageId) cellsOf, required List<LegendModel> Function(String pageId) legendsOf, required Set<String> locked, required AppThemeColors theme, required Language lang, required DateTime today})` (`today` a local calendar date; `cellsOf` may return cells of any year — only `from`…Dec 31 are kept). `String hex(Color c)` → `#RRGGBB` uppercase.

- [ ] **Step 1: Write the failing tests** in `widget_summary_test.dart`:
  - `'open trackers only, in list order'` — pages at positions 2, 0, 1 with the middle one locked → ids in position order, the locked one absent.
  - `'days run from Dec 25 of last year to Dec 31, -1 where empty'` — today 2026-12-09, cells on 2025-12-25, 2026-01-01, 2026-12-31 and one on 2025-12-24 (dropped) → `from == '2025-12-25'`, `days.length == 7 + 365`, `days[0]`, `days[7]`, `days.last` ≥ 0, every other -1; for today 2028-03-01 the length is 7 + 366.
  - `'colours are indexed once, labels come from the legend of the same colour'` — two days `#8ce99a`, legend `#8CE99A` « Bien », one day `#123456` without legend → `colors == [{'c':'#8CE99A','l':'Bien','id':'lg1'},{'c':'#123456','l':'','id':null}]` and the days point at 0, 0, 1.
  - `'daily unless occasional; cycle from the template'` — cadence null → daily true; occasional → false; template `cycle` → cycle true.
  - `'theme colours as #RRGGBB'` — default theme → `theme['shell'] == '#FAF5EA'`, `theme['accent'] == '#8080A8'`.
  - `'the words, in each language'` — fr `w[0] == 'lun.'`, `wl[2] == 'M'`, `ml[11] == 'D'`, `dMedium == '{w} {d} {m}'`, `toColour == 'À colorier'`, `a11yDay` contains `'\u00A0:'`; en `dMedium == '{w}, {m} {d}'`; for every language every key is present and non-empty and no zh value contains `您`.

- [ ] **Step 2: Run** `cd flutter_app && flutter test test/widget_summary_test.dart` — Expected: FAIL (file `widget_summary.dart` missing).

- [ ] **Step 3: Implement** `widget_summary.dart` and the `widget.*` keys (fr exact copy from Global Constraints; en, zh-CN, zh-TW). Day index = difference of `DateTime.utc` calendar dates in days (never local `DateTime` arithmetic). `ml` from `TrackerGrid.monthLetters`; the date words through `LanguageProvider.textOf`.

- [ ] **Step 4: Run** the file, then `flutter test test/french_typography_test.dart`; `widget_summary_test.dart` also checks that the four languages have the same `widget.` keys (as `tips_test.dart` does) — Expected: PASS.

- [ ] **Step 5: Commit** `git add -A flutter_app/lib/data/widget_summary.dart flutter_app/lib/providers/language_provider.dart flutter_app/test/widget_summary_test.dart && git commit -m "Widgets, task 1: the summary and its words"`

### Task 2: Publishing it (Dart)

**Files:** Create `flutter_app/lib/services/widget_bridge.dart`, `flutter_app/lib/services/widget_publisher.dart`; Modify `flutter_app/pubspec.yaml` (`home_widget: ^0.9.1`), `flutter_app/lib/main.dart` (provider; calls beside every `_reminders.sessionStarted`, `_reminders.sessionEnded`, `_reminders.opened`); Test `flutter_app/test/widget_publisher_test.dart`.

**Interfaces:**
- Consumes: Task 1 `widgetSummary`, `widgetSummaryKey`.
- Produces: `abstract class WidgetBridge { Future<void> save(String? json); Future<void> refresh(); Future<Set<String>> installedKinds(); }` and `class HomeWidgetBridge implements WidgetBridge` (sets the App Group once; `save(null)` removes the key; `refresh` updates the five iOS kinds and the four Android classes; `installedKinds` maps `iOSKind`/`androidClassName` to `today|trackers|month|year|lock`; every call swallows `MissingPluginException` and does nothing on web). `class WidgetPublisher { WidgetPublisher({required WidgetBridge bridge, required PagesProvider pages, required CellsProvider cells, required LegendsProvider legends, required PremiumProvider premium, required LanguageProvider language, required ThemeProvider theme, DateTime Function()? clock, Future<bool> Function(String)? track, Duration debounce = const Duration(seconds: 1)}); Future<void> sessionStarted(String userId); Future<void> sessionEnded(); Future<void> opened(); }`.

- [ ] **Step 1: Write the failing tests** (fake bridge recording calls, fake clock, `debounce: Duration(milliseconds: 10)`, `fakeAsync` or `pump`):
  - `'waits for the full copy before the first write'` — only this year loaded → no `save`; last year loads → one `save` with a JSON whose `trackers` match.
  - `'a day set writes once, one debounce later, then refreshes'` — two `setCell` in a row → exactly one `save` after the debounce, followed by one `refresh`.
  - `'a theme change and a language change rewrite it'` — each yields a new `save` whose `theme.shell`/`words.toColour` changed.
  - `'session end removes the summary and refreshes'` — `save(null)` then `refresh`; a debounce pending at that moment writes nothing afterwards.
  - `'installed widgets are reported once a day'` — `installedKinds` = {today, lock} → `widget.installed.today`, `widget.installed.lock` tracked; a second `opened()` the same day tracks nothing; the next day again.

- [ ] **Step 2: Run** `flutter test test/widget_publisher_test.dart` — Expected: FAIL (missing classes).

- [ ] **Step 3: Implement** both files (listen to pages, cells, legends, premium, language, theme from `sessionStarted` to `sessionEnded`, like `ReminderScheduler`; serial writes; ready = this year and last loaded; the reported day in SharedPreferences `widgets_reported_day`), add the dependency (`flutter pub get`), and wire `WidgetPublisher` in `main.dart` as a provider (`HomeWidgetBridge()`), called beside the reminders.

- [ ] **Step 4: Run** the file, then `flutter analyze` and `flutter test` — Expected: PASS, analyze clean.

- [ ] **Step 5: Commit** — `"Widgets, task 2: the app writes the summary and refreshes the widgets"`.

### Task 3: The links and what a tap opens (Dart)

**Files:** Create `flutter_app/lib/data/widget_link.dart`, `flutter_app/lib/services/widget_links.dart`; Modify `flutter_app/lib/main.dart`; Test `flutter_app/test/widget_link_test.dart`.

**Interfaces:**
- Produces: `enum WidgetKind { today, trackers, month, year, lock }`, `enum WidgetTarget { today, month, year, list }`, `class WidgetLink { final WidgetKind kind; final WidgetTarget target; final String? trackerId; static WidgetLink? parse(Uri uri); }`, `class WidgetOpen { final String? pageId; final bool todayWindow; final bool month; }` (pageId null = the list), `WidgetOpen widgetOpenFor(WidgetLink link, {required List<PageModel> pages, required Set<String> locked, required bool Function(String pageId) hasLegend, required bool Function(String pageId) colouredToday})`. `class WidgetLinks { Future<Uri?> takeLaunch(); Stream<Uri> get taps; }` over the channel.

- [ ] **Step 1: Write the failing tests:**
  - `'parses the four targets'` — `mydiandian://widget/today?w=today&t=p1` → kind today, target today, tracker p1; `…/list?w=lock` → list, no tracker; other scheme, other host, unknown target or kind → null.
  - `'today on a daily tracker without today's dot opens today's window'` → `todayWindow` true; with today's dot → false; occasional → false.
  - `'month opens the Month view'` → `month` true.
  - `'a missing, locked or legendless tracker opens the list'` → `pageId` null.
  - `'the channel hands the launch once and streams the taps'` — mock `app.mydiandian/widget_links`: `takeLaunch` returns the URI then null; a native `opened` call reaches `taps`.

- [ ] **Step 2: Run** `flutter test test/widget_link_test.dart` — Expected: FAIL.

- [ ] **Step 3: Implement** both files and the shell: `_onWidgetLink(Uri)` and `_openForWidget(WidgetLink)` copy `_onReminderTap`/`_openForReminder` (ignored without a session; parked until `_landed`, then replayed after the reminders' launch; `widget.opened.<kind>` tracked when acted on; waits for open windows; sets the cells and legends context, `_selectedYear`, `_openTodayFor`/`_openTodayTap` or `_monthFor`, then `_navigate`); listen from `_startReminders`' neighbour, read `takeLaunch` in `_landedReminders`' neighbour.

- [ ] **Step 4: Run** the file, `flutter analyze`, `flutter test` — Expected: PASS.

- [ ] **Step 5: Commit** — `"Widgets, task 3: the links, and the shell opens them like a reminder"`.

### Task 4: iOS — the extension, the App Group, the links, the summary's logic

**Files:** Create `flutter_app/ios/scripts/add_widgets_target.rb`, `flutter_app/ios/DianDianWidgets/` (`Info.plist`, `DianDianWidgets.entitlements`, `Summary.swift`, `DianDianWidgets.swift` with the bundle and one minimal widget so the target builds), `flutter_app/ios/Runner/WidgetLinksPlugin.swift`, `flutter_app/ios/RunnerTests/WidgetSummaryTests.swift`; Modify (by the script) `Runner.xcodeproj/project.pbxproj`; Modify `Runner/Runner.entitlements` (App Group), `Runner/Info.plist` (URL scheme `mydiandian`, `FlutterDeepLinkingEnabled` false), `Runner/AppDelegate.swift` (register the plugin in `didInitializeImplicitFlutterEngine` through `engineBridge.pluginRegistry.registrar(forPlugin:)`, `addSceneDelegate`).

**Interfaces:**
- Produces (Swift, `Summary.swift`, compiled into the extension and `RunnerTests`, `@available(iOS 17.0, *)` where needed): `struct WidgetSummary: Decodable` (mirrors the JSON), `static func load(defaults: UserDefaults?) -> WidgetSummary?`, `func tracker(id: String?) -> Tracker?` (fallback rule of the spec), `var listed: [Tracker]` (first four non-Cycle), `func lock(on day: DateComponents) -> (done: Int, total: Int)` (daily, non-Cycle), `Tracker.color(on day: DateComponents) -> Int?` (nil = no dot), `static func week(of day: DateComponents) -> [DateComponents]` (Mon→Sun), `static func monthGrid(of day: DateComponents) -> [DateComponents?]` (Monday-first, padded to whole weeks), `func words(_ key: String) -> String`, `func format(_ pattern: String, day: DateComponents) -> String`. All date math on `Calendar(identifier: .gregorian)` date components, never seconds.

- [ ] **Step 1: Write the failing Swift tests** `WidgetSummaryTests`: `testIndexAcrossDst` (TimeZone Europe/Paris; 2026-03-29 and 2026-10-25 read their own index), `testNewYearWeek` (on 2027-01-01 the week reads Dec 28–31 from the summary written in 2026 and Jan 1–3 empty), `testFallback` (nil, unknown, Cycle → first non-Cycle; all Cycle → nil), `testListed` (four first non-Cycle in order), `testLockCount` (occasional and Cycle out), `testNoSummary` (absent key → nil), `testOutOfRange` (before `from`, after the end → nil), `testFormat` (fr `dMedium` on 2026-12-09 → « mer. 9 déc. »; zh pattern order).
- [ ] **Step 2: Run the script** `P=/opt/homebrew/Cellar/cocoapods/1.17.0/libexec; GEM_HOME=$P GEM_PATH=$P:$(/opt/homebrew/opt/ruby/bin/ruby -e 'puts Gem.default_dir') /opt/homebrew/opt/ruby/bin/ruby flutter_app/ios/scripts/add_widgets_target.rb` — the target (app extension, Swift, 17.0, `app.mydiandian.widgets`, team MKW79AHB7A, automatic signing, its entitlements), embedded in Runner (« Embed Foundation Extensions »), `Summary.swift` also in RunnerTests, the fonts `../assets/fonts/Silkscreen-Regular.ttf`, `-Bold.ttf`, `DotGothic16-Regular.ttf` as extension resources (referenced, not copied; `UIAppFonts` in its Info.plist). Idempotent: a second run changes nothing (`git diff --stat` after a re-run).
- [ ] **Step 3: Run** `cd flutter_app/ios && xcodebuild test -workspace Runner.xcworkspace -scheme Runner -destination 'platform=iOS Simulator,id=1470734C-1192-4FA0-BCB2-900CA62C39C0' -only-testing:RunnerTests/WidgetSummaryTests 2>&1 | tail -25` — Expected: the tests compile and FAIL (empty `Summary.swift` stubs), proving the target wiring.
- [ ] **Step 4: Implement** `Summary.swift`, `WidgetLinksPlugin.swift` (`scene(_:willConnectTo:options:)` keeps a `mydiandian://widget` URL for `takeLaunch`; `scene(_:openURLContexts:)` sends `opened`; both return true only for our URLs), the plist/entitlement changes.
- [ ] **Step 5: Run** the same command — Expected: `** TEST SUCCEEDED **`; then `cd flutter_app && flutter build ios --simulator --debug` — Expected: success.
- [ ] **Step 6: Commit** — `"Widgets, task 4: the iOS extension, the App Group, the links, the summary's logic"`.

### Task 5: iOS — the five widgets

**Files:** Create in `flutter_app/ios/DianDianWidgets/`: `Theme.swift` (Color from hex), `Dots.swift` (filled, empty, coming, today ring, dashed), `TodayView.swift`, `TrackersView.swift`, `MonthView.swift`, `YearView.swift`, `LockViews.swift`, `Placeholder.swift` (« Ouvrez Dian Dian », « Créez un tracker »), `Provider.swift` (entries at now and at the next local midnight, policy `.atEnd`), `TrackerIntent.swift` (`TrackerEntity: AppEntity`, `TrackerQuery` from the summary, `SelectTrackerIntent: WidgetConfigurationIntent`), `Localizable.xcstrings` (fr, en, zh-Hans, zh-Hant); Modify `DianDianWidgets.swift` (bundle of the five; 1, 3, 4 `AppIntentConfiguration`; 2, 6 `StaticConfiguration`; families: small, medium, small, large, accessoryCircular + accessoryRectangular); Test `flutter_app/ios/RunnerTests/WidgetRenderTests.swift` (views also in RunnerTests).

- [ ] **Step 1: Write the failing render test** `WidgetRenderTests.testRenders`: for each widget view × {default theme fr, midnight theme zh-CN} × {today empty, today coloured}, render with `ImageRenderer` at the family's size (small 170×170, medium 364×170, large 364×382, accessory 72×72 / 172×76) and scale 3; assert the image exists and has that size; when `WIDGET_RENDER_DIR` is set, write `<widget>-<case>.png` there.
- [ ] **Step 2: Run** with `-only-testing:RunnerTests/WidgetRenderTests` — Expected: FAIL (views missing).
- [ ] **Step 3: Implement** the views per the Global Constraints' look and the mock-ups: `containerBackground(for: .widget) { shell }` and a 1-pt `border` stroke; names, labels and dots `.privacySensitive()` (widgets 1–4); `widgetURL`/`Link` with the links of the Global Constraints (2: a `Link` per row, the header to the list); `accessibilityLabel` from the `a11y*` words; the lock views in system colours with `.widgetAccentable()`; `Gauge(.accessoryCircularCapacity)` for the ring.
- [ ] **Step 4: Run** with `WIDGET_RENDER_DIR=/private/tmp/claude-501/s/744605000106/scratchpad/widgets/ios` exported in the scheme's test environment (or `TEST_RUNNER_WIDGET_RENDER_DIR`) — Expected: PASS. **Look at every PNG** against the mock-ups (proportions, clipping, the ring, the dashed circle, Chinese fitting); fix what is off; re-run.
- [ ] **Step 5: Run** the whole `RunnerTests` and `flutter build ios --simulator --debug` — Expected: success.
- [ ] **Step 6: Commit** — `"Widgets, task 5: the five iOS widgets"`.

### Task 6: Android — the summary's logic and the painter

**Files:** Create `flutter_app/android/app/src/main/kotlin/app/mydiandian/widgets/Summary.kt`, `Painter.kt`, `Fonts.kt` (`Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/<file>")`, cached); Modify `flutter_app/android/app/build.gradle.kts` (`testImplementation("org.robolectric:robolectric:<latest stable>")`, `testOptions.unitTests.isIncludeAndroidResources = true`); Test `flutter_app/android/app/src/test/kotlin/app/mydiandian/widgets/SummaryTest.kt`, `PainterTest.kt`.

**Interfaces:**
- Produces: `data class WidgetSummary(...)` with `companion fun parse(json: String?): WidgetSummary?`, `fun tracker(id: String?): Tracker?`, `val listed: List<Tracker>`, `fun lock(day: LocalDate): Pair<Int, Int>`, `Tracker.color(day: LocalDate): Int?`, `fun week(day: LocalDate): List<LocalDate>`, `fun monthGrid(day: LocalDate): List<LocalDate?>`, `fun format(pattern: String, day: LocalDate): String` (`java.time`, desugaring already on or API 26+ guarded — check `coreLibraryDesugaring`); `object Painter { fun today(s: WidgetSummary?, t: Tracker?, day: LocalDate, wPx: Int, hPx: Int, density: Float, ctx: Context): Bitmap; fun trackers(...): Bitmap; fun month(...): Bitmap; fun year(...): Bitmap; fun rowsOf(hPx: Int, density: Float): List<IntRange> }` (the rows' vertical spans, shared with Task 7's click areas). Sizes in dp scale the iPhone points 1:1.

- [ ] **Step 1: `df -h ~`** (≥ 2 GB free), then write the failing tests: `SummaryTest` — `indexAcrossDst`, `newYearWeek`, `fallback`, `listed`, `lockCount`, `noSummary`, `outOfRange`, `format` (same cases as Task 4); `PainterTest` (`@GraphicsMode(NATIVE)`) — each painter returns a bitmap of the asked size; with `-PwidgetRenderDir=<dir>` (system property) writes PNGs for the same cases as Task 5.
- [ ] **Step 2: Run** `cd flutter_app/android && ./gradlew :app:testDebugUnitTest --tests 'app.mydiandian.widgets.*'` — Expected: FAIL (classes missing).
- [ ] **Step 3: Implement** `Summary.kt` (`org.json`), `Fonts.kt`, `Painter.kt` (one bitmap per widget at its pixel size; text in Silkscreen/DotGothic16, Chinese falling back to the system font through `Typeface.create(…)` fallback; the look of the Global Constraints).
- [ ] **Step 4: Run** the tests with the render dir `/private/tmp/claude-501/s/744605000106/scratchpad/widgets/android` — Expected: PASS. **Look at every PNG** next to Task 5's; fix and re-run. If Robolectric's native graphics cannot run on this Mac, rule it in the ledger and keep the logic tests (device checks at the end of the release).
- [ ] **Step 5: Commit** — `"Widgets, task 6: Android's summary logic and painter"`.

### Task 7: Android — the four widgets, the picker, the links, midnight

**Files:** Create in `…/kotlin/app/mydiandian/widgets/`: `BaseWidget.kt` (an `AppWidgetProvider`: reads `HomeWidgetPreferences`' `dd_widget_summary`, sizes from `getAppWidgetOptions` — width `OPTION_APPWIDGET_MIN_WIDTH`, height `OPTION_APPWIDGET_MAX_HEIGHT` — draws, sets the click intents, arms midnight; the image's `contentDescription` and each row's from the `a11y*` words (TalkBack); `onAppWidgetOptionsChanged` redraws; `onDeleted` forgets the choice), `TodayWidget.kt`, `TrackersWidget.kt`, `MonthWidget.kt`, `YearWidget.kt`, `ChooseTrackerActivity.kt` (plain Views list in the theme's colours; writes `tracker_<appWidgetId>` in preferences `DianDianWidgets`; `RESULT_OK` with the id), `Midnight.kt` (`AlarmManager.setWindow(RTC, next local midnight, 15 min)` broadcasting an update of the four providers; re-armed at each draw), `TimeChangedReceiver.kt` (`TIME_SET`, `TIMEZONE_CHANGED`, `DATE_CHANGED` → redraw), `Links.kt` (`PendingIntent.getActivity` on `MainActivity` with `ACTION_VIEW` and the link as data, immutable, one request code per widget id and row); `res/layout/widget_image.xml` (an `ImageView` and four transparent row views), `res/xml/widget_today.xml`, `_trackers`, `_month`, `_year` (min sizes 2×2, 4×2, 2×2, 4×4 cells; resizable; `widgetFeatures="reconfigurable|configuration_optional"` and `android:configure` for 1, 3, 4; `previewImage`), `res/drawable-nodpi/widget_preview_*.png` (from Task 6's renders, English sample), `res/values/strings.xml` + `values-fr`, `values-zh-rCN`, `values-zh-rTW`; Modify `AndroidManifest.xml` (four receivers, the activity, the time receiver, `<meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>`), `MainActivity.kt` (`WidgetLinksChannel`: the launch intent's data kept for `takeLaunch`, `onNewIntent` sends `opened`, only for `mydiandian://widget`); Test `…/test/…/widgets/MidnightTest.kt`, `LinksTest.kt`.

- [ ] **Step 1: Write the failing tests:** `MidnightTest.nextMidnight` (23:59:30 → next day 00:00; DST day in Europe/Paris → the local midnight); `LinksTest` (`link(kind, target, id)` builds the Global Constraints' URI; `MainActivity`'s filter keeps `mydiandian://widget/…` and drops others — the filter as a pure function).
- [ ] **Step 2: Run** the Gradle command — Expected: FAIL.
- [ ] **Step 3: Implement** all of the above.
- [ ] **Step 4: Run** the Gradle tests, then `cd flutter_app && flutter build apk --debug` — Expected: PASS, build succeeds (lint of the manifest included).
- [ ] **Step 5: Commit** — `"Widgets, task 7: the four Android widgets, the picker, the links, midnight"`.

### Task 8: The register, the notes, the checks to make on devices

**Files:** Modify `docs/REGISTRE.md` (fiche 3: the summary — what, where, wiped at sign-out, iCloud backup yes / Android backup no, Cycle only when chosen; fiche 7: the two event names), the privacy policy if it describes what stays on the phone (four languages and `PRIVACY_UPDATED`, as the register rule says — check `backend/src/routes/legal.ts` and its texts), `flutter_app/CHANGELOG.md` (Unreleased), `docs/FABLE.md` (row 12: lot 1 built, plan path; a « chantier 12, lot 1 » device-check block: add each widget on iPhone and Android, the five sizes, a tap of each, midnight with the app closed, a theme and a language change, a sign-out, StandBy, VoiceOver/TalkBack, Charles's Xcode « Signing & Capabilities » step; the release's « Quoi de neuf » and store notes announce the widgets), the spec (a « Lot 1 construit le … » note with what differs: classic widgets instead of Glance, our own link channel).

- [ ] **Step 1: Run** `cd backend && npx tsx --test src/lib/registre.test.ts` (the register test, as the Makefile runs it) and `cd ../flutter_app && flutter test` — Expected: PASS.
- [ ] **Step 2: Commit** — `"Widgets, task 8: register, privacy, changelog, FABLE, the spec's built note"`.
