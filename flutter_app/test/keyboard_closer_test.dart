import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/main.dart' show dianMaterialApp;
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/keyboard_closer.dart';

// Charles, 2026-12-10: once, after a tracker was made, the keyboard stayed
// up while he went about the app. A window or a page closed takes it down
// (the navigator moves the focus: these tests hold it); a screen the shell
// swaps by hand now does too.
void main() {
  late NavigatorState nav;

  Future<void> app(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(dianMaterialApp(theme: AppThemeType.values.first, language: Language.en, home: home));
    await tester.pumpAndSettle();
    nav = tester.state<NavigatorState>(find.byType(Navigator).first);
  }

  testWidgets('a window closed: the keyboard goes at once, not at the end of its exit', (tester) async {
    await app(tester, const Scaffold());
    unawaited(showDialog<void>(context: nav.context, builder: (_) => const Dialog(child: TextField(autofocus: true))));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    nav.pop();
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('a page opened over a field being typed in: the keyboard goes', (tester) async {
    await app(tester, const Scaffold(body: TextField(autofocus: true)));
    expect(tester.testTextInput.isVisible, isTrue);
    unawaited(nav.push(MaterialPageRoute<void>(builder: (_) => const Scaffold())));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('a window opened over a field keeps its own keyboard', (tester) async {
    await app(tester, const Scaffold());
    unawaited(showDialog<void>(context: nav.context, builder: (_) => const Dialog(child: TextField(autofocus: true))));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue, reason: 'its field takes the focus');
  });

  group('CloseKeyboardOnChange', () {
    Widget host(Object value) => MaterialApp(
          home: Scaffold(body: CloseKeyboardOnChange(value: value, child: const TextField(autofocus: true))),
        );

    testWidgets('the screen changes: the keyboard goes', (tester) async {
      await tester.pumpWidget(host(('tracker', 'p1')));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.pumpWidget(host(('pageList', 'p1')));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('the same screen rebuilt: the keyboard stays', (tester) async {
      await tester.pumpWidget(host(('tracker', 'p1')));
      await tester.pumpAndSettle();
      await tester.pumpWidget(host(('tracker', 'p1')));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
    });
  });
}
