import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/widgets/utf16_length_limit.dart';

TextEditingValue v(String s) => TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));

void main() {
  final limit = Utf16LengthLimit(35);

  test('accepts up to 35 UTF-16 code units', () {
    final thirtyFive = 'a' * 35;
    expect(limit.formatEditUpdate(v(''), v(thirtyFive)).text, thirtyFive);
  });

  test('rejects an edit that exceeds 35 UTF-16 code units, keeping the old value', () {
    expect(limit.formatEditUpdate(v('abc'), v('a' * 36)).text, 'abc');
  });

  test('counts emoji the way the server does (2 units each), not as one character', () {
    final eighteenEmoji = '😀' * 18; // 36 UTF-16 units, 18 characters
    expect(eighteenEmoji.characters.length, 18);
    expect(limit.formatEditUpdate(v(''), v(eighteenEmoji)).text, '');
    final seventeenEmoji = '😀' * 17; // 34 units
    expect(limit.formatEditUpdate(v(''), v(seventeenEmoji)).text, seventeenEmoji);
  });

  // Review of lot 5, I7: a title, a legend's name or a comment longer than
  // the server allows — it counts UTF-16 units, where `maxLength` counts
  // characters — makes it refuse a whole copy of the account, for ever.
  // Every field the server limits is limited the way it counts.
  test('every field the server limits (35, 30, 200) is limited in UTF-16 units', () {
    final missing = <String>[];
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final found = RegExp(r'maxLength:\s*(30|35|200)\b').firstMatch(lines[i]);
        if (found == null) continue;
        final around = lines.sublist(i - 3 < 0 ? 0 : i - 3, i + 4 > lines.length ? lines.length : i + 4).join('\n');
        if (!around.contains('Utf16LengthLimit(${found.group(1)})')) missing.add('${file.path}:${i + 1}');
      }
    }
    expect(missing, isEmpty);
  });
}
