import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/first_tracker_decision.dart';
import 'data/stats_cards.dart';
import 'data/sync_engine.dart';
import 'data/tips.dart';
import 'data/whats_new.dart';
import 'providers/auth_provider.dart';
import 'providers/cells_provider.dart';
import 'providers/language_provider.dart';
import 'providers/legends_provider.dart';
import 'providers/pages_provider.dart';
import 'providers/premium_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/email_flow_screen.dart';
import 'screens/welcome_screen.dart';
import 'screens/page_list_screen.dart';
import 'screens/first_tracker_screen.dart';
import 'screens/tracker_screen.dart';
import 'screens/settings_screen.dart';
import 'services/audio_service.dart';
import 'services/orientation_policy.dart';
import 'theme/app_theme.dart';
import 'widgets/session_dialogs.dart';
import 'widgets/sync_banner.dart';
import 'widgets/sync_outcomes_dialog.dart';
import 'widgets/keep_trackers_dialog.dart';
import 'data/invitation.dart';
import 'data/proposals.dart';
import 'data/network_gate.dart';
import 'data/stats.dart';
import 'data/upsell.dart';
import 'data/upsell_gate.dart';
import 'data/upsell_proposer.dart';
import 'widgets/paywall_dialog.dart';
import 'widgets/upsell_dialog.dart';
import 'screens/identity_flow.dart';
import 'screens/account_exists_screen.dart';
import 'data/found_keys.dart';
import 'widgets/confirm_dialog.dart';
import 'services/events_service.dart';
import 'widgets/account_section.dart';
import 'widgets/message_dialog.dart';
import 'widgets/connection_needed_dialog.dart';
import 'widgets/custom_cursor.dart';
import 'widgets/back_sound.dart';
import 'widgets/back_swipe.dart';
import 'widgets/dotted_background.dart';
import 'widgets/morph_anchors.dart';
import 'widgets/morph_layer.dart';
import 'widgets/screen_stage.dart';
import 'widgets/whats_new_dialog.dart';
import 'package:flutter/services.dart';
import 'widgets/bottom_row.dart';
import 'widgets/undo_delete_bar.dart';

import 'data/device_kind.dart';
import 'services/api_service.dart';
import 'services/sync_service.dart';
import 'services/tip_journal.dart';
import 'services/ws_service.dart';
import 'widgets/purchase_reply_dialog.dart';
import 'widgets/double_payment_watcher.dart';
import 'widgets/keyboard_closer.dart';
import 'data/purchase_replies.dart';
import 'widgets/premium_notice_dialog.dart';
import 'services/reminders.dart';
import 'services/reminder_scheduler.dart';
import 'services/widget_bridge.dart';
import 'services/widget_links.dart';
import 'services/widget_gestures.dart';
import 'services/widget_publisher.dart';
import 'data/reminder_plan.dart';
import 'models/tracker_settings.dart';
import 'widgets/reminder_prompt.dart';
import 'widgets/tracker_dot.dart';
import 'data/reminder_proposer.dart';
import 'data/window_days.dart';
import 'data/widget_link.dart';
import 'data/zoom.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Phones stay in portrait; tablets keep every orientation.
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final shortestSide = view.physicalSize.shortestSide / view.devicePixelRatio;
  // What this phone is, said to the server with every request (case 79).
  ApiService.device = deviceKind(platform: defaultTargetPlatform, web: kIsWeb, shortestSide: shortestSide);
  final lock = preferredOrientationsFor(shortestSide);
  if (lock != null) await SystemChrome.setPreferredOrientations(lock);
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: AppColors.bg,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    ),
  );
  // RevenueCat is configured once an account the server knows is there,
  // under its id (PremiumProvider.onAccount): never as an anonymous customer.
  runApp(const DianDianApp());
}

class DianDianApp extends StatelessWidget {
  const DianDianApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider<AudioService>.value(value: AudioService()),
        ChangeNotifierProvider(create: (_) => PagesProvider()),
        ChangeNotifierProvider(create: (_) => CellsProvider()),
        ChangeNotifierProvider(create: (_) => LegendsProvider()),
        ChangeNotifierProvider(create: (_) => PremiumProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        // The reminders' cycle (chantier 4): read by the shell and by Réglages › Rappels.
        ChangeNotifierProvider(
          create: (ctx) => ReminderScheduler(
            // What widget 5 may cancel, and what it cancelled (chantier 12, lot 2).
            widgets: HomeWidgetBridge(),
            reminders: Reminders(),
            pages: ctx.read<PagesProvider>(),
            cells: ctx.read<CellsProvider>(),
            premium: ctx.read<PremiumProvider>(),
            language: ctx.read<LanguageProvider>(),
          ),
        ),
        // The gestures made on widget 5 (chantier 12, lot 2): taken by the
        // sync at each opening, their days reported by the publisher.
        Provider<WidgetGestures>(create: (_) => WidgetGestures(bridge: HomeWidgetBridge())),
        // The home-screen widgets' summary (chantier 12).
        Provider<WidgetPublisher>(
          create: (ctx) => WidgetPublisher(
            reportDays: ctx.read<WidgetGestures>().reportDays,
            // Their entries go once a summary holding them is saved (final review, I1).
            gestures: ctx.read<WidgetGestures>(),
            bridge: HomeWidgetBridge(),
            pages: ctx.read<PagesProvider>(),
            cells: ctx.read<CellsProvider>(),
            legends: ctx.read<LegendsProvider>(),
            premium: ctx.read<PremiumProvider>(),
            language: ctx.read<LanguageProvider>(),
            theme: ctx.read<ThemeProvider>(),
          ),
        ),
        // Owns the session's data: the copy on the phone, its queue and the
        // sync (offline sync, chantier 10); the three data providers above
        // only hold what the screens show.
        Provider<SyncService>(
          create: (ctx) => SyncService(
            api: ApiService(),
            pages: ctx.read<PagesProvider>(),
            cells: ctx.read<CellsProvider>(),
            legends: ctx.read<LegendsProvider>(),
            ws: WsService(),
            gestures: ctx.read<WidgetGestures>(),
          )
            ..onPremium = ((premium) => ctx.read<PremiumProvider>().applyServerPremium(premium))
            ..onSettings = (settings) {
              // The account's settings, from the copy (other phones' changes included).
              final cursor = settings['cursor'];
              ctx.read<ThemeProvider>().applyServerSettings(settings['theme'] as String?);
              ctx.read<LanguageProvider>().applyServerSettings(settings['language'] as String?);
              if (cursor is Map) {
                ctx.read<PremiumProvider>().applyServerSettings(cursorId: cursor['id'] as String?, cursorEnabled: cursor['enabled'] as bool?);
              }
            },
          dispose: (_, sync) => sync.dispose(),
          lazy: false,
        ),
        // The tips' journal (chantier 8): after the sync, whose full copy it waits for.
        ChangeNotifierProvider(
          create: (ctx) => TipJournal(
            cells: ctx.read<CellsProvider>(),
            pages: ctx.read<PagesProvider>(),
            fullCopy: () => ctx.read<SyncService>().activated != null,
          ),
        ),
      ],
      child: Consumer2<ThemeProvider, LanguageProvider>(
        builder: (context, themeProv, langProv, _) => dianMaterialApp(
          theme: themeProv.currentTheme,
          language: langProv.lang,
          wrap: (child) => CustomCursorOverlay(child: child),
          home: const AppShell(),
        ),
      ),
    );
  }
}

