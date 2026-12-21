import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/whats_new.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/widgets/whats_new_dialog.dart';

void main() {
  group('shouldShowWhatsNew', () {
    test('never on a fresh install (nothing seen, no cell yet): the version is only recorded', () {
      expect(shouldShowWhatsNew(seenVersion: null, currentVersion: '1.4.0', hasNotes: true, existingUser: false), isFalse);
    });

    test('nothing seen yet but an account that already has cells: the app was updated from a version without the box', () {
      expect(shouldShowWhatsNew(seenVersion: null, currentVersion: '1.4.0', hasNotes: true, existingUser: true), isTrue);
    });

    test('once after an update that has notes', () {
      expect(shouldShowWhatsNew(seenVersion: '1.3.0', currentVersion: '1.4.0', hasNotes: true, existingUser: true), isTrue);
      expect(shouldShowWhatsNew(seenVersion: '1.4.0', currentVersion: '1.4.0', hasNotes: true, existingUser: true), isFalse);
    });

    test('not for a version without notes (a quiet patch)', () {
      expect(shouldShowWhatsNew(seenVersion: '1.4.0', currentVersion: '1.4.1', hasNotes: false, existingUser: true), isFalse);
      expect(shouldShowWhatsNew(seenVersion: null, currentVersion: '1.4.1', hasNotes: false, existingUser: true), isFalse);
    });
  });

  group('whatsNewFor', () {
    test('1.4.0 has three to six bullets in every language', () {
      for (final lang in Language.values) {
        final bullets = whatsNewFor('1.4.0', lang);
        expect(bullets, isNotNull, reason: '$lang');
        expect(bullets!.length, inInclusiveRange(3, 6), reason: '$lang');
        for (final b in bullets) {
          expect(b.trim(), isNotEmpty);
        }
      }
    });

    test('2.0.0, the single release, has six bullets in every language, the same in each', () {
      for (final lang in Language.values) {
        final bullets = whatsNewFor('2.0.0', lang);
        expect(bullets, isNotNull, reason: '$lang');
        expect(bullets!.length, 6, reason: '$lang');
      }
      final fr = whatsNewFor('2.0.0', Language.fr)!;
      expect(fr.first, startsWith('Des widgets'));
      for (final b in fr) {
        expect(RegExp(r' [:;?!]').hasMatch(b), isFalse, reason: 'a non-breaking space before « : » ; ? ! — $b');
        expect(RegExp(r"\b(tu|ton|ta|tes|toi)\b").hasMatch(b), isFalse, reason: b);
      }
      expect(whatsNewFor('2.0.0', Language.en)!.join(' '), isNot(contains('colour')), reason: 'English spells color');
      // The release's two big things after the widgets: the stats and the ready-made trackers.
      expect(whatsNewFor('2.0.0', Language.en)![1], startsWith('Stats that speak'));
      expect(whatsNewFor('2.0.0', Language.en)![2], startsWith('Ready-made trackers'));
      expect(fr[1], startsWith('Des stats qui parlent'));
      for (final lang in [Language.zhCN, Language.zhTW]) {
        expect(whatsNewFor('2.0.0', lang)!.join(), isNot(contains('您')), reason: '$lang says 你');
      }
    });

    test('2.0.1 has the same four bullets in every language, the new sounds first', () {
      for (final lang in Language.values) {
        final bullets = whatsNewFor('2.0.1', lang);
        expect(bullets, isNotNull, reason: '$lang');
        expect(bullets!.length, 4, reason: '$lang');
        for (final b in bullets) {
          expect(b.trim(), isNotEmpty);
        }
      }
      final fr = whatsNewFor('2.0.1', Language.fr)!;
      expect(fr.first, startsWith('De nouveaux sons'));
      for (final b in fr) {
        expect(RegExp(r' [:;?!»]|« ').hasMatch(b), isFalse, reason: 'a non-breaking space before « : » ; ? ! and inside « » — $b');
        expect(RegExp(r"\b(tu|ton|ta|tes|toi)\b").hasMatch(b), isFalse, reason: b);
      }
      expect(whatsNewFor('2.0.1', Language.en)!.first, startsWith('New sounds'));
      // The removed card is named as the app named it, in each language.
      expect(fr[2], contains("Ce jour-là, l'an dernier"));
      expect(whatsNewFor('2.0.1', Language.en)![2], contains('This day, last year'));
      for (final lang in [Language.zhCN, Language.zhTW]) {
        expect(whatsNewFor('2.0.1', lang)![2], contains('去年的今天'), reason: '$lang');
        expect(whatsNewFor('2.0.1', lang)!.join(), isNot(contains('您')), reason: '$lang says 你');
      }
    });

    test('an unknown version has no notes', () {
      expect(whatsNewFor('0.0.1', Language.en), isNull);
    });

    test('French bullets say vous, never tu', () {
      final tu = RegExp(r"\b(tu|ton|ta|tes|toi)\b", caseSensitive: false);
      for (final b in whatsNewFor('1.4.0', Language.fr)!) {
        expect(tu.hasMatch(b), isFalse, reason: b);
      }
    });
  });

  testWidgets('under reduced motion the bullets are all there on the first frame, with no rise or fade', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => LanguageProvider(),
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => WhatsNewDialog.show(context, version: '1.4.0', bullets: const ['First bullet', 'Second bullet']),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Second bullet'), findsOneWidget);
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    final fades = tester.widgetList<Opacity>(find.ancestor(of: find.text('Second bullet'), matching: find.byType(Opacity)));
    expect(fades.where((o) => o.opacity < 1), isEmpty, reason: 'nothing dims the bullets');
  });

  testWidgets('the dialog shows the version, the bullets, and closes on OK', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => LanguageProvider(),
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => WhatsNewDialog.show(context, version: '1.4.0', bullets: const ['First bullet', 'Second bullet']),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text("✨ What's new in 1.4.0"), findsOneWidget);
    expect(find.text('First bullet'), findsOneWidget);
    expect(find.text('Second bullet'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('First bullet'), findsNothing);
  });
}
