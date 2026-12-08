import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/tip_journal.dart';
import 'package:dian_dian/widgets/tip_host.dart';
import 'package:dian_dian/widgets/tip_overlay.dart';

import 'helpers.dart';

// Chantier 8, lot 1, task 4: the host of a screen's tips, on a plain screen.

class RecordingAudio extends AudioService {
  RecordingAudio() : super.silent();
  final cues = <SoundCue>[];
  @override
  void play(SoundCue cue) => cues.add(cue);
}

const target = Rect.fromLTWH(100, 300, 24, 24);

class HostRig {
  final events = <String>[];
  final audio = RecordingAudio();
  final cells = CellsProvider(audio: AudioService.silent());
  final pages = PagesProvider(audio: AudioService.silent())..applyBootstrap([pageJson('p0')]);
  late final TipJournal journal = TipJournal(
    cells: cells,
    pages: pages,
    fullCopy: () => true,
    track: (e) async {
      events.add(e);
      return true;
    },
    clock: () => DateTime(2026, 12, 9, 20),
  );
  final arrived = ValueNotifier(true);
  var windowsOpened = 0;

  bool immediate = false;
  bool qualifies = true;

  Widget app({bool withJournal = true}) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider<AudioService>.value(value: audio),
          if (withJournal) ChangeNotifierProvider.value(value: journal),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TipHost(
                ids: const {TipId.otherDay},
                arrived: arrived,
                immediate: immediate,
                facts: () => TipFacts(screen: TipScreen.tracker, recentEmpty: qualifies ? [DateTime(2026, 12, 8)] : const [], trackers: 1),
                target: (id) => const TipTarget(rects: [target], side: AxisDirection.right, sentence: 'Hier compte aussi.'),
                child: Stack(children: [
                  Positioned.fromRect(
                    rect: target,
                    child: GestureDetector(
                      onTap: () {
                        windowsOpened++;
                        showDialog<void>(
                          context: context,
                          builder: (d) => Center(
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              TextButton(
                                onPressed: () {
                                  journal.note(Usage.fillGrid);
                                  Navigator.of(d).pop();
                                },
                                child: const Text('colour'),
                              ),
                              TextButton(onPressed: () => Navigator.of(d).pop(), child: const Text('cancel')),
                            ]),
                          ),
                        );
                      },
                      child: Container(color: const Color(0xFFFF0000)),
                    ),
                  ),
                  Positioned(left: 250, top: 700, child: TextButton(onPressed: () => windowsOpened += 100, child: const Text('elsewhere'))),
                  const Positioned(left: 20, top: 100, width: 200, child: TextField(key: Key('field'))),
                ]),
              ),
            ),
          ),
        ),
      );
}