/// The app's MaterialApp: the theme and its transitions, the status bar of
/// the theme (light icons on Midnight and Noir), and Material's own words —
/// the time picker, the text menu — in the app's language. A page left by a
/// gesture sounds as its back button does ([BackSounds]).
Widget dianMaterialApp({required AppThemeType theme, required Language language, required Widget home, Widget Function(Widget child)? wrap}) {
  return BackSounds(
    builder: (pages) => MaterialApp(
      title: 'Dian Dian',
      debugShowCheckedModeBanner: false,
      locale: LanguageProvider.localeOf(language),
      supportedLocales: [for (final l in Language.values) LanguageProvider.localeOf(l)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.themeDataFor(theme).copyWith(
        scaffoldBackgroundColor: AppColors.colorsFor(theme).bg,
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
            TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
            TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
            TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
            TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
          },
        ),
      ),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppColors.colorsFor(theme).overlayStyle,
        child: wrap == null ? child! : wrap(child!),
      ),
      navigatorObservers: [pages],
      home: home,
    ),
  );
}

/// The single root widget that manages all screen transitions.
/// Uses a stack-based approach: DottedBackground is always rendered,
/// and screens are swapped on top without Navigator transitions.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

enum AppScreen {
  welcome,
  email,
  firstTracker,
  pageList,
  tracker,
  settings,
}

/// Where the system back (Android button or edge gesture) goes from
/// [screen]. `null`: a root, nowhere left to go, the app may close — or the
/// e-mail flow, which takes the back itself (its steps, then the welcome
/// screen) and holds the route meanwhile.
AppScreen? systemBackTarget(AppScreen screen) => switch (screen) {
  AppScreen.tracker || AppScreen.settings => AppScreen.pageList,
  AppScreen.welcome || AppScreen.email || AppScreen.pageList || AppScreen.firstTracker => null,
};

/// How the stage goes from [from] to [to]: the tracker morphs out of and
/// back into its card, the settings slide in and out, everything else fades.
/// The tracker reveals its chrome after the open morph only; any other way
/// in shows it whole.
TrackerEntrance trackerEntranceFor(StageTransition transition) =>
    transition == StageTransition.morphOpen ? TrackerEntrance.morph : TrackerEntrance.none;

StageTransition transitionFor(AppScreen from, AppScreen to) => switch ((from, to)) {
      (AppScreen.pageList, AppScreen.tracker) => StageTransition.morphOpen,
      (AppScreen.tracker, AppScreen.pageList) => StageTransition.morphClose,
      (AppScreen.pageList, AppScreen.settings) || (AppScreen.tracker, AppScreen.settings) => StageTransition.slideIn,
      (AppScreen.settings, AppScreen.pageList) => StageTransition.slideOut,
      _ => StageTransition.fade,
    };

class _AppShellState extends State<AppShell> {
  static const _lastTrackerIdKey = 'last_tracker_id';
  static const _lastTrackerYearKey = 'last_tracker_year';
  static const _whatsNewSeenKey = 'whats_new_seen_version';

  AppScreen _screen = AppScreen.welcome;
  String? _activePageId;
  int _selectedYear = DateTime.now().year;
  // The stage: how the next screen arrives, and the card it morphs from or to.
  final MorphAnchors _anchors = MorphAnchors();
  StageTransition _transition = StageTransition.fade;
  String? _morphPageId;
  ListEntrance _listEntrance = ListEntrance.cascade;
  String? _revealPageId;
  TrackerEntrance _trackerEntrance = TrackerEntrance.none;
  // One session start per authentication: show the copy + first sync + land
  // on the right screen. Reset on logout.
  bool _sessionStarted = false;
  // The launch settled without a session: the widgets' summary checked once
  // (chantier 12, final review I1).
  bool _widgetsSettled = false;
  // The account whose copy the started session shows: joining an account
  // changes it under a session still started (chantier 9, lot 3).
  String? _sessionUserId;
  // Copies of accounts absorbed into this one, still waiting to send (H25).
  final List<String> _lateQueues = [];

  /// The accounts whose copies are on this phone and that were absorbed
  /// into the session's account, as the server last said.
  Set<String> _absorbedHere = const {};
  // Session restored from storage but not yet confirmed by the network.
  // When it flips back to confirmed, the store is revalidated.
  bool _wasOffline = false;
  // Keeps the splash screen up while we decide whether to land on the
  // page list or jump straight back into the user's last tracker.
  bool _restoreInProgress = true;

