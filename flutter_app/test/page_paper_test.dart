import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/widgets/dotted_background.dart';

// 2.0.0 (Charles, 2026-12-10: « pk y a 2 types de pages ? »): every full
// screen is the dotted paper. The list, the tracker, the settings, the welcome
// and the e-mail flow are transparent over the home's paper; a screen pushed
// over the app covers it, so it brings its own (PaperPage). Only windows
// (dialogs) are plain.
void main() {
  testWidgets('a pushed screen: the dotted paper under its whole body, the grid centred on the screen as the home\'s', (tester) async {
    tester.view.physicalSize = const Size(393, 852) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: PaperPage(body: SafeArea(child: Text('body')))));
    expect(find.text('body'), findsOneWidget);
    expect(tester.getRect(find.byType(DottedBackground)), Offset.zero & const Size(393, 852));
  });

  test('no full screen paints a plain background: every Scaffold of lib/ is transparent over the home\'s paper, or a PaperPage', () {
    final plain = <String>[];
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      if (file.path.endsWith('dotted_background.dart')) continue; // PaperPage's own
      final text = file.readAsStringSync();
      for (final m in RegExp(r'\bScaffold\(').allMatches(text)) {
        final head = text.substring(m.start, (m.start + 160).clamp(0, text.length));
        if (!head.contains('backgroundColor: Colors.transparent')) {
          plain.add('${file.path}:${'\n'.allMatches(text.substring(0, m.start)).length + 1}');
        }
      }
    }
    expect(plain, isEmpty, reason: 'a pushed screen is a PaperPage');
  });
}
