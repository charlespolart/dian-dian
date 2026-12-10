import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// 2.0.0 (Charles, 2026-12-10: « pk c'est coupé en bas ? Il ne devrait pas y
// avoir de zone morte. Valable sur les autres pages aussi »): a page that
// scrolls runs to the screen's bottom edge, under the home indicator — its
// SafeArea leaves the bottom, and its scroll keeps the inset as room after
// its last item (edgeScrollPadding), so nothing stops on a band of bare paper.
void main() {
  test('every page that scrolls: its SafeArea leaves the bottom, its scroll keeps the inset after its last item', () {
    final cut = <String>[];
    final files = [
      ...Directory('lib/screens').listSync(recursive: true).whereType<File>(),
      File('lib/widgets/in_app_web_page.dart'),
    ].where((f) => f.path.endsWith('.dart'));
    for (final file in files) {
      final text = file.readAsStringSync();
      if (!RegExp(r'\b(SingleChildScrollView|ListView|CustomScrollView)\b').hasMatch(text)) continue;
      for (final m in RegExp(r'\bSafeArea\(').allMatches(text)) {
        final head = text.substring(m.start, (m.start + 80).clamp(0, text.length));
        final line = '\n'.allMatches(text.substring(0, m.start)).length + 1;
        if (!head.contains('bottom: false')) cut.add('${file.path}:$line');
      }
      if (text.contains('SafeArea(') && !file.path.endsWith('tracker_screen.dart') && !text.contains('edgeScrollPadding(')) {
        cut.add('${file.path}: no edgeScrollPadding');
      }
    }
    expect(cut, isEmpty);
  });

  // The web page (terms, privacy) cannot be opened in a test: read its code.
  // It needs no edgeScrollPadding: the site's body keeps 64 px below its
  // last line (backend/src/routes/legal.ts), more than the home indicator.
  test('the in-app web page runs to the bottom edge too', () {
    final text = File('lib/widgets/in_app_web_page.dart').readAsStringSync();
    final m = RegExp(r'\bSafeArea\(').firstMatch(text)!;
    expect(text.substring(m.start, m.start + 80), contains('bottom: false'));
  });
}
