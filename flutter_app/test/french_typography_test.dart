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

  // Seen on the simulator (device check-list, 2026-12-10): « 27 » at the end
  // of a line, « % de l'année » on the next. The same non-breaking space
  // before « ; ? ! % » and inside the guillemets, the rule of the copy.
  final high = RegExp(r'\S [;?!%»]|« \S');

  test('the app\'s French texts: no plain space before ; ? ! % » nor after «', () {
    final wrong = [
      for (final key in LanguageProvider.keysOf(Language.fr))
        if (high.hasMatch(LanguageProvider.textOf(Language.fr, key)!)) '$key: ${LanguageProvider.textOf(Language.fr, key)}',
    ];
    expect(wrong, isEmpty);
  });

  test('the French reminders, « Quoi de neuf » and the templates\' stats lines: the same', () {
    final r = reminderTexts(Language.fr);
    final texts = [
      for (final t in [...r.named, ...r.generic]) ...[t.one, t.many],
      r.lastMessage,
      for (final notes in whatsNew.values) ...?notes[Language.fr],
      for (final t in trackerTemplates) ...[t.statsLine(Language.fr), t.statsLine(Language.fr, estimate: false)],
    ];
    expect(texts.where(high.hasMatch), isEmpty);
  });

  // Seen on the simulator (device check-list, 2026-12-09): « annee » under
  // the STATS block. Common words that lost their accent, as whole words.
  test('no French word written without its accent', () {
    final bare = RegExp(r"\b(annee|annees|cree|creer|deja|apres|parametres|reglages|telephone|donnees|selectionner|periode|premiere|precedent|etre)\b", caseSensitive: false);
    final wrong = [
      for (final key in LanguageProvider.keysOf(Language.fr))
        if (bare.hasMatch(LanguageProvider.textOf(Language.fr, key)!)) '$key: ${LanguageProvider.textOf(Language.fr, key)}',
    ];
    expect(wrong, isEmpty);
  });

  // Seen on the simulator (device check-list, 2026-12-10): « "Mes données"
  // dit ce qu'il en est » under Settings › Compte. French quotes with « ».
  test('no straight double quote in the French texts', () {
    final wrong = [
      for (final key in LanguageProvider.keysOf(Language.fr))
        if (LanguageProvider.textOf(Language.fr, key)!.contains('"')) '$key: ${LanguageProvider.textOf(Language.fr, key)}',
    ];
    expect(wrong, isEmpty);
  });

  test('the French reminders, « Quoi de neuf » and the templates\' stats lines: no straight double quote', () {
    final r = reminderTexts(Language.fr);
    final texts = [
      for (final t in [...r.named, ...r.generic]) ...[t.one, t.many],
      r.lastMessage,
      for (final notes in whatsNew.values) ...?notes[Language.fr],
      for (final t in trackerTemplates) ...[t.statsLine(Language.fr), t.statsLine(Language.fr, estimate: false)],
    ];
    expect(texts.where((t) => t.contains('"')), isEmpty);
  });
}
