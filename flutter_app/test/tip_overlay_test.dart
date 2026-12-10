import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/tip_overlay.dart';

// Chantier 8, lot 1: the tip's look — where the bubble goes.

void main() {
  const bubble = Size(220, 90);
  BubblePlacement place(List<Rect> targets, Size screen, AxisDirection side, {EdgeInsets safe = EdgeInsets.zero}) =>
      placeBubble(targets: targets, bubble: bubble, screen: screen, safe: safe, side: side);

  bool overlaps(Rect a, List<Rect> targets) => targets.any((t) => t.inflate(3).overlaps(a));

  test('on the tip\'s side when there is room, 11 pt from the target', () {
    final target = Rect.fromLTWH(60, 300, 30, 30);
    final p = place([target], const Size(390, 844), AxisDirection.right);
    expect(p.side, AxisDirection.right);
    expect(p.rect.left, target.right + 11);
    expect(p.rect.center.dy, closeTo(target.center.dy, 0.01));
  });

  test('tip 5\'s bubble beside the pinch, clear of its fingers and of the month\'s letter, on a phone', () {
    const safe = EdgeInsets.only(top: 47, bottom: 34 + 60);
    for (final x in [142.0, 362.0]) {
      for (final y in [330.0, 700.0]) {
        final box = Rect.fromCenter(center: Offset(x, y), width: 124, height: 124);
        final letter = Rect.fromCenter(center: Offset(x, 130), width: 20, height: 20);
        final p = placeBubble(
          targets: [box],
          bubble: const Size(230, 120),
          screen: const Size(390, 844),
          safe: safe,
          side: x > 195 ? AxisDirection.left : AxisDirection.right,
          avoid: [letter],
        );
        expect(p.fitted, isTrue, reason: '($x, $y)');
        expect(p.rect.overlaps(box), isFalse, reason: '($x, $y)');
        expect(p.rect.overlaps(letter), isFalse, reason: '($x, $y)');
      }
    }
  });

  test('flips when the side lacks room, and never covers the target', () {
    final target = Rect.fromLTWH(330, 300, 30, 30);
    final p = place([target], const Size(390, 844), AxisDirection.right);
    expect(p.side, AxisDirection.left);
    expect(overlaps(p.rect, [target]), isFalse);
  });

  test('8 pt from the edges and inside the safe area, whatever the target', () {
    // Phones are held in portrait (orientation_policy.dart); tablets turn.
    for (final screen in const [Size(320, 568), Size(390, 844), Size(834, 1194), Size(1194, 834)]) {
      for (final target in [Rect.fromLTWH(2, 2, 20, 20), Rect.fromLTWH(screen.width - 22, screen.height - 22, 20, 20), Rect.fromLTWH(screen.width / 2, 40, 20, 20)]) {
        for (final side in AxisDirection.values) {
          final p = place([target], screen, side, safe: const EdgeInsets.only(top: 24, bottom: 20));
          expect(p.rect.left, greaterThanOrEqualTo(8), reason: '$screen $target $side');
          expect(p.rect.top, greaterThanOrEqualTo(24 + 8), reason: '$screen $target $side');
          expect(p.rect.right, lessThanOrEqualTo(screen.width - 8), reason: '$screen $target $side');
          expect(p.rect.bottom, lessThanOrEqualTo(screen.height - 20 - 8), reason: '$screen $target $side');
          expect(overlaps(p.rect, [target]), isFalse, reason: '$screen $target $side');
        }
      }
    }
  });

  test('several targets (the brush\'s days): beside all of them, covering none', () {
    final days = [Rect.fromLTWH(300, 400, 12, 12), Rect.fromLTWH(300, 414, 12, 12), Rect.fromLTWH(286, 414, 12, 12)];
    final p = place(days, const Size(390, 844), AxisDirection.left);
    expect(p.side, AxisDirection.left);
    expect(overlaps(p.rect, days), isFalse);
  });

  test('a tablet in landscape, a target at the bottom asked below: above it instead', () {
    final target = Rect.fromLTWH(400, 784, 40, 30);
    final p = place([target], const Size(1194, 834), AxisDirection.down);
    expect(p.side, AxisDirection.up);
    expect(p.rect.bottom, target.top - 11);
  });

  test('the arrow points at the target\'s centre, kept off the corners', () {
    final target = Rect.fromLTWH(60, 300, 30, 30);
    final p = place([target], const Size(390, 844), AxisDirection.right);
    expect(p.rect.top + p.arrow, closeTo(target.center.dy, 1));
    // Its base, 7 pt each side of its centre, on the straight edge, past the
    // 11 pt corners: the outline runs into it in one line (2.0.0).
    final low = place([Rect.fromLTWH(60, 820, 30, 30)], const Size(390, 844), AxisDirection.right);
    expect(low.arrow, bubble.height - 18);
    final high = place([Rect.fromLTWH(60, 0, 30, 30)], const Size(390, 844), AxisDirection.right);
    expect(high.arrow, 18);
  });

  test('I2: what must stay clear (tip 4\'s colour rows) is never covered when there is room; else it says it did not fit', () {
    final field = Rect.fromLTWH(40, 420, 300, 50);
    final rows = Rect.fromLTWH(40, 200, 300, 200);
    final roomy = placeBubble(targets: [field], bubble: bubble, screen: const Size(390, 844), safe: EdgeInsets.zero, side: AxisDirection.up, avoid: [rows]);
    expect(roomy.rect.overlaps(rows), isFalse);
    expect(roomy.fitted, isTrue);
    final cramped = placeBubble(targets: [Rect.fromLTWH(8, 300, 374, 200)], bubble: bubble, screen: const Size(390, 568), safe: EdgeInsets.zero, side: AxisDirection.down,
        avoid: [Rect.fromLTWH(8, 8, 374, 290), Rect.fromLTWH(8, 502, 374, 60)]);
    expect(cramped.fitted, isFalse);
  });

  test('the bubble is at most 230 wide, less on a narrow screen', () {
    expect(bubbleWidth(390), 230);
    expect(bubbleWidth(240), 240 - 16);
  });

  group('the success colour (okText), on the seven themes', () {
    double luminanceGap(Color a, Color b) => (a.computeLuminance() - b.computeLuminance()).abs();

    test('the add button\'s colour, pushed away from the background: the mock-ups\' values on Default and Midnight', () {
      final d = AppColors.colorsFor(AppThemeType.defaultTheme);
      expect(d.okText, isSameColorAs(const Color(0xFF5C6F4F)));
      final m = AppColors.colorsFor(AppThemeType.midnight);
      expect(m.okText, isSameColorAs(const Color(0xFF8FC6DF)));
    });

    test('every theme: reads on its background and on its shell, apart from the accent, with its own fill and border', () {
      for (final t in AppThemeType.values) {
        final c = AppColors.colorsFor(t);
        expect(luminanceGap(c.okText, c.bg), greaterThan(luminanceGap(c.btnAddText, c.bg)), reason: '${t.name}: more contrast than the add button');
        expect(luminanceGap(c.okText, c.shell), greaterThan(0.12), reason: t.name);
        expect(c.okText, isNot(isSameColorAs(c.accent)), reason: t.name);
        expect(c.okBg, isSameColorAs(c.btnAdd), reason: t.name);
        expect(c.okBorder, isSameColorAs(c.btnAddBorder), reason: t.name);
      }
    });
  });

  group('the overlay', () {
    final target = Rect.fromLTWH(60, 300, 30, 30);
    var understood = 0;
    var finished = 0;

    Widget overlay({
      bool reduce = false,
      TipFinger? finger,
      bool success = false,
      String? successSentence,
      String? step,
      List<Rect>? targets,
      List<Rect>? placeAround,
      AxisDirection side = AxisDirection.right,
    }) =>
        MediaQuery(
          data: MediaQueryData(size: const Size(390, 844), disableAnimations: reduce),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: TipOverlay(
              targets: targets ?? [target],
              placeAround: placeAround,
              side: side,
              title: 'ASTUCE',
              step: step,
              sentence: 'Hier compte aussi : touchez un jour pour le colorier.',
              understood: 'COMPRIS',
              successTitle: 'C\'EST ÇA !',
              success: success,
              successSentence: successSentence,
              finger: finger,
              onUnderstood: () => understood++,
              onFinished: () => finished++,
            ),
          ),
        );

    double frameOpacity(WidgetTester tester) => tester.widget<Opacity>(find.byKey(const Key('tip.frame.blink'))).opacity;

    setUp(() {
      understood = 0;
      finished = 0;
    });

    testWidgets('the frame blinks in two steps, no fade: 0.66 s shown, 0.44 s at 22 %', (tester) async {
      await tester.pumpWidget(overlay());
      expect(frameOpacity(tester), 1);
      await tester.pump(const Duration(milliseconds: 600));
      expect(frameOpacity(tester), 1);
      await tester.pump(const Duration(milliseconds: 100));
      expect(frameOpacity(tester), 0.22);
      await tester.pump(const Duration(milliseconds: 420));
      expect(frameOpacity(tester), 1);
    });

    testWidgets('the blink costs two frames a cycle, not one every frame', (tester) async {
      await tester.pumpWidget(overlay());
      await tester.pump(const Duration(milliseconds: 250)); // the arrival is over
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('reduce motion: the success leaves at once after its 1.2 s', (tester) async {
      await tester.pumpWidget(overlay(reduce: true, success: true));
      await tester.pump(const Duration(milliseconds: 1100));
      expect(finished, 0);
      await tester.pump(const Duration(milliseconds: 150));
      expect(finished, 1);
    });

    testWidgets('« COMPRIS » is a 44 pt target; a tap at its top edge counts', (tester) async {
      // Device check-list, simulator pass: the word buttons were 20 to 28 pt high.
      await tester.pumpWidget(overlay());
      await tester.pump(const Duration(milliseconds: 250));
      final target = find.byKey(const Key('tip.understood'));
      expect(tester.getSize(target).height, greaterThanOrEqualTo(44));
      final r = tester.getRect(target);
      await tester.tapAt(Offset(r.center.dx, r.top + 2));
      expect(understood, 1);
    });

    testWidgets('the success takes no touch: a tap on it reaches what lies under', (tester) async {
      // Simulator pass: after a swipe on the date, « C'EST ÇA ! » lay a second over the window's first colour.
      var under = 0;
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(children: [
          Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => under++)),
          overlay(success: true),
        ]),
      ));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tapAt(tester.getCenter(find.byKey(const Key('tip.bubble'))));
      expect(under, 1);
    });

    testWidgets('read aloud: the bubble is announced, « COMPRIS » is a button', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(overlay());
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.getSemantics(find.byKey(const Key('tip.bubble'))), isSemantics(isLiveRegion: true));
      expect(tester.getSemantics(find.text('COMPRIS')), isSemantics(isButton: true));
      semantics.dispose();
    });

    testWidgets('reduce motion: the frame stays, the bubble does not grow', (tester) async {
      await tester.pumpWidget(overlay(reduce: true));
      await tester.pump(const Duration(milliseconds: 700));
      expect(frameOpacity(tester), 1);
      expect(tester.widget<ScaleTransition>(find.byKey(const Key('tip.bubble.grow'))).scale.value, 1);
    });

    testWidgets('the bubble: ASTUCE, the step, the sentence; « COMPRIS » calls back', (tester) async {
      await tester.pumpWidget(overlay(step: '1/2'));
      await tester.pump(const Duration(milliseconds: 250));
      for (final t in ['ASTUCE', '1/2', 'Hier compte aussi : touchez un jour pour le colorier.', 'COMPRIS']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      final bubble = tester.getRect(find.byKey(const Key('tip.bubble')));
      expect(bubble.left, target.right + 11);
      expect(bubble.width, lessThanOrEqualTo(230));
      await tester.tap(find.text('COMPRIS'));
      expect(understood, 1);
    });

    // Device test (2.0.0, Charles: « la bulle, faut que ça soit fait comme un
    // seul tracé, là la flèche est fermée »): the bubble's edge ran across
    // the arrow's base. One outline: the inside runs into the arrow.
    testWidgets('the bubble and its arrow are one outline: no edge across the arrow\'s base', (tester) async {
      await tester.pumpWidget(RepaintBoundary(key: const Key('shot'), child: overlay()));
      await tester.pump(const Duration(milliseconds: 250));
      final bubble = tester.getRect(find.byKey(const Key('tip.bubble')));
      late ByteData pixels;
      late int width;
      await tester.runAsync(() async {
        final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot'))).toImage(pixelRatio: 4);
        width = image.width;
        pixels = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      });
      Color at(double x, double y) {
        final i = ((y * 4).floor() * width + (x * 4).floor()) * 4;
        return Color.fromARGB(pixels.getUint8(i + 3), pixels.getUint8(i), pixels.getUint8(i + 1), pixels.getUint8(i + 2));
      }
      Matcher looks(Color c) => predicate<Color>((p) => (p.r - c.r).abs() + (p.g - c.g).abs() + (p.b - c.b).abs() + (p.a - c.a).abs() < 0.1, '$c');
      // The bubble sits right of its target: the arrow on its left edge, level with the target's centre.
      final edge = bubble.left + 0.75; // the middle of the 1.5 pt line
      expect(at(edge, target.center.dy), looks(AppColors.shell), reason: 'open: no line across the arrow\'s base');
      expect(at(edge, bubble.bottom - 20), looks(AppColors.accent), reason: 'the edge, away from the arrow');
      expect(at(bubble.left - 3, target.center.dy), looks(AppColors.shell), reason: 'the arrow, filled');
      expect(at(bubble.left - 6.25 + 3.5 * 0.7071, target.center.dy - 3.5 * 0.7071), looks(AppColors.accent), reason: 'the arrow\'s own edge');
    });

    testWidgets('arrival: a fade and a growth from 0.9 in 200 ms', (tester) async {
      await tester.pumpWidget(overlay());
      expect(tester.widget<ScaleTransition>(find.byKey(const Key('tip.bubble.grow'))).scale.value, closeTo(0.9, 0.001));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.widget<ScaleTransition>(find.byKey(const Key('tip.bubble.grow'))).scale.value, 1);
    });

    testWidgets('success: the frame turns solid green, « ✓ C\'EST ÇA ! », 1.2 s then gone', (tester) async {
      await tester.pumpWidget(overlay());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(overlay(success: true));
      expect(find.text('C\'EST ÇA !'), findsOneWidget);
      expect(find.byKey(const Key('tip.success.check')), findsOneWidget, reason: 'drawn: the pixel font has no ✓');
      expect(find.text('COMPRIS'), findsNothing);
      expect(find.byKey(const Key('tip.frame.done')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1100));
      expect(finished, 0);
      await tester.pump(const Duration(milliseconds: 150)); // 1.2 s: it starts to leave
      await tester.pump(const Duration(milliseconds: 250)); // 200 ms out
      expect(finished, 1);
    });

    testWidgets('success with a sentence (the brush): 2.5 s', (tester) async {
      await tester.pumpWidget(overlay(success: true, successSentence: 'Touchez Bien de nouveau pour ranger le pinceau.'));
      expect(find.text('Touchez Bien de nouveau pour ranger le pinceau.'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2400));
      expect(finished, 0);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 250));
      expect(finished, 1);
    });

    testWidgets('the ghost finger replays its swipe three times (2.2 s each), then goes; frame and bubble stay', (tester) async {
      await tester.pumpWidget(overlay(finger: const TipFinger.swipe(from: Offset(300, 500), to: Offset(200, 500))));
      expect(find.byKey(const Key('tip.finger')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 6500));
      expect(find.byKey(const Key('tip.finger')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('tip.finger')), findsNothing);
      expect(find.byKey(const Key('tip.bubble')), findsOneWidget);
    });

    testWidgets('reduce motion: the finger stays still, mid-gesture', (tester) async {
      await tester.pumpWidget(overlay(reduce: true, finger: const TipFinger.swipe(from: Offset(300, 500), to: Offset(200, 500))));
      await tester.pump(const Duration(seconds: 8));
      final at = tester.getCenter(find.byKey(const Key('tip.finger')));
      expect(at.dx, closeTo(250, 1));
    });

    testWidgets('the pinch\'s two fingers spread on the diagonal, 12 to 46 pt, three times; still at the middle under reduced motion', (tester) async {
      Offset a() => tester.getCenter(find.byKey(const Key('tip.finger.a')));
      Offset b() => tester.getCenter(find.byKey(const Key('tip.finger.b')));
      await tester.pumpWidget(overlay(finger: const TipFinger.pinch(centre: Offset(200, 300))));
      await tester.pump(const Duration(milliseconds: 264)); // 0.12 of 2.2 s: the move starts
      expect(a(), offsetMoreOrLessEquals(const Offset(188, 312), epsilon: 0.5));
      expect(b(), offsetMoreOrLessEquals(const Offset(212, 288), epsilon: 0.5));
      await tester.pump(const Duration(milliseconds: 1276)); // 0.70: spread
      expect(a(), offsetMoreOrLessEquals(const Offset(154, 346), epsilon: 0.5));
      expect(b(), offsetMoreOrLessEquals(const Offset(246, 254), epsilon: 0.5));
      expect(find.byKey(const Key('tip.trail')), findsNothing, reason: 'no trail for a pinch');
      await tester.pump(const Duration(milliseconds: 5100));
      expect(find.byKey(const Key('tip.finger.a')), findsNothing, reason: 'gone after three plays');
      expect(find.byKey(const Key('tip.bubble')), findsOneWidget);

      await tester.pumpWidget(Container());
      await tester.pumpWidget(overlay(reduce: true, finger: const TipFinger.pinch(centre: Offset(200, 300))));
      await tester.pump(const Duration(seconds: 8));
      expect(a(), offsetMoreOrLessEquals(const Offset(171, 329), epsilon: 0.5));
    });

    testWidgets('the pinch\'s fingers stay on screen: 30 pt from the right edge, finger b is whole at its widest', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(overlay(finger: const TipFinger.pinch(centre: Offset(360, 300))));
      await tester.pump(const Duration(milliseconds: 1540)); // 0.70
      final b = tester.getRect(find.byKey(const Key('tip.finger.b')));
      expect(b.right, lessThanOrEqualTo(390.01));
      expect(b.center.dy, closeTo(300 - 46, 0.5), reason: 'the other axis keeps its 46 pt');
      final a = tester.getCenter(find.byKey(const Key('tip.finger.a')));
      expect((a + tester.getCenter(find.byKey(const Key('tip.finger.b')))) / 2, offsetMoreOrLessEquals(const Offset(360, 300), epsilon: 0.5), reason: 'the middle stays: the stage opens the month under it');
    });

    testWidgets('a frameless tip: no frame, the bubble beside its place, its success the bubble alone', (tester) async {
      const place = Rect.fromLTWH(290, 300, 92, 92);
      await tester.pumpWidget(overlay(targets: const [], placeAround: const [place], side: AxisDirection.left));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getRect(find.byKey(const Key('tip.bubble'))).right, lessThanOrEqualTo(290 - 11 + 0.5));
      await tester.pumpWidget(overlay(targets: const [], placeAround: const [place], side: AxisDirection.left, success: true));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('C\'EST ÇA !'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('I2: a bubble with no clear room lets touches through its body; « COMPRIS » still answers', (tester) async {
      var below = 0;
      tester.view.physicalSize = const Size(390, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // A target filling the screen's middle, everything else to keep clear.
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(390, 600)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(children: [
            Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => below++)),
            Positioned.fill(
              child: TipOverlay(
                targets: const [Rect.fromLTWH(8, 250, 374, 100)],
                avoid: const [Rect.fromLTWH(0, 0, 390, 250), Rect.fromLTWH(0, 350, 390, 250)],
                side: AxisDirection.down,
                title: 'ASTUCE',
                sentence: 'Ajoutez un mot.',
                understood: 'COMPRIS',
                successTitle: 'OK',
                onUnderstood: () => understood++,
              ),
            ),
          ]),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tapAt(tester.getCenter(find.text('Ajoutez un mot.')));
      expect(below, 1, reason: 'the body let it through');
      await tester.tap(find.text('COMPRIS'));
      expect(understood, 1);
      expect(below, 1);
    });

    testWidgets('no touch is taken except « COMPRIS »: the overlay lets everything through', (tester) async {
      var below = 0;
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(children: [
          Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => below++)),
          Positioned.fill(child: overlay()),
        ]),
      ));
      await tester.tapAt(target.center);
      await tester.tapAt(const Offset(20, 20));
      expect(below, 2);
    });
  });
}

