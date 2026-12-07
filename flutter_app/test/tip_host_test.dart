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
                facts: () => TipFacts(screen: TipScreen.tracker, recentEmpty: [DateTime(2026, 12, 8)], trackers: 1),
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
}
