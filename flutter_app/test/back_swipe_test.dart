import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/widgets/back_swipe.dart';

import 'helpers.dart';

void main() {
  Future<int> swipe(WidgetTester tester, {bool Function(Offset global)? excludes}) async {
    var backs = 0;
    await tester.pumpWidget(BackSwipe(onBack: () => backs++, excludes: excludes, child: const SizedBox.expand()));
    final g = await tester.startGesture(const Offset(20, 300));
    await g.moveBy(const Offset(80, 0));
    await g.up();
    return backs;
  }

  testWidgets('from the edge, a swipe right goes back', (tester) async {
    expect(await swipe(tester), 1);
  });

  testWidgets('a pointer landing where excludes says no never goes back', (tester) async {
    expect(await swipe(tester, excludes: (p) => p.dx < 40), 0);
    expect(await swipe(tester, excludes: (p) => p.dx > 400), 1, reason: 'elsewhere it still does');
  });

  // Going back sounds the same by the swipe as by the button (Charles, 2026-12-15).
  group('its sound', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<List<SoundCue>> swiped(WidgetTester tester, {double from = 20, SoundCue? own}) async {
      final rec = await recordingAudio();
      await tester.pumpWidget(ChangeNotifierProvider<AudioService>.value(
        value: rec.service,
        child: BackSwipe(onBack: () => own == null ? null : rec.service.play(own), child: const SizedBox.expand()),
      ));
      final g = await tester.startGesture(Offset(from, 300));
      await g.moveBy(const Offset(80, 0));
      await g.up();
      await tester.pump();
      return rec.players.played;
    }

    testWidgets("a swipe back plays the back button's tic", (tester) async {
      expect(await swiped(tester), [SoundCue.press]);
    });

    testWidgets('a swipe that does not go back stays silent', (tester) async {
      expect(await swiped(tester, from: 200), isEmpty);
    });

    testWidgets('a back with a sound of its own plays that one alone (leaving a tracker)', (tester) async {
      expect(await swiped(tester, own: SoundCue.trackerClose), [SoundCue.trackerClose]);
    });
  });
}
