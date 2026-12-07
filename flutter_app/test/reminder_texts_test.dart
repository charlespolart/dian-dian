import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/reminder_texts.dart';
import 'package:dian_dian/providers/language_provider.dart';

// Chantier 4, task 2: the reminders' words (spec « Textes », « Vie privée »).

void main() {
  test('every language has 8 to 10 named texts, the two generic ones and the last message', () {
    for (final lang in Language.values) {
      final t = reminderTexts(lang);
      expect(t.named.length, inInclusiveRange(8, 10), reason: '$lang');
      expect(t.named.map((x) => x.id).toSet().length, t.named.length, reason: '$lang: ids unique');
      expect(t.named.where((x) => x.moment != TextMoment.evening).length, greaterThanOrEqualTo(4), reason: '$lang: enough for the morning');
      expect(t.named.where((x) => x.moment != TextMoment.morning).length, greaterThanOrEqualTo(4), reason: '$lang: enough for the evening');
      expect([t.genericOne, t.genericMany, t.lastMessage].every((x) => x.isNotEmpty), isTrue);
    }
  });

  test('the same ids in every language: a text keeps its place in the rotation whatever the language', () {
    final ids = reminderTexts(Language.en).named.map((x) => x.id).toList();
    for (final lang in Language.values) {
      expect(reminderTexts(lang).named.map((x) => x.id).toList(), ids, reason: '$lang');
    }
  });

  test('every named text names the trackers; the positive fact also says its number', () {
    for (final lang in Language.values) {
      for (final x in reminderTexts(lang).named) {
        for (final s in [x.one, x.many]) {
          expect(s, contains('{names}'), reason: '$lang ${x.id}');
          expect(s.contains('{n}'), x.positive, reason: '$lang ${x.id}');
        }
      }
    }
  });

  test('French says vous; no text blames, threatens a loss or sells (spec, anti-goals)', () {
    final tu = RegExp(r"\b(tu|ton|ta|tes|toi|t')\b", caseSensitive: false);
    final fr = reminderTexts(Language.fr);
    for (final s in [for (final x in fr.named) ...[x.one, x.many], fr.genericOne, fr.genericMany, fr.lastMessage]) {
      expect(tu.hasMatch(s), isFalse, reason: s);
    }
    final forbidden = RegExp(r'oubli|ne cassez|manquez|dernière chance|série|premium|forgot|miss you|streak|last chance|don.t break|忘|连续|連續|会员|會員', caseSensitive: false);
    for (final lang in Language.values) {
      final t = reminderTexts(lang);
      for (final s in [for (final x in t.named) ...[x.one, x.many], t.genericOne, t.genericMany, t.lastMessage]) {
        expect(forbidden.hasMatch(s), isFalse, reason: '$lang: $s');
      }
    }
  });

  test('the names: one, two joined, more than two as « A, B + N »', () {
    expect(namesLine(['Humeur'], Language.fr), 'Humeur');
    expect(namesLine(['Humeur', 'Énergie'], Language.fr), 'Humeur et Énergie');
    expect(namesLine(['Humeur', 'Lecture', 'Sport', 'Eau'], Language.fr), 'Humeur, Lecture + 2');
    expect(namesLine(['Mood', 'Energy'], Language.en), 'Mood and Energy');
    expect(namesLine(['心情', '睡眠', '运动'], Language.zhCN), '心情、睡眠 + 1');
    expect(namesLine(['心情', '睡眠'], Language.zhTW), '心情和睡眠');
  });

  test('the words of a reminder: the name\'s verb agrees, the number is put in', () {
    final fr = reminderTexts(Language.fr);
    final first = fr.named.first;
    expect(fill(first, ['Humeur'], Language.fr, n: 0), first.one.replaceAll('{names}', 'Humeur'));
    expect(fill(first, ['Humeur', 'Énergie'], Language.fr, n: 0), first.many.replaceAll('{names}', 'Humeur et Énergie'));
    final positive = fr.named.firstWhere((x) => x.positive);
    expect(fill(positive, ['Humeur'], Language.fr, n: 12), contains('12'));
  });
}
