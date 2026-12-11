import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/widgets/dashed_border.dart';
import 'package:dian_dian/widgets/tracker_setting_choices.dart';

import 'create_tracker_dialog_test.dart' show CreateHarness;
import 'helpers.dart';
import 'legend_editor_dialog_test.dart' show OrderHarness;
import 'tracker_settings_sheet_test.dart' show SettingsHarness;
import 'tracker_zoom_small_phone_test.dart' show loadAppFonts;

// The screens redrawn as the mockups of 2026-11-24, on a 360-point phone
// with the app's own fonts and large text (review of the parity pass):
// nothing overflows, no line is cut, no word breaks in its middle.

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> phone(WidgetTester tester, double scale) async {
    await tester.runAsync(loadAppFonts);
    tester.view.physicalSize = const Size(720, 1560); // 360 × 780 points
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
  }

  /// Each text whose lines need more height than it was given (cut), or
  /// whose longest word is wider than its line (broken in its middle);
  /// [words]: only the scripts that part words with spaces.
  List<String> hurt(WidgetTester tester, {bool words = false}) => [
        for (final e in find.byType(RichText).evaluate())
          if (e.renderObject case final RenderParagraph p when p.hasSize)
            if (p.getMinIntrinsicHeight(p.size.width) > p.size.height + 0.5 || (words && p.getMinIntrinsicWidth(double.infinity) > p.size.width + 0.5))
              '« ${p.text.toPlainText()} »',
      ];

  Future<void> openSettings(WidgetTester tester, Language language, {bool custom = false}) async {
    final h = custom
        ? SettingsHarness(page: {'cadence': 'occasional', 'scale': true}, language: language)
        : SettingsHarness(page: {'cadence': 'daily', 'scale': true, 'template': 'reading', 'templateForm': 'new'}, language: language, legends: [
            for (final (i, l) in ['1 h or more', '30 min', '15 min', 'None'].indexed)
              {...legendJson('l$i', 'p', ['#FA5252', '#FF8787', '#FFA8A8', '#FFC9C9'][i], i, label: l), 'templateSlot': i, if (i == 3) 'nothing': true},
          ]);
    await tester.pumpWidget(h.widget);
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('the tracker\'s settings at text 2.0 in French: the legend\'s row holds « Modifier la légende › », nothing overflows', (tester) async {
    await phone(tester, 2.0);
    for (final custom in [false, true]) {
      await openSettings(tester, Language.fr, custom: custom);
      expect(tester.takeException(), isNull, reason: custom ? 'one\'s own' : 'a template');
      expect(hurt(tester), isEmpty);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the tracker\'s settings at text 2.0: no answer breaks inside a word (« Morning », « Des sortes différentes »)', (tester) async {
    await phone(tester, 2.0);
    for (final language in [Language.en, Language.fr]) {
      await openSettings(tester, language);
      expect(tester.takeException(), isNull, reason: '$language');
      final broken = [
        for (final segment in find.byType(ChoiceSegment).evaluate())
          for (final e in find.descendant(of: find.byWidget(segment.widget), matching: find.byType(RichText)).evaluate())
            if (e.renderObject case final RenderParagraph p when p.getMinIntrinsicWidth(double.infinity) > p.size.width + 0.5) p.text.toPlainText(),
      ];
      expect(broken, isEmpty, reason: '$language');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the tracker\'s settings at text 2.0 in Chinese: a short answer that nearly fits stays on one line, a little smaller', (tester) async {
    await phone(tester, 2.0);
    await openSettings(tester, Language.zhTW);
    expect(tester.takeException(), isNull);
    for (final answer in ['只在發生時', '不同的種類']) {
      final p = tester.renderObject<RenderParagraph>(find.descendant(of: find.widgetWithText(ChoiceSegment, answer), matching: find.text(answer)));
      expect(p.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(p.size.width + 0.5), reason: '$answer: one line');
    }
  });

  testWidgets('a template\'s sheet from text 1.6 to 2.0, in the four languages: its legend\'s rows grow with their words', (tester) async {
    for (final scale in [1.6, 2.0]) {
      await phone(tester, scale);
      for (final language in Language.values) {
        final h = CreateHarness(language: language);
        await tester.pumpWidget(h.widget);
        await tester.pump();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('create.chip.dot')).at(3)); // Sommeil's chip
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$scale $language');
        final rows = find.ancestor(of: find.byKey(const Key('legendPreview.rule')).first, matching: find.byType(LegendPreview));
        final cut = [
          for (final e in find.descendant(of: rows, matching: find.byType(RichText)).evaluate())
            if (e.renderObject case final RenderParagraph p when p.getMinIntrinsicHeight(p.size.width) > p.size.height + 0.5) p.text.toPlainText(),
        ];
        expect(cut, isEmpty, reason: '$scale $language');
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('the legend window from text 1.6 to 2.0: « ⇅ Inverser l\'ordre » is not cut', (tester) async {
    for (final scale in [1.6, 2.0]) {
      await phone(tester, scale);
      for (final language in [Language.fr, Language.en, Language.zhCN]) {
        final h = OrderHarness(page: {'scale': true}, verifyOrder: true, language: language, title: 'Pilule');
        await tester.pumpWidget(h.widget);
        await tester.pump();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        final pill = find.byKey(const Key('legend.reversePill'));
        final cut = [
          for (final e in find.descendant(of: pill, matching: find.byType(RichText)).evaluate())
            if (e.renderObject case final RenderParagraph p when p.getMinIntrinsicHeight(p.size.width) > p.size.height + 0.5) p.text.toPlainText(),
        ];
        expect(cut, isEmpty, reason: '$scale $language');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 3)); // a long name's marquee lets go of its timer
      }
    }
  });

  testWidgets('a name that is a template\'s, on a 360-point phone: the proposal\'s words keep a margin inside its dashed frame', (tester) async {
    await phone(tester, 1.0);
    for (final (language, name) in [(Language.fr, 'sommeil'), (Language.en, 'sleep'), (Language.zhCN, '睡眠')]) {
      final h = CreateHarness(language: language);
      await tester.pumpWidget(h.widget);
      await tester.pump();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), name);
      await tester.pumpAndSettle();
      final frame = tester.getRect(find.byType(DashedBorder));
      final words = tester.getRect(find.descendant(of: find.byType(DashedBorder), matching: find.byType(Text)).first);
      expect(words.top - frame.top, greaterThanOrEqualTo(6), reason: '$language: above');
      expect(frame.bottom - words.bottom, greaterThanOrEqualTo(6), reason: '$language: under');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