  @override
  void initState() {
    super.initState();
    // Kept for dispose(), where looking providers up is no longer allowed.
    _auth = context.read<AuthProvider>()..addListener(_onAuthChange);
    _sync = context.read<SyncService>()
      ..onWriteRefused = _onWriteRefused
      ..onNotice = _onNotice;
    _sync.engine.addListener(_onEngine);
    // An opening plans the reminders from a copy holding widget 5's
    // gestures (widgets lot 2, final review, M2).
    _reminders.beforeOpening = _sync.takeGesturesNow;
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _maybeShowOutcomes();
        // A launch that could not read the keychain decides now; otherwise
        // the keychain is read again — a key may have arrived (lot 5).
        unawaited(_auth.onForeground().then((_) => _maybeOfferFound()));
      },
      // An opening for the reminders: a return from the background, not
      // every resume (the system's dialogs and shades go through inactive).
      onShow: () {
        unawaited(_reminders.opened());
        unawaited(_widgets.opened());
        _tips.opened();
      },
      // The tips: hidden, the tip leaves; 30 minutes hidden make a new opening.
      onHide: () {
        _tips.hidden();
        // A day coloured just before shows on the home screen (chantier 12).
        unawaited(_widgets.flush());
        // A Premium pop-up not claimed yet waits no more (chantier 6).
        _upsell.hidden();
      },
    );
    // The tips' gate: landed, no invitation nor reminders prompt under way,
    // the app in front (each tip's screen checks that nothing is above it).
    _tips.mayShow = () =>
        mounted &&
        _landed &&
        !_invitation.busy &&
        !_reminderProposer.busy &&
        !_upsell.busy &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    unawaited(_startReminders());
    // Premium the store brought without a gesture, confirmed (case 31, second path).
    context.read<PremiumProvider>().onArrival = (answer) {
      if (!mounted) return;
      final reply = arrivalReply(answer, invisible: _auth.isInvisible, apple: PurchaseReplies.apple, t: context.read<LanguageProvider>().t);
      if (reply != null) unawaited(PurchaseReplies.say(context, reply));
    };
  }

  late final AuthProvider _auth;
  late final SyncService _sync;

  /// The reminders' cycle (chantier 4).
  late final ReminderScheduler _reminders = context.read<ReminderScheduler>();

  /// The home-screen widgets' summary (chantier 12).
  late final WidgetPublisher _widgets = context.read<WidgetPublisher>();

  /// The tips' journal (chantier 8).
  late final TipJournal _tips = context.read<TipJournal>();
  StreamSubscription<ReminderMoment>? _reminderTaps;

  /// The home-screen widgets' links (chantier 12), and one tapped before
  /// the landing's windows were said.
  late final WidgetLinks _widgetLinks = WidgetLinks();
  StreamSubscription<Uri>? _widgetTaps;
  Uri? _pendingWidget;

  /// The tracker a widget opened on this month or this year, once per tap
  /// (amendment A1): also moves the tracker already open.
  String? _openPeriodFor;
  ZoomPeriod? _openPeriod;
  int _openPeriodTap = 0;

  /// A reminder tapped before the landing's windows were said.
  ReminderMoment? _pendingTap;

  /// The session end whose reminders were cleared (M4): once per end.
  SessionEnd? _remindersEndSeen;

  /// The tracker a tapped reminder opened: its day editor on today, once per
  /// tap — a second tap on the tracker still open opens it again (final
  /// review, M3).
  String? _openTodayFor;

  /// The tracker the notebook opens on this month's Month view (tips 6 and
  /// 7), once: cleared as [_openTodayFor] is.
  String? _monthFor;

  /// The days « Mes stats » handed to the tracker it opens (« Voir ces jours
  /// dans la grille › »), for that tracker only, once.
  String? _highlightFor;
  GridHighlight? _highlight;
  int _openTodayTap = 0;

  /// The last coloured day seen, for the reminders' prompt.
  int _seenChange = 0;
  CellsProvider? _cellsHeard;
  static const _remindersFirstLaunchKey = 'reminders_first_launch';

  /// The trackers that may remind: a reminder, not locked by the free limit;
  /// each with its dot's colour for the prompt.
  List<PromptTracker> _remindingTrackers() {
    final pages = context.read<PagesProvider>().pages;
    final locked = context.read<PremiumProvider>().lockedTrackerIds(pages);
    final legends = context.read<LegendsProvider>();
    return [
      for (final p in pages)
        if (p.reminder != Reminder.none && !locked.contains(p.id)) (title: p.title, reminder: p.reminder, color: trackerDotColor(legends.legendsFor(p.id))),
    ];
  }

  /// The reminders offered (chantier 4): after a coloured day, on the list
  /// or a tracker with nothing above, as this opening's one proposal, never
  /// while the invitation is being claimed.
  late final ReminderProposer _reminderProposer = ReminderProposer(
    mayShowNow: () =>
        mounted &&
        _landed &&
        (_screen == AppScreen.pageList || _screen == AppScreen.tracker) &&
        !Navigator.of(context).canPop() &&
        !_invitation.busy &&
        // Never during the Premium pop-up's claim or on it (chantier 6); its
        // mere wait comes after this prompt's turn.
        !_upsell.holding &&
        // Never over a tip nor its success (chantier 8).
        !_tips.busy &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
    openingTaken: () => _opening.taken,
    take: _opening.take,
    hasReminders: () => mounted && _remindingTrackers().isNotEmpty,
    alreadyOn: () => _reminders.settings.enabled,
    existingUser: () async {
      final created = _auth.accountCreatedAt;
      final first = DateTime.tryParse((await SharedPreferences.getInstance()).getString(_remindersFirstLaunchKey) ?? '');
      return created != null && first != null && created.isBefore(first);
    },
    show: ({required bool existing}) => ReminderPrompt.show(context, trackers: _remindingTrackers(), settings: _reminders.settings, existing: existing),
    // On, asked, and the answer known at once: Réglages never says « coupées »
    // after an « Autoriser » (final review, I1).
    onYes: (names) => _reminders.turnOn(
      nameTrackers: names,
      ask: () async => mounted && await askReminderPermission(context, Reminders(), (e) => unawaited(EventsService().track(e))),
    ),
    track: (e) => unawaited(EventsService().track(e)),
  );

  /// A day coloured on this phone (not cleared): the prompt may come; then,
  /// for today's point, the Premium pop-up (chantier 6) — after the prompt's
  /// turn, which has priority. Any change starts the pop-up's settle time
  /// again: never in the middle of a catch-up.
  void _onCellChange() {
    if (!mounted) return;
    final change = context.read<CellsProvider>().lastChange;
    if (change == null || change.seq == _seenChange) return;
    _seenChange = change.seq;
    _upsell.touched();
    if (change.erased) return;
    final now = DateTime.now();
    final today = change.year == now.year && change.month == now.month && change.day == now.day;
    unawaited(_reminderProposer.dayColoured().then((_) {
      if (mounted && today) unawaited(_upsell.dayColoured(change.pageId));
    }));
  }

  /// The occasional Premium pop-up (chantier 6): after today's point, a
  /// settle time and the reminders' prompt's turn, as this opening's one
  /// proposal, claimed from the server (which keeps its memory, every
  /// device); its button opens the paywall of its own wall.
  late final UpsellProposer _upsell = UpsellProposer(
    mayShowNow: () {
      if (!mounted) return false;
      final auth = context.read<AuthProvider>();
      return auth.isAuthenticated &&
          upsellMayShow(
            landed: _landed,
            onMainScreen: _screen == AppScreen.pageList || _screen == AppScreen.tracker,
            somethingAbove: Navigator.of(context).canPop(),
            brushing: _screen == AppScreen.tracker && TrackerScreen.brushing.value,
            appInFront: WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
            invitationBusy: _invitation.busy,
            remindersBusy: _reminderProposer.busy,
            tipBusy: _tips.busy,
            fullCopy: context.read<SyncService>().activated != null,
            premium: context.read<PremiumProvider>().isPremium,
            web: kIsWeb,
            invitationDue: auth.kind == 'invisible' &&
                invitationThreshold(coloredDays: context.read<CellsProvider>().coloredDays, shown: auth.invitationsShown) != null &&
                !_invitation.done,
          );
    },
    openingTaken: () => _opening.taken,
    take: _opening.take,
    account: () => mounted && context.read<AuthProvider>().isAuthenticated ? context.read<AuthProvider>().userId : null,
    due: _dueUpsell,
    offline: NetworkGate.seemsOffline,
    trial: () => PaywallDialog.trialOffered(context.read<PremiumProvider>()),
    claim: (t) => context.read<AuthProvider>().claimUpsell(t),
    show: (due, days) => UpsellDialog.showThenWall(context, due, trialDays: days),
    answer: (t, tapped) => context.read<AuthProvider>().answerUpsell(t, tapped),
    track: (e) => unawaited(EventsService().track(e)),
  );

  /// Which pop-up is due after [pageId] got today's point, from the whole
  /// copy; none for Premium or the web build — then nothing even waits.
  UpsellDue? _dueUpsell(String pageId) {
    if (!mounted || kIsWeb || context.read<PremiumProvider>().isPremium) return null;
    final s = context.read<AuthProvider>().upsell;
    if (s == null) return null;
    final pages = context.read<PagesProvider>().pages;
    final legends = context.read<LegendsProvider>();
    final cells = context.read<CellsProvider>();
    final now = DateTime.now();
    return dueUpsell(
      s: s,
      now: now,
      trackers: [for (final p in pages) TrackerDays.of(page: p, legends: legends.legendsFor(p.id), cellsByYear: cells.yearsOf(p.id), today: now)],
      locked: context.read<PremiumProvider>().lockedTrackerIds(pages),
      colouredPageId: pageId,
    );
  }

  Future<void> _startReminders() async {
    // Listening before anything is awaited: a tap the plugin hands over
    // meanwhile is not lost (final review, M15); the settings are read
    // whatever the plugin does (M6).
    _reminderTaps = Reminders().taps.listen(_onReminderTap);
    _widgetTaps = _widgetLinks.taps.listen(_onWidgetLink);
    _cellsHeard = context.read<CellsProvider>()..addListener(_onCellChange);
    unawaited(_reminders.load());
    try {
      // The first launch of this version, once: an account made before it is
      // an existing user (« Nouveau : un petit rappel »).
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_remindersFirstLaunchKey) == null) {
        await prefs.setString(_remindersFirstLaunchKey, DateTime.now().toUtc().toIso8601String());
      }
      // Named in English until the saved language is read: each opening
      // names it again in the app's language (final review, M1).
      await Reminders().start(channelName: 'Reminders');
    } catch (e) {
      debugPrint('Reminders: not started: $e');
    }
  }

  /// A session landed, its windows said: the reminders' opening, then the
  /// reminder that started the app, if one did.
  Future<void> _landedReminders(AuthProvider auth) async {
    final userId = auth.userId;
    if (userId == null) return;
    await _reminders.sessionStarted(userId, accountCreatedAt: auth.accountCreatedAt);
    final launch = await Reminders().takeLaunch();
    final pending = launch ?? _pendingTap;
    _pendingTap = null;
    if (pending != null && mounted) _onReminderTap(pending);
    // Then the widget that started the app, or one tapped meanwhile.
    final tapped = await _widgetLinks.takeLaunch() ?? _pendingWidget;
    _pendingWidget = null;
    if (tapped != null && mounted) _onWidgetLink(tapped);
  }

  /// A tapped widget (chantier 12, spec « Le toucher »): as a reminder —
  /// ignored without a session, waiting for the landing's windows.
  void _onWidgetLink(Uri uri) {
    final link = WidgetLink.parse(uri);
    if (link == null || !mounted || !context.read<AuthProvider>().isAuthenticated) return;
    if (!_landed) {
      _pendingWidget = uri;
      return;
    }
    unawaited(_openForWidget(link));
  }

  Future<void> _openForWidget(WidgetLink link) async {
    // Counted once, when acted on.
    unawaited(EventsService().track('widget.opened.${link.kind.name}'));
    // A window open: the tap waits for it to close.
    while (mounted && Navigator.of(context).canPop()) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    if (!mounted || !context.read<AuthProvider>().isAuthenticated) return;
    final pages = context.read<PagesProvider>().pages;
    final cells = context.read<CellsProvider>();
    final legends = context.read<LegendsProvider>();
    final now = DateTime.now();
    final open = widgetOpenFor(
      link,
      pages: pages,
      locked: context.read<PremiumProvider>().lockedTrackerIds(pages),
      hasLegend: (id) => legends.legendsFor(id).isNotEmpty,
      colouredToday: (id) => cells.yearsOf(id)[now.year]?.get(now.month, now.day) != null,
    );
    final pageId = open.pageId;
    if (pageId == null) {
      if (_screen != AppScreen.pageList) _navigate(AppScreen.pageList);
      return;
    }
    cells.setContext(pageId: pageId, year: now.year);
    legends.setPageId(pageId);
    _selectedYear = now.year;
    if (open.todayWindow) {
      _openTodayFor = pageId;
      _openTodayTap++;
    } else {
      _openPeriodFor = pageId;
      _openPeriod = open.month ? ZoomPeriod.month(now.year, now.month) : ZoomPeriod.year(now.year);
      _openPeriodTap++;
    }
    _navigate(AppScreen.tracker, pageId: pageId);
  }

  /// A tapped reminder: the day it asks for — its one empty tracker of that
  /// moment and today's editor, or the list. Without a session it is
  /// ignored; before the landing's windows, it waits for them.
  void _onReminderTap(ReminderMoment moment) {
    if (!mounted || !context.read<AuthProvider>().isAuthenticated) return;
    if (!_landed) {
      _pendingTap = moment;
      return;
    }
    unawaited(_openForReminder(moment));
  }

  Future<void> _openForReminder(ReminderMoment moment) async {
    // Counted once, when acted on — not when parked then replayed (final review, M10).
    if (moment != ReminderMoment.last) unawaited(EventsService().track('reminder.tap.${moment.name}'));
    // A window open: the tap waits for it to close.
    while (mounted && Navigator.of(context).canPop()) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    if (!mounted || !context.read<AuthProvider>().isAuthenticated) return;
    final target = _reminders.tapTarget(moment);
    if (target == null) {
      if (_screen != AppScreen.pageList) _navigate(AppScreen.pageList);
      return;
    }
    final year = DateTime.now().year;
    context.read<CellsProvider>().setContext(pageId: target, year: year);
    context.read<LegendsProvider>().setPageId(target);
    _selectedYear = year;
    _openTodayFor = target;
    _openTodayTap++;
    _navigate(AppScreen.tracker, pageId: target);
  }

  /// The notebook's « Montrer » (chantier 8): the tip's place — the last
  /// tracker opened (or the first free one) on this year, today's window on
  /// it, or the list — then the tip, without rhythm.
  Future<void> _showTipFromNotebook(TipId id) async {
    final place = placeOf(id);
    if (place == TipPlace.list) {
      _navigate(AppScreen.pageList);
      _tips.showFromNotebook(id);
      return;
    }
    final userId = _sessionUserId;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final pages = [...context.read<PagesProvider>().pages]..sort((a, b) => a.position.compareTo(b.position));
    final locked = context.read<PremiumProvider>().lockedTrackerIds(pages);
    final pageId = notebookTracker(last: userId == null ? null : prefs.getString(tipKeys(userId)[3]), pageIds: [for (final p in pages) p.id], locked: locked);
    // No tracker to show it on, or one without a legend for a tip about its days: the list.
    if (pageId == null || !notebookOnTracker(id, hasLegend: context.read<LegendsProvider>().legendsFor(pageId).isNotEmpty)) {
      _navigate(AppScreen.pageList);
      return;
    }
    final year = DateTime.now().year;
    context.read<CellsProvider>().setContext(pageId: pageId, year: year);
    context.read<LegendsProvider>().setPageId(pageId);
    _selectedYear = year;
    if (place == TipPlace.todayWindow) {
      _openTodayFor = pageId; // today's window, as a tapped reminder opens it
      _openTodayTap++;
    }
    if (place == TipPlace.month) _monthFor = pageId;
    _navigate(AppScreen.tracker, pageId: pageId);
    _tips.showFromNotebook(id);
  }

  late final AppLifecycleListener _lifecycle;
  SyncEngine? _engine;
  bool _outcomesOpen = false;

  /// A new session's engine: its end of sync may have things to tell.
  void _onEngine() {
    _engine?.removeListener(_maybeShowOutcomes);
    _engine?.removeListener(_afterSync);
    _engine = context.read<SyncService>().engine.value
      ?..addListener(_maybeShowOutcomes)
      ..addListener(_afterSync);
  }

  /// At each sync, and back on the list or a tracker: the join's landing,
  /// then the invitation, when due.
  void _afterSync() {
    if (!mounted) return;
    unawaited(_landingSayer.maybeSay());
    unawaited(_maybeInvite(context.read<AuthProvider>()));
  }

  /// What a sync did not keep, told once, as soon as it is over (H17). Not
  /// while the app is away from the screen nor before it has landed: the
  /// changes stay on the phone and are told at the next opening.
  void _maybeShowOutcomes() {
    final engine = _engine;
    if (engine == null || !engine.hasOutcomes || _outcomesOpen || !mounted) return;
    if (_restoreInProgress || !context.read<AuthProvider>().isAuthenticated) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    _outcomesOpen = true;
    SyncOutcomesDialog.show(context, engine.takeOutcomes(), validating: context.read<PremiumProvider>().isProvisional).whenComplete(() {
      _outcomesOpen = false;
      _maybeShowOutcomes(); // one that came while this one was open
    });
  }

  bool _connectionDialogOpen = false;
  bool _checkingOtherCopies = false;
  bool _foundOffered = false;

  /// « Continuer sans compte avec les trackers de cet appareil » (case 55).
  Future<void> _continueApart(AuthProvider auth) async {
    try {
      await auth.continueWithCopy();
    } catch (_) {
      if (mounted) await MessageDialog.show(context, message: context.read<LanguageProvider>().t('email.network'));
    }
  }

  /// Case 82: a key arrived while the app was in an invisible account (the
  /// keychain finished copying it). Said once, as soon as it is known and
  /// the screen is free: « Les retrouver ici » opens « Ce compte existe
  /// déjà »; « Plus tard » leaves it in « Mes données » (case 81).
  Future<void> _maybeOfferFound() async {
    if (_foundOffered || !mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _foundOffered = true;
    try {
      final found = await _auth.newlyFound();
      if (found == null || !mounted) return;
      final lang = context.read<LanguageProvider>();
      final go = await ConfirmDialog.show(
        context,
        title: '',
        message: newKeyMessage(found, t: lang.t),
        confirmLabel: lang.t('found.open'),
        cancelLabel: lang.t('found.later'),
      );
      if (go == true && mounted) {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AccountExistsScreen(found: found)));
      }
    } finally {
      _foundOffered = false;
    }
    // Another key may have arrived with that one: offered next.
    if (mounted && _auth.isAuthenticated) unawaited(_maybeOfferFound());
  }

  /// Once the session has landed (lot 3): what an absorbed account's copy
  /// still waited to send goes to this one (H25), with what was not kept
  /// told; then what this phone's join leaves to say — « 2 trackers ajoutés
  /// à votre compte. » (case 18) — and the choice of the open trackers when
  /// the free account is over the limit, even if one was made (case 19).
  /// The session has landed and said its own windows (« Quoi de neuf », a
  /// restored copy, an invitation…): the launch reminder of case 26 may
  /// come (`DoublePaymentWatcher`). Never on the splash or the welcome screen.
  bool _landed = false;

  Future<void> _afterLanding(AuthProvider auth) async {
    final sync = context.read<SyncService>();
    await sync.firstSync;
    for (final id in List.of(_lateQueues)) {
      if (!mounted || !auth.isAuthenticated) return;
      final told = await sync.sendAbsorbed(id, absorbed: _absorbedHere);
      if (told == null) continue; // not now: the copy stays for the next session
      _lateQueues.remove(id);
      if (told.isNotEmpty && mounted) await SyncOutcomesDialog.show(context, told, validating: context.read<PremiumProvider>().isProvisional);
    }
    if (!mounted) return;
    // One window at a time: « Quoi de neuf », when this opening shows it
    // (an app updated since the backup), is read first.
    await _whatsNew;
    await _whatsNewClosed;
    if (!mounted) return;
    // Case 85, once: the account was made of a copy that came from a backup.
    final restored = auth.takeCopyNotice();
    if (restored != null) await SessionDialogs.copyRestored(context, at: restored.at);
    if (!mounted) return;
    // Case 55: its account was joined by the key into this one, from another device.
    if (auth.takeKeysMerged()) await SessionDialogs.keysMerged(context);
    if (!mounted) return;
    // Case 82: a key the keychain brought since the welcome screen.
    await _maybeOfferFound();
    if (!mounted) return;
    if (auth.hasJoinLanding) {
      await _landingSayer.maybeSay();
      return;
    }
    await _maybeInvite(auth);
  }

  /// What a join of this phone leaves to say (cases 18, 19; lib/data/proposals.dart):
  /// once the account joined has been read in full here, each sync trying again.
  late final JoinLandingSayer _landingSayer = JoinLandingSayer(
    fullCopy: () => mounted && context.read<SyncService>().activated != null,
    pending: () => mounted && context.read<AuthProvider>().hasJoinLanding,
    take: () {
      final landing = context.read<AuthProvider>().takeJoinLanding()!;
      _joinPurchase = landing;
      return landing.added;
    },
    // The join's screen closes down to the list after the join's answer:
    // said once it has, never under it (it would close with it).
    whenClear: () async {
      while (mounted && Navigator.of(context).canPop()) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    },
    sayAdded: (n) => MessageDialog.show(context, message: _count('exists.joined', n)),
    overFreeLimit: () =>
        mounted && !context.read<PremiumProvider>().isPremium && context.read<PagesProvider>().pages.length > PremiumProvider.maxFreeTrackers,
    chooseOpenTrackers: () async {
      if (mounted) await KeepTrackersDialog.show(context, maxTrackers: PremiumProvider.maxFreeTrackers);
    },
    sayPurchase: () async {
      final landing = _joinPurchase;
      _joinPurchase = null;
      if (landing == null || !mounted) return;
      if (!landing.purchaseFollowed) unawaited(context.read<PremiumProvider>().followPurchasesAfterJoin());
      final double = landing.double;
      if (double != null) await PurchaseReplies.sayDouble(context, double);
    },
  );

  /// What a join said of its purchase, said after its trackers (lot 4).
  JoinLanding? _joinPurchase;

  /// What happened from another device, said once (lot 3): « 2 trackers ont
  /// été ajoutés à votre compte depuis un autre appareil. »
  void _onNotice(Map<String, dynamic> notice) {
    if (!mounted) return;
    // A Premium that moved, ended, or whose trackers were taken (lot 4, cases 40, 43, 44, 47).
    if (const {'premium_moved', 'premium_ended', 'purchase_taken'}.contains(notice['kind'])) {
      unawaited(PremiumNotices.say(context, notice));
      return;
    }
    final n = (notice['count'] as num?)?.toInt() ?? 0;
    if (notice['kind'] != 'trackers_added' || n <= 0) return;
    MessageDialog.show(context, message: _count('exists.elsewhere', n));
  }

  String _count(String key, int n) {
    final lang = context.read<LanguageProvider>();
    return n == 1 ? lang.t('$key.one') : lang.t('$key.other').replaceAll('{n}', '$n');
  }

  /// A change refused before the phone has the full copy (H15): one box at a
  /// time, however many taps.
  void _onWriteRefused() {
    if (_connectionDialogOpen || !mounted) return;
    _connectionDialogOpen = true;
    ConnectionNeededDialog.show(context).whenComplete(() => _connectionDialogOpen = false);
  }

  /// Runs once per authenticated session. Shows the copy on the phone
  /// (instant first paint), starts the sync, then lands on the first-tracker
  /// flow, the last open tracker, or the page list.
  Future<void> _startSession(AuthProvider auth) async {
    try {
      await _startSessionInner(auth);
    } finally {
      // Whatever happened, never leave the splash up forever.
      if (mounted && _restoreInProgress) {
        setState(() => _restoreInProgress = false);
      }
      // Told at landing: what the last run had not told yet.
      if (mounted) WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowOutcomes());
    }
  }

  Future<void> _startSessionInner(AuthProvider auth) async {
    final prefs = await SharedPreferences.getInstance();
    final lastId = prefs.getString(_lastTrackerIdKey);
    final currentYear = DateTime.now().year;
    final year = lastId != null
        ? (prefs.getInt(_lastTrackerYearKey) ?? currentYear)
        : currentYear;
    if (!mounted) return;

    final sync = context.read<SyncService>();
    final hydrated = await sync.start(userId: auth.userId!, year: year, newAccount: auth.isNewAccount);
    if (!mounted) return;

    // Anyone the phone already knows as active lands at once (instant first
    // paint). Everyone else waits for the session's first sync: the
    // first-tracker flow runs on what the copy then says ("no cell at all"),
    // offline too once the phone has its full copy. Without one and
    // offline, `activated` stays null and the normal app shows.
    if (waitsForFirstSync(hydrated: hydrated, snapshotActivated: sync.snapshotActivated, newAccount: auth.isNewAccount)) {
      await sync.firstSync;
    }
    if (!mounted) return;

    // The wait above can span a logout (refresh refused): then there is no
    // session to land, and build() already shows the login screen.
    final userId = auth.userId;
    if (userId == null || !auth.isAuthenticated) return;
    final doneOnThisDevice = await FirstTrackerScreen.isDone(userId);
    if (!mounted) return;
    final pagesProv = context.read<PagesProvider>();
    final legendsProv = context.read<LegendsProvider>();
    if (shouldShowFirstTracker(
      activated: sync.activated,
      doneOnThisDevice: doneOnThisDevice,
      pageCount: pagesProv.pages.length,
      maxTrackers: context.read<PremiumProvider>().maxTrackers,
      hasReplaceablePage:
          replaceablePageId(pagesProv.pages, legendsProv.legendsFor) != null,
    )) {
      _whatsNew = _maybeShowWhatsNew(recordOnly: true);
      setState(() {
        _transition = StageTransition.fade;
        _morphPageId = null;
        _revealPageId = null;
        _screen = AppScreen.firstTracker;
        _selectedYear = year;
        _restoreInProgress = false;
      });
      return;
    }

    // A tracker locked by the free tier (premium lapsed since) is not
    // restored: land on the list, where it shows closed.
    final locked = context.read<PremiumProvider>().lockedTrackerIds(pagesProv.pages);
    if (lastId != null &&
        pagesProv.pages.any((p) => p.id == lastId) &&
        !locked.contains(lastId)) {
      // Wire providers as if the user had tapped the tracker in the page list.
      context.read<CellsProvider>().setContext(pageId: lastId, year: year);
      context.read<LegendsProvider>().setPageId(lastId);
      _whatsNew = _maybeShowWhatsNew(recordOnly: false);
      setState(() {
        _transition = StageTransition.fade;
        _morphPageId = null;
        _revealPageId = null;
        _screen = AppScreen.tracker;
        _activePageId = lastId;
        _selectedYear = year;
        _restoreInProgress = false;
      });
      return;
    }

    if (lastId != null) {
      await prefs.remove(_lastTrackerIdKey);
      await prefs.remove(_lastTrackerYearKey);
      if (!mounted) return;
    }
    _whatsNew = _maybeShowWhatsNew(recordOnly: false);
    setState(() {
      _transition = StageTransition.fade;
      _morphPageId = null;
      _revealPageId = null;
      _screen = AppScreen.pageList;
      _selectedYear = year;
      _restoreInProgress = false;
    });
  }

  /// After an update, the "what's new" box once (bullets from
  /// `lib/data/whats_new.dart`). A fresh install, or a landing on the
  /// first-tracker flow, only records the version; an account that already
  /// has cells but no recorded version came from a version without the box.
  Future<bool> _maybeShowWhatsNew({required bool recordOnly}) async {
    final prefs = await SharedPreferences.getInstance();
    final forced = kDebugMode && debugAlwaysShowWhatsNew;
    final current = forced ? whatsNewLatestVersion() : (await PackageInfo.fromPlatform()).version;
    final seen = prefs.getString(_whatsNewSeenKey);
    if (!mounted) return false;
    final sync = context.read<SyncService>();
    final existingUser = sync.activated ?? sync.snapshotActivated ?? false;
    final bullets = whatsNewFor(current, context.read<LanguageProvider>().lang);
    final show = forced && bullets != null ||
        !recordOnly &&
            shouldShowWhatsNew(
              seenVersion: seen,
              currentVersion: current,
              hasNotes: bullets != null,
              existingUser: existingUser,
            );
    if (show) {
      _opening.take();
      final closed = Completer<void>();
      _whatsNewClosed = closed.future;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return closed.complete();
        unawaited(WindowDays.note('whats_new'));
        WhatsNewDialog.show(context, version: current, bullets: bullets!).whenComplete(closed.complete);
      });
    }
    await prefs.setString(_whatsNewSeenKey, current);
    return show;
  }

  /// Whether this opening already proposed something of its own (« un seul
  /// par ouverture »: what's new, the reminders, the invitation, the Premium
  /// pop-up, in that order — chantier 9, lot 3), an opening lasting until
  /// the end of its day.
  final _opening = OpeningSlot();
  Future<bool>? _whatsNew;

  /// Completes when the « what's new » box of this opening is closed.
  Future<void>? _whatsNewClosed;

  /// The invitation to create an account (case 11): an invisible account,
  /// its full copy on the phone, past the 3rd then the 7th coloured day —
  /// shown only when the server says this phone claimed it (once, whatever
  /// the device; offline, at a later opening), and never with another
  /// proposal in the same opening.
  Future<void> _maybeInvite(AuthProvider auth) async {
    if (await (_whatsNew ?? Future.value(false)) || !mounted) return;
    await _invitation.maybePropose();
  }

  /// The invitation's order (lib/data/proposals.dart): never over another
  /// screen nor with another proposal of this opening, claimed only when it
  /// can show, and shown as soon as the screen is free again if a screen
  /// opened during the claim.
  late final InvitationProposer _invitation = InvitationProposer(
    mayShowNow: () {
      if (!mounted || (_opening.taken && !_invitationShowing) || _upsell.holding) return false;
      final auth = context.read<AuthProvider>();
      if (!auth.isAuthenticated || auth.kind != 'invisible' || context.read<SyncService>().activated == null) return false;
      return invitationMayShow(
        somethingAbove: Navigator.of(context).canPop(),
        onMainScreen: _screen == AppScreen.pageList || _screen == AppScreen.tracker,
      );
    },
    threshold: () => invitationThreshold(coloredDays: context.read<CellsProvider>().coloredDays, shown: context.read<AuthProvider>().invitationsShown),
    claim: (t) async {
      final claimed = await context.read<AuthProvider>().claimInvitation(t);
      // The claimed invitation is this opening's proposal.
      if (claimed) {
        _opening.take();
        _invitationShowing = true;
      }
      return claimed;
    },
    show: () async {
      final auth = context.read<AuthProvider>();
      final events = EventsService();
      unawaited(events.track('invitation.shown'));
      unawaited(WindowDays.note('invitation'));
      var later = false;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => IdentityFlowScreen(
          door: IdentityDoor.create,
          intro: context.read<LanguageProvider>().t('invite.message'),
          onLater: () => later = true,
          onExists: AccountSection.openAccountExists,
        ),
      ));
      unawaited(events.track(later ? 'invitation.later' : auth.kind == 'attached' ? 'invitation.accepted' : 'invitation.closed'));
    },
  );
  bool _invitationShowing = false;

  Future<void> _saveLastTracker(String pageId, int year) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastTrackerIdKey, pageId);
    await prefs.setInt(_lastTrackerYearKey, year);
    // Kept for the tips' notebook, also once back on the list (chantier 8).
    final userId = _sessionUserId;
    if (userId != null) await prefs.setString(tipKeys(userId)[3], pageId);
  }

  Future<void> _clearLastTracker() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lastTrackerIdKey);
    await prefs.remove(_lastTrackerYearKey);
  }

  void _onAuthChange() async {
    final auth = context.read<AuthProvider>();
    // Sync VIP → Premium
    final premium = context.read<PremiumProvider>();
    premium.setVip(auth.isVip);

    // RevenueCat knows the session's account (chantier 9, lot 4): identified
    // once the server has it, never anonymous. Signing out leaves it on the
    // last account (nothing can be bought outside a session); only a
    // deletion, or an account the server erased, makes it forget the
    // customer — else it would bring the deleted customer back.
    if (auth.isAuthenticated && auth.userId != null) {
      unawaited(premium.onAccount(auth.userId!, serverKnows: !auth.isOffline));
    } else if (!auth.isAuthenticated && const {SessionEnd.deletedHere, SessionEnd.accountDeleted, SessionEnd.purged}.contains(auth.sessionEnded)) {
      unawaited(premium.forgetAccount());
    }

    // The profile's settings, until the session has its copy: from then on
    // the copy's settings take over (they keep a setting still queued; the
    // profile would undo it until the next sync — review, minor 3).
    final settings = auth.serverSettings;
    if (auth.isAuthenticated && settings != null && !_sessionStarted) {
      context.read<ThemeProvider>().applyServerSettings(
        settings['theme'] as String?,
      );
      context.read<LanguageProvider>().applyServerSettings(
        settings['language'] as String?,
      );
      context.read<PremiumProvider>().applyServerSettings(
        cursorId: settings['cursorId'] as String?,
        cursorEnabled: settings['cursorEnabled'] as bool?,
      );
    }

    // The phone joined an account (lot 3): the copy of the account it left
    // closes — kept, for what it may still have queued — and the account
    // joined starts below, from a full read.
    if (auth.isAuthenticated && _sessionStarted && auth.userId != null && auth.userId != _sessionUserId && !_checkingOtherCopies) {
      _checkingOtherCopies = true;
      try {
        _sessionStarted = false;
        _sessionUserId = null;
        // The reminders of the account left: they named its trackers.
        unawaited(_reminders.sessionEnded());
        unawaited(_widgets.sessionEnded());
        _reminderProposer.cancel();
        _upsell.cancel();
        UpsellDialog.dismiss();
        _pendingTap = null;
        _pendingWidget = null;
        _tips.sessionEnded();
        context.read<PagesProvider>().cancelPendingDelete();
        _clearLastTracker();
        await context.read<SyncService>().clear(keepCopy: true);
      } finally {
        _checkingOtherCopies = false;
      }
      if (!mounted) return;
    }

    if (auth.isAuthenticated && auth.userId != null && !_sessionStarted && !_checkingOtherCopies) {
      // H25: a session the server closed left its copy and queue on the
      // phone for that account. The copy of an account absorbed into this
      // one sends its queue here once landed (lot 3); another account takes
      // over only once told that those changes will be lost; giving up
      // signs it out again.
      _checkingOtherCopies = true;
      try {
        final sync = context.read<SyncService>();
        var others = await sync.copiesOfOtherAccounts(auth.userId!);
        final absorbed = others.isEmpty ? const <String>[] : await auth.absorbedAmong(others.keys);
        // The server cannot say now (offline): every copy stays as it is,
        // judged at the next session — none is lost on a guess.
        if (absorbed == null) others = const {};
        final strangers = {for (final e in others.entries) if (!(absorbed ?? const []).contains(e.key)) e.key: e.value};
        final waiting = strangers.values.fold(0, (sum, n) => sum + n);
        if (waiting > 0) {
          if (!mounted) return;
          if (!await SessionDialogs.confirmOtherAccount(context, pending: waiting)) {
            await auth.logout();
            return;
          }
        }
        if (strangers.isNotEmpty) await sync.forgetCopies(strangers.keys);
        final mine = absorbed ?? const <String>[];
        _absorbedHere = mine.toSet();
        await sync.forgetCopies([for (final id in mine) if ((others[id] ?? 0) == 0) id]);
        _lateQueues
          ..clear()
          ..addAll([for (final id in mine) if ((others[id] ?? 0) > 0) id]);
      } finally {
        _checkingOtherCopies = false;
      }
      if (!mounted || !auth.isAuthenticated || _sessionStarted) return;
      _sessionStarted = true;
      _sessionUserId = auth.userId;
      unawaited(_tips.sessionStarted(auth.userId!, accountCreatedAt: auth.accountCreatedAt));
      // The widgets wait for no window of the landing: written as soon as the
      // full copy is there (chantier 12, amendment A2).
      unawaited(_widgets.sessionStarted(auth.userId!));
      _wasOffline = auth.isOffline;
      if (_landed) setState(() => _landed = false);
      await _startSession(auth);
      if (mounted) {
        unawaited(_afterLanding(auth).whenComplete(() {
          // Its own windows said: case 26 at launch may come (chantier 2, review m14).
          if (mounted && auth.isAuthenticated) {
            setState(() => _landed = true);
            unawaited(_landedReminders(auth));
            // A Premium pop-up's answer the server never got (chantier 6).
            unawaited(_upsell.resendAnswer());
          }
        }));
      }
    }
    if (!mounted) return;

    // Network confirmation after a pending/offline start: the copy may be
    // behind, sync now (joins a sync already on its way).
    final cameBackOnline =
        _wasOffline && auth.isAuthenticated && !auth.isOffline;
    _wasOffline = auth.isAuthenticated && auth.isOffline;
    if (cameBackOnline && _sessionStarted) {
      context.read<SyncService>().revalidate();
    }

    // Whether this end closes a session that had started here: its copy is
    // then cleared by that session's own path, never erased alongside it.
    final closesStarted = !auth.isAuthenticated && _sessionStarted;
    if (closesStarted) {
      // Every authenticated → unauthenticated transition forgets the store and
      // the disk snapshot: the next user must never see this one's data.
      _sessionStarted = false;
      _sessionUserId = null;
      // Its reminders named its trackers: they go with it (chantier 4).
      unawaited(_reminders.sessionEnded());
      unawaited(_widgets.sessionEnded());
      _reminderProposer.cancel();
      _upsell.cancel();
      UpsellDialog.dismiss();
      _pendingTap = null;
      _pendingWidget = null;
      _tips.sessionEnded();
      _remindersEndSeen = auth.sessionEnded;
      context.read<PagesProvider>().cancelPendingDelete();
      // A session the server closed keeps its copy for the reconnection to
      // that account (offline sync, H25); a logout or a deleted account does
      // not. The end is told when changes were waiting, or the account was
      // deleted on another device (H24).
      final end = auth.sessionEnded;
      // Said by the window below: not once more by the welcome screen.
      if (end == SessionEnd.copyDeleted) auth.takeCopyDeleted();
      context.read<SyncService>().clear(keepCopy: end?.keepsCopy ?? false).then((pending) {
        if (end != null && mounted) {
          SessionDialogs.sessionEnded(
            context, end, pending: pending, deletedAt: auth.copyDeletedAt,
            // Case 55: a phone that was in the invisible account may go on apart with what it has.
            onContinueApart: auth.canContinueApart ? () => _continueApart(auth) : null,
          );
        }
      });
      _clearLastTracker();
    }
    // An account deleted elsewhere while its session had not started here
    // yet (a launch, the other-account check): its copy goes all the same.
    if (!auth.isAuthenticated && !closesStarted && !_sessionStarted && auth.sessionEnded?.keepsCopy == false && auth.endedUserId != null) {
      unawaited(context.read<SyncService>().forgetCopies([auth.endedUserId!]));
    }
    // An end found before its session started here: the previous run's
    // reminders named that account's trackers — they go too, once per end
    // (final review, M4).
    if (!auth.isAuthenticated && !closesStarted && auth.sessionEnded != null && !identical(auth.sessionEnded, _remindersEndSeen)) {
      _remindersEndSeen = auth.sessionEnded;
      _pendingTap = null;
      _pendingWidget = null;
      _reminderProposer.cancel();
      _upsell.cancel();
      UpsellDialog.dismiss();
      unawaited(_reminders.sessionEnded());
      unawaited(_widgets.sessionEnded());
    }
    // A launch that settles without a session: a summary a previous run left
    // (the app killed during a sign-out) goes now, and the widgets say
    // « Ouvrez Dian Dian » — never the last account's trackers (chantier 12,
    // final review I1). Once a run; ending a session removes it on its own.
    if (!auth.isLoading && !auth.isAuthenticated && !_sessionStarted && !_widgetsSettled) {
      _widgetsSettled = true;
      unawaited(_widgets.sessionEnded());
    }
    if (auth.isAuthenticated) {
      _remindersEndSeen = null;
      _widgetsSettled = true;
    }
    if (!auth.isAuthenticated &&
        _screen != AppScreen.welcome &&
        _screen != AppScreen.email) {
      setState(() {
        _transition = StageTransition.fade;
        _morphPageId = null;
        _revealPageId = null;
        _screen = AppScreen.welcome;
        _activePageId = null;
        // Nothing a tracker was to open with outlives the session: the next
        // login reopens its last tracker plain (review, 2026-12-10).
        _openTodayFor = null;
        _monthFor = null;
        _openPeriodFor = null;
        _highlightFor = null;
        _selectedYear = DateTime.now().year;
        // Next login holds the splash until its own session start lands.
        _restoreInProgress = true;
      });
    }
  }

  void _navigate(AppScreen screen, {String? pageId}) {
    final from = _screen;
    final leavingPageId = _activePageId;
    final transition = transitionFor(from, screen);
    switch (transition) {
      case StageTransition.morphOpen:
        context.read<AudioService>().play(SoundCue.trackerOpen);
      case StageTransition.morphClose:
        context.read<AudioService>().play(SoundCue.trackerClose);
      default:
        break;
    }
    setState(() {
      _transition = transition;
      _morphPageId = switch (transition) {
        StageTransition.morphOpen => pageId,
        StageTransition.morphClose => leavingPageId,
        _ => null,
      };
      // Back from a tracker: the list opens on its card and skips the cascade.
      _revealPageId = transition == StageTransition.morphClose ? leavingPageId : null;
      _listEntrance = from == AppScreen.tracker ? ListEntrance.none : ListEntrance.cascade;
      _trackerEntrance = trackerEntranceFor(transition);
      _screen = screen;
      if (pageId != null) _activePageId = pageId;
      // Today's editor opens only on the tracker a reminder opened, once.
      if (screen != AppScreen.tracker || pageId != _openTodayFor) _openTodayFor = null;
      if (screen != AppScreen.tracker || pageId != _monthFor) _monthFor = null;
      if (screen != AppScreen.tracker || pageId != _openPeriodFor) _openPeriodFor = null;
      if (screen != AppScreen.tracker || pageId != _highlightFor) _highlightFor = null;
    });
    if (screen == AppScreen.tracker && pageId != null) {
      _saveLastTracker(pageId, _selectedYear);
    } else if (screen == AppScreen.pageList) {
      // User explicitly went back to the list — forget which tracker was open.
      _clearLastTracker();
      _activePageId = null;
    }
    // Back where the invitation may show (one claimed while the settings were open).
    if (screen == AppScreen.pageList || screen == AppScreen.tracker) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _afterSync());
    }
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChange);
    _sync.engine.removeListener(_onEngine);
    _reminders.beforeOpening = null;
    _engine?.removeListener(_maybeShowOutcomes);
    _engine?.removeListener(_afterSync);
    _lifecycle.dispose();
    unawaited(_reminderTaps?.cancel());
    unawaited(_widgetTaps?.cancel());
    _cellsHeard?.removeListener(_onCellChange);
    _reminderProposer.cancel();
    _upsell.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The screens are swapped by hand (no route per screen), so the system
    // back must be routed here or it would close the app from any screen.
    final backTarget = systemBackTarget(_screen);
    return SystemBack(
      onBack: backTarget == null
          ? null
          : () {
              _tips.note(Usage.backEdge); // Android's back, from the edge as often as not
              _navigate(backTarget);
            },
      // A touch anywhere starts the Premium pop-up's settle time again (chantier 6).
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _upsell.touched(),
      // A lifetime paid on top of a renewing subscription, said at launch (case 26, chantier 2).
      child: DoublePaymentWatcher(
        enabled: _landed && context.watch<AuthProvider>().isAuthenticated,
        // A screen swapped takes the keyboard with it (Charles, 2026-12-10).
        child: CloseKeyboardOnChange(
        value: (_screen, _activePageId),
        child: DottedBackground(
        child: Consumer<AuthProvider>(
          builder: (context, auth, _) {
            if (auth.isLoading) return const _LoadingScreen();
            // Hold the splash while we figure out where to land — avoids a
            // visible flash of the page list before jumping to the saved tracker.
            if (auth.isAuthenticated && _restoreInProgress) {
              return const _LoadingScreen();
            }

            if (!auth.isAuthenticated) {
              return ScreenStage(
                transition: StageTransition.fade,
                anchors: _anchors,
                child: _buildAuthScreen(),
              );
            }

            final engine = context.watch<SyncService>().engine;
            return ValueListenableBuilder<SyncEngine?>(
              valueListenable: engine,
              builder: (context, status, _) => Stack(
              children: [
                // Offline: a strip under the status bar, the screens below it.
                SyncBannerFrame(
                  status: status,
                  child: ScreenStage(
                    transition: _transition,
                    anchors: _anchors,
                    morphPageId: _morphPageId,
                    morphContent: _morphPageId == null ? null : _morphContentFor(context, _morphPageId!),
                    child: _buildAppScreen(),
                  ),
                ),
                // Global undo delete bar
                Consumer<PagesProvider>(
                  builder: (context, pagesProv, _) {
                    if (pagesProv.pendingDeletePage == null) {
                      return const SizedBox.shrink();
                    }
                    // Beside the list's + button, centred on it.
                    return BesidePlus(
                      child: UndoDeleteBar(
                        pageName: pagesProv.pendingDeletePage!.title,
                        onUndo: () => pagesProv.undoDeletePage(),
                        duration: const Duration(seconds: 8),
                        key: ValueKey(pagesProv.pendingDeletePage!.id),
                      ),
                    );
                  },
                ),
                // Back online: « Synchronisé · 31 modifications envoyées », above the undo bar if it shows.
                Consumer<PagesProvider>(
                  builder: (context, pagesProv, _) => SyncToast(
                    status: status,
                    right: BesidePlus.rightOf(context),
                    // On the + button's bottom line; above the undo bar (centred
                    // on the + button) while it shows.
                    bottom: pagesProv.pendingDeletePage == null
                        ? BottomRow.bottom(context)
                        : BottomRow.centre(context) + UndoDeleteBar.height / 2 + 8,
                  ),
                ),
              ],
              ),
            );
          },
        ),
        ),
        ),
      ),
      ),
    );
  }

  /// What the morph draws for [pageId]: its title, its cells of the year
  /// shown and its legend colours (null if the page vanished meanwhile).
  MorphContent? _morphContentFor(BuildContext ctx, String pageId) {
    final page = ctx.read<PagesProvider>().pages.where((p) => p.id == pageId).firstOrNull;
    if (page == null) return null;
    return MorphContent(
      title: page.title,
      cells: ctx.read<CellsProvider>().cellsFor(pageId, _selectedYear),
      year: _selectedYear,
      legendColors: [
        for (final l in ctx.read<LegendsProvider>().legendsFor(pageId))
          Color(int.parse('FF${l.color.replaceFirst('#', '')}', radix: 16)),
      ],
    );
  }

  Widget _buildAuthScreen() {
    switch (_screen) {
      case AppScreen.email:
        return EmailFlowScreen(
          key: const ValueKey('email'),
          onBack: () => _navigate(AppScreen.welcome),
        );
      default:
        return WelcomeScreen(
          key: const ValueKey('welcome'),
          onEmail: () => _navigate(AppScreen.email),
        );
    }
  }

  Widget _buildAppScreen() {
    switch (_screen) {
      case AppScreen.firstTracker:
        return FirstTrackerScreen(
          key: const ValueKey('firstTracker'),
          userId: context.read<AuthProvider>().userId!,
          maxTrackers: context.read<PremiumProvider>().maxTrackers,
          onLater: () => _navigate(AppScreen.pageList),
          onOpenTracker: (pageId, year) {
            // The created tracker becomes the last-opened one (saved by
            // _navigate) so the next launch lands on it.
            _selectedYear = year;
            _navigate(AppScreen.tracker, pageId: pageId);
          },
        );
      case AppScreen.settings:
        return BackSwipe(
          key: const ValueKey('settings'),
          onBack: () {
            _tips.note(Usage.backEdge); // back by the edge (chantier 8)
            _navigate(AppScreen.pageList);
          },
          child: SettingsScreen(onBack: () => _navigate(AppScreen.pageList), onShowTip: _showTipFromNotebook),
        );
      case AppScreen.tracker:
        return BackSwipe(
          key: ValueKey('tracker_$_activePageId'),
          onBack: () {
            _tips.note(Usage.backEdge);
            _navigate(AppScreen.pageList);
          },
          // The folded bar unfolds from the edge instead (chantier 7).
          excludes: (p) => TrackerScreen.foldedBarHit?.call(p) ?? false,
          child: TrackerScreen(
            anchors: _anchors,
            entrance: _trackerEntrance,
            pageId: _activePageId!,
            initialYear: _selectedYear,
            openToday: _openTodayFor != null && _openTodayFor == _activePageId ? _openTodayTap : 0,
            startOnMonth: _monthFor != null && _monthFor == _activePageId,
            openPeriodTap: _openPeriodFor != null && _openPeriodFor == _activePageId ? _openPeriodTap : 0,
            openPeriod: _openPeriod,
            highlight: _highlightFor != null && _highlightFor == _activePageId ? _highlight : null,
            onBack: () => _navigate(AppScreen.pageList),
            onOpenSettings: () => _navigate(AppScreen.settings),
            onYearChanged: (year) {
              _selectedYear = year;
              if (_activePageId != null) {
                _saveLastTracker(_activePageId!, year);
              }
            },
          ),
        );
      default:
        return PageListScreen(
          key: const ValueKey('pageList'),
          anchors: _anchors,
          entrance: _listEntrance,
          revealPageId: _revealPageId,
          selectedYear: _selectedYear,
          onYearChanged: (year) => _selectedYear = year,
          onSelectPage: (id, year, {highlight}) {
            _selectedYear = year;
            _highlightFor = highlight == null ? null : id;
            _highlight = highlight;
            _navigate(AppScreen.tracker, pageId: id);
          },
          onOpenSettings: () => _navigate(AppScreen.settings),
        );
    }
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '点点',
              style: AppFonts.pixel(fontSize: 36, color: AppColors.title),
            ),
            const SizedBox(height: 8),
            Text(
              'Dian Dian',
              style: AppFonts.pixel(fontSize: 14, color: AppColors.subtitle),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