Finder get bubble => find.text('Hier compte aussi.');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<HostRig> open(WidgetTester tester, {bool withJournal = true}) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final rig = HostRig();
    await tester.runAsync(() => rig.journal.sessionStarted('u1'));
    await tester.pumpWidget(rig.app(withJournal: withJournal));
    return rig;
  }

  testWidgets('after 1.5 s without a touch, not before', (tester) async {
    final rig = await open(tester);
    await tester.pump(const Duration(milliseconds: 1400));
    expect(bubble, findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 250));
    expect(bubble, findsOneWidget);
    expect(rig.events, ['tip.shown.other_day']);
  });

  testWidgets('a finger down holds it back; the wait starts again when it lifts', (tester) async {
    final rig = await open(tester);
    final g = await tester.startGesture(const Offset(300, 500));
    await tester.pump(const Duration(seconds: 2));
    expect(bubble, findsNothing);
    await g.up();
    await tester.pump(const Duration(milliseconds: 1000));
    expect(bubble, findsNothing);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 250));
    expect(bubble, findsOneWidget);
    expect(rig.events, hasLength(1));
  });

  testWidgets('a finger held while the journal changes: still nothing until it lifts', (tester) async {
    final rig = await open(tester);
    final g = await tester.startGesture(const Offset(300, 500));
    await tester.pump(const Duration(milliseconds: 500));
    rig.journal.showFromNotebook(TipId.rename); // another screen's tip, come and gone:
    rig.journal.ignored(); // the journal notifies twice, in the test's own time
    await tester.pump(const Duration(seconds: 2));
    expect(bubble, findsNothing);
    await g.up();
  });

  testWidgets('a touch elsewhere: it leaves, and the touch acts', (tester) async {
    final rig = await open(tester);
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.text('elsewhere'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(bubble, findsNothing);
    expect(rig.windowsOpened, 100);
    expect(rig.journal.showing, isNull);
    expect(rig.journal.record.state(TipId.otherDay).shows, 1);
  });

  testWidgets('the target\'s touch acts; the window it opens leaves the tip waiting; its usage: the success once back, with its sound', (tester) async {
    final rig = await open(tester);
    await tester.pump(const Duration(seconds: 2));
    await tester.tapAt(target.center);
    await tester.pump(const Duration(milliseconds: 400));
    expect(rig.windowsOpened, 1);
    expect(bubble, findsNothing, reason: 'armed: hidden under the window');
    await tester.tap(find.text('colour'));
    expect(rig.events, ['tip.shown.other_day', 'tip.done.other_day']);
    await tester.pump(const Duration(milliseconds: 500)); // the window closes
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text("THAT'S IT!"), findsOneWidget);
    expect(rig.audio.cues, [SoundCue.select]);
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(rig.journal.showing, isNull);
    expect(find.text("THAT'S IT!"), findsNothing);
  });

  testWidgets('the window closed without the gesture: ignored', (tester) async {
    final rig = await open(tester);
    await tester.pump(const Duration(seconds: 2));
    await tester.tapAt(target.center);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('cancel'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 400));
    expect(rig.journal.showing, isNull);
    expect(bubble, findsNothing);
    expect(rig.journal.record.state(TipId.otherDay).shows, 1);
  });

  testWidgets('a window the app opens by itself: interrupted, no showing counted', (tester) async {
    final rig = await open(tester);
    await tester.pump(const Duration(seconds: 2));
    showDialog<void>(context: tester.element(find.text('elsewhere')), builder: (_) => const Text('a notice'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(rig.journal.showing, isNull);
    expect(rig.journal.record.state(TipId.otherDay).shows, 0);
  });

  testWidgets('without a journal in the tree: nothing, ever', (tester) async {
    await open(tester, withJournal: false);
    await tester.pump(const Duration(seconds: 3));
    expect(bubble, findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('typing holds it back', (tester) async {
    final rig = await open(tester);
    await tester.tap(find.byKey(const Key('field')));
    await tester.pump(const Duration(seconds: 3));
    expect(bubble, findsNothing);
    expect(rig.events, isEmpty);
  });

  testWidgets('« Compris » (GOT IT): put away for good', (tester) async {
    final rig = await open(tester);
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.text('GOT IT'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(bubble, findsNothing);
    expect(rig.events.last, 'tip.dismissed.other_day');
  });

  testWidgets('the screen left: ignored', (tester) async {
    final rig = await open(tester);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(const SizedBox());
    expect(rig.journal.showing, isNull);
    expect(rig.journal.record.state(TipId.otherDay).shows, 1);
  });

  testWidgets('not before the screen\'s arrival is over', (tester) async {
    final rig = HostRig()..arrived.value = false;
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => rig.journal.sessionStarted('u1'));
    await tester.pumpWidget(rig.app());
    await tester.pump(const Duration(seconds: 3));
    expect(bubble, findsNothing);
    rig.arrived.value = true;
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump(const Duration(milliseconds: 250));
    expect(bubble, findsOneWidget);
  });

  // --- After the final review ---------------------------------------------

  testWidgets('I5: a window closes: the full 1.5 s again before the tip', (tester) async {
    await open(tester);
    showDialog<void>(context: tester.element(find.text('elsewhere')), builder: (d) => TextButton(onPressed: () => Navigator.of(d).pop(), child: const Text('close')));
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.text('close'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 900));
    expect(bubble, findsNothing, reason: 'not right as the window goes');
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(bubble, findsOneWidget);
  });

  testWidgets('I4: a screen built after the notebook\'s « Montrer » takes the tip without an error, and draws it', (tester) async {
    final rig = HostRig();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => rig.journal.sessionStarted('u1'));
    rig.journal.showFromNotebook(TipId.otherDay);
    await tester.pumpWidget(rig.app());
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(bubble, findsOneWidget);
    expect(rig.events, ['tip.shown.other_day.notebook']);
  });

  testWidgets('M3: a success with nowhere to show ends at once (nothing stays busy)', (tester) async {
    final rig = HostRig();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => rig.journal.sessionStarted('u1'));
    var gone = false;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider.value(value: rig.journal),
      ],
      child: MaterialApp(
        home: StatefulBuilder(
          builder: (context, set) => TipHost(
            ids: const {TipId.otherDay},
            facts: () => TipFacts(screen: TipScreen.tracker, recentEmpty: [DateTime(2026, 12, 8)], trackers: 1),
            target: (id) => gone ? null : const TipTarget(rects: [target], side: AxisDirection.right, sentence: 'Hier compte aussi.'),
            child: TextButton(onPressed: () => set(() => gone = true), child: const Text('gone')),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 2));
    expect(rig.journal.showing, isNotNull);
    gone = true;
    rig.journal.note(Usage.fillGrid);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));
    expect(rig.journal.showing, isNull);
    expect(rig.journal.busy, isFalse);
  });

  testWidgets('M9: the ghost finger is placed in the screen\'s own coordinates', (tester) async {
    final rig = HostRig();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => rig.journal.sessionStarted('u1'));
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider.value(value: rig.journal),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(390, 844), disableAnimations: true),
          child: Padding(
            padding: const EdgeInsets.only(left: 50, top: 100),
            child: TipHost(
              ids: const {TipId.otherDay},
              facts: () => TipFacts(screen: TipScreen.tracker, recentEmpty: [DateTime(2026, 12, 8)], trackers: 1),
              target: (id) => const TipTarget(
                rects: [Rect.fromLTWH(150, 400, 24, 24)],
                side: AxisDirection.right,
                sentence: 'Hier compte aussi.',
                finger: TipFinger.swipe(from: Offset(300, 600), to: Offset(200, 600)),
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getCenter(find.byKey(const Key('tip.finger'))), const Offset(250, 600), reason: 'midway, on screen where it was asked');
  });

  testWidgets('M1: a screen whose tip comes « at once » still waits 1.5 s after a touch', (tester) async {
    final rig = HostRig()
      ..immediate = true
      ..qualifies = false;
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => rig.journal.sessionStarted('u1'));
    await tester.pumpWidget(rig.app());
    await tester.pump(const Duration(milliseconds: 300));
    rig.qualifies = true;
    await tester.tap(find.text('elsewhere'));
    await tester.pump(const Duration(milliseconds: 800));
    expect(bubble, findsNothing, reason: 'not on the touch\'s heels');
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 300));
    expect(bubble, findsOneWidget);
  });

  testWidgets('M4: a target scrolled out of its view is not on screen', (tester) async {
    final keys = [for (var i = 0; i < 30; i++) GlobalKey()];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 200,
          child: ListView(children: [for (final k in keys) SizedBox(key: k, height: 40, child: const Text('chip'))]),
        ),
      ),
    ));
    expect(visibleRectOf(keys[1].currentContext), isNotNull);
    expect(visibleRectOf(keys[6].currentContext), isNull, reason: 'built in the cache, cut by the view');
  });

  group('the prompt (lot 2: tips 6 and 7 at once on entering a Month or Week view)', () {
    // A Month view: tip 1 holds when [yesterdayEmpty], tip 6 after two arrows.
    Future<(HostRig, ValueNotifier<int>)> prompted(WidgetTester tester, {bool yesterdayEmpty = false}) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final rig = HostRig();
      final prompt = ValueNotifier(0);
      await tester.runAsync(() => rig.journal.sessionStarted('u1'));
      rig.journal.note(Usage.pageArrows);
      rig.journal.note(Usage.pageArrows);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider.value(value: rig.journal),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: TipHost(
              ids: const {TipId.otherDay, TipId.pageSwipe},
              arrived: rig.arrived,
              prompt: prompt,
              promptIds: const {TipId.pageSwipe},
              facts: () => TipFacts(
                screen: TipScreen.tracker,
                view: TipView.month,
                recentEmpty: yesterdayEmpty ? [DateTime(2026, 12, 8)] : const [],
                trackers: 1,
              ),
              target: (id) => TipTarget(rects: const [target], side: AxisDirection.right, sentence: id == TipId.pageSwipe ? 'Glissez.' : 'Hier compte aussi.'),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ));
      return (rig, prompt);
    }

    Finder swipe() => find.text('Glissez.');

    testWidgets('a prompt brings one of its tips at once; without one, the others wait their 1.5 s', (tester) async {
      final (rig, prompt) = await prompted(tester);
      await tester.pump(const Duration(milliseconds: 100));
      prompt.value++;
      await tester.pump(Duration.zero); // the at-once timer
      await tester.pump();
      expect(swipe(), findsOneWidget, reason: 'at once');
      expect(rig.events, ['tip.shown.page_swipe']);
    });

    testWidgets('a prompt never jumps the path: tip 1 holds, so nothing at once, then tip 1 after 1.5 s', (tester) async {
      final (rig, prompt) = await prompted(tester, yesterdayEmpty: true);
      await tester.pump(const Duration(milliseconds: 100));
      prompt.value++;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(bubble, findsNothing);
      expect(swipe(), findsNothing);
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump(const Duration(milliseconds: 100));
      expect(bubble, findsOneWidget);
      expect(rig.events, ['tip.shown.other_day']);
    });

    testWidgets('a prompt waits for the fingers and the arrival, and never brings a second tip', (tester) async {
      final (rig, prompt) = await prompted(tester);
      // A finger down when it comes (a pinch's release): it waits for the lift.
      final g = await tester.startGesture(const Offset(300, 500));
      prompt.value++;
      await tester.pump(const Duration(milliseconds: 300));
      expect(swipe(), findsNothing);
      rig.arrived.value = false; // the path plays
      await g.up();
      await tester.pump(const Duration(milliseconds: 300));
      expect(swipe(), findsNothing, reason: 'not before the arrival');
      rig.arrived.value = true;
      await tester.pump(Duration.zero); // the at-once timer
      await tester.pump();
      expect(swipe(), findsOneWidget, reason: 'at once once calm');
      prompt.value++;
      await tester.pump(const Duration(seconds: 2));
      expect(rig.events, ['tip.shown.page_swipe'], reason: 'no second tip');
    });

    testWidgets('a touch after the prompt: the full wait again', (tester) async {
      final (_, prompt) = await prompted(tester);
      prompt.value++;
      final g = await tester.startGesture(const Offset(300, 500));
      await g.up();
      await tester.pump(const Duration(milliseconds: 500));
      expect(swipe(), findsNothing);
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(swipe(), findsOneWidget);
    });

    testWidgets('not calm: the tip on screen is not drawn, and comes back when calm', (tester) async {
      final (rig, prompt) = await prompted(tester);
      prompt.value++;
      await tester.pump(Duration.zero); // the at-once timer
      await tester.pump();
      expect(swipe(), findsOneWidget);
      rig.arrived.value = false;
      await tester.pump();
      expect(swipe(), findsNothing, reason: 'over moving content: not drawn');
      rig.arrived.value = true;
      await tester.pump(Duration.zero); // the at-once timer
      await tester.pump();
      expect(swipe(), findsOneWidget);
      expect(rig.journal.showing?.id, TipId.pageSwipe);
    });
  });

  for (final (name, around) in [('no place', null), ('an empty place', <Rect>[])]) {
    testWidgets('a frameless target with $name to put its bubble by draws nothing, and throws nothing', (tester) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final rig = HostRig();
      await tester.runAsync(() => rig.journal.sessionStarted('u1'));
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider.value(value: rig.journal),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: TipHost(
              ids: const {TipId.otherDay},
              facts: () => TipFacts(screen: TipScreen.tracker, recentEmpty: [DateTime(2026, 12, 8)], trackers: 1),
              target: (id) => TipTarget(rects: const [], placeAround: around, side: AxisDirection.right, sentence: 'Hier compte aussi.'),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(rig.journal.showing?.id, TipId.otherDay, reason: 'shown, with nowhere to draw');
      expect(bubble, findsNothing);
    });
  }
}
