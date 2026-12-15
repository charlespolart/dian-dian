import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/main.dart' show dianMaterialApp;
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/back_sound.dart';
import 'package:dian_dian/widgets/top_bar.dart';

import 'helpers.dart';

/// Going back sounds the same whichever way it is asked (Charles,
/// 2026-12-15: the back button had its tic, the swipe had nothing).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('a page pushed over the app', () {
    late NavigatorState nav;

    // The app's own root (its transitions, what it listens to), a home, and
    // a page pushed over it with the app's back button.
    Future<FakeSoundPlayers> onAPage(WidgetTester tester, {bool held = false}) async {
      final rec = await recordingAudio();
      await tester.pumpWidget(ChangeNotifierProvider<AudioService>.value(
        value: rec.service,
        child: dianMaterialApp(theme: AppThemeType.values.first, language: Language.en, home: const Scaffold(body: Text('HOME'))),
      ));
      nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(
        builder: (context) => PopScope(
          canPop: !held,
          child: Scaffold(
            body: Column(children: [
              TopBar(onBack: () => Navigator.of(context).maybePop(), title: 'T'),
              const Text('ON THE PAGE'),
            ]),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('ON THE PAGE'), findsOneWidget);
      return rec.players;
    }

    testWidgets("left by iOS's edge swipe, it plays the back button's tic", (tester) async {
      final players = await onAPage(tester);
      await tester.dragFrom(const Offset(5, 300), const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(find.text('ON THE PAGE'), findsNothing);
      expect(players.played, [SoundCue.press]);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('an edge swipe let go too early keeps the page, silent', (tester) async {
      final players = await onAPage(tester);
      await tester.dragFrom(const Offset(5, 300), const Offset(100, 0));
      await tester.pumpAndSettle();
      expect(find.text('ON THE PAGE'), findsOneWidget);
      expect(players.played, isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets("left by Android's back, it plays the tic", (tester) async {
      final players = await onAPage(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('ON THE PAGE'), findsNothing);
      expect(players.played, [SoundCue.press]);
    });

    testWidgets('left by its back button, it plays the tic once', (tester) async {
      final players = await onAPage(tester);
      await tester.tap(find.text('<'));
      await tester.pumpAndSettle();
      expect(find.text('ON THE PAGE'), findsNothing);
      expect(players.played, [SoundCue.press]);
    });

    testWidgets('a page that closes by itself stays silent', (tester) async {
      final players = await onAPage(tester);
      nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('ON THE PAGE'), findsNothing);
      expect(players.played, isEmpty);
    });

    testWidgets("Android's back the page refuses, then the page closing by itself: silent", (tester) async {
      final players = await onAPage(tester, held: true);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('ON THE PAGE'), findsOneWidget);
      nav.pop();
      await tester.pumpAndSettle();
      expect(find.text('ON THE PAGE'), findsNothing);
      expect(players.played, isEmpty);
    });

    testWidgets("Android's back on a pop-up without a sound of its own stays silent", (tester) async {
      final players = await onAPage(tester);
      showDialog<void>(context: tester.element(find.text('ON THE PAGE')), builder: (_) => const AlertDialog(title: Text('POP-UP')));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('POP-UP'), findsNothing);
      expect(find.text('ON THE PAGE'), findsOneWidget);
      expect(players.played, isEmpty);
    });
  });

  group("Android's back on one of the app's own screens", () {
    late int backs;

    Future<({AudioService service, FakeSoundPlayers players})> onAScreen(WidgetTester tester, {bool somewhereToGo = true, SoundCue? own}) async {
      final rec = await recordingAudio();
      backs = 0;
      void back() {
        backs++;
        if (own != null) rec.service.play(own);
      }

      await tester.pumpWidget(ChangeNotifierProvider<AudioService>.value(
        value: rec.service,
        child: MaterialApp(home: SystemBack(onBack: somewhereToGo ? back : null, child: const Text('SCREEN'))),
      ));
      return rec;
    }

    testWidgets("is taken, sent where the screen says, and plays the back button's tic", (tester) async {
      final rec = await onAScreen(tester);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pump();
      expect(backs, 1);
      expect(rec.players.played, [SoundCue.press]);
    });

    testWidgets('a back with a sound of its own plays that one alone (leaving a tracker)', (tester) async {
      final rec = await onAScreen(tester, own: SoundCue.trackerClose);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(backs, 1);
      expect(rec.players.played, [SoundCue.trackerClose]);
    });

    testWidgets('with nowhere to go it is left to the system, silent', (tester) async {
      final rec = await onAScreen(tester, somewhereToGo: false);
      expect(await tester.binding.handlePopRoute(), isFalse);
      await tester.pump();
      expect(backs, 0);
      expect(rec.players.played, isEmpty);
    });
  });
}
