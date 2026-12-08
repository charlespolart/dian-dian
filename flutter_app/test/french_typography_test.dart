import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/reminder_texts.dart';
import 'package:dian_dian/data/tracker_catalogue.dart';
import 'package:dian_dian/data/whats_new.dart';
import 'package:dian_dian/providers/language_provider.dart';

// French puts a non-breaking space before « : » (U+00A0), never a plain one
// that would let the colon fall alone at the start of a line.

void main() {
  final plain = RegExp(r'\S :');

  test('the app\'s French texts', () {
    final wrong = [
      for (final key in LanguageProvider.keysOf(Language.fr))
        if (plain.hasMatch(LanguageProvider.textOf(Language.fr, key)!)) key,
    ];
    expect(wrong, isEmpty);
  });

  test('the French reminders, « Quoi de neuf » and the templates\' stats lines', () {
    final r = reminderTexts(Language.fr);
    final texts = [
      for (final t in [...r.named, ...r.generic]) ...[t.one, t.many],
      r.lastMessage,
      for (final notes in whatsNew.values) ...?notes[Language.fr],
      for (final t in trackerTemplates) ...[t.statsLine(Language.fr), t.statsLine(Language.fr, estimate: false)],
    ];
    expect(texts.where(plain.hasMatch), isEmpty);
  });
}
