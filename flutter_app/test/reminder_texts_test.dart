import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/reminder_texts.dart';
import 'package:dian_dian/providers/language_provider.dart';

// Chantier 4, task 2: the reminders' words (spec « Textes », « Vie privée »).

void main() {
  test('every language has 8 to 10 texts with the names, as many without (the default), and the last message', () {
    for (final lang in Language.values) {
      final t = reminderTexts(lang);
      for (final (kind, list) in [('named', t.named), ('generic', t.generic)]) {
        expect(list.length, inInclusiveRange(8, 10), reason: '$lang $kind');
        expect(list.map((x) => x.id).toSet().length, list.length, reason: '$lang $kind: ids unique');
        final plain = list.where((x) => !x.sleep);
        expect(plain.where((x) => x.moment != TextMoment.evening).length, greaterThanOrEqualTo(4), reason: '$lang $kind: enough for the morning');
        expect(plain.where((x) => x.moment != TextMoment.morning).length, greaterThanOrEqualTo(4), reason: '$lang $kind: enough for the evening');
      }
      expect(t.lastMessage, isNotEmpty);
    }
  });

  test('the same ids in every language: a text keeps its place in the rotation whatever the language', () {
    final en = reminderTexts(Language.en);
    for (final lang in Language.values) {
      expect(reminderTexts(lang).named.map((x) => x.id).toList(), en.named.map((x) => x.id).toList(), reason: '$lang');
      expect(reminderTexts(lang).generic.map((x) => x.id).toList(), en.generic.map((x) => x.id).toList(), reason: '$lang');
    }
  });

  test('without the names, never a name; « your night » only for a Sleep tracker, in the morning', () {
    for (final lang in Language.values) {
      final t = reminderTexts(lang);
      for (final x in t.generic) {
        expect('${x.one}${x.many}'.contains('{names}'), isFalse, reason: '$lang ${x.id}');
        expect(x.sleep, isFalse);
      }
      final night = t.named.where((x) => x.sleep).toList();
      expect(night, hasLength(1), reason: '$lang');
      expect(night.single.moment, TextMoment.morning);
    }
  });

  test('every named text names the trackers; a positive fact also says its number', () {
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
    for (final s in [for (final x in [...fr.named, ...fr.generic]) ...[x.one, x.many], fr.lastMessage]) {
      expect(tu.hasMatch(s), isFalse, reason: s);
    }
    final forbidden = RegExp(r'oubli|ne cassez|manquez|dernière chance|série|premium|forgot|miss you|streak|last chance|don.t break|忘|连续|連續|会员|會員', caseSensitive: false);
    for (final lang in Language.values) {
      final t = reminderTexts(lang);
      for (final s in [for (final x in [...t.named, ...t.generic]) ...[x.one, x.many], t.lastMessage]) {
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

  test('the names line keeps to a width a folded notification shows; a Chinese character counts double', () {
    expect(namesLine(['Méditation du matin', 'Lecture du soir'], Language.fr), 'Méditation du matin + 1', reason: 'two do not fit: one, then + 1');
    expect(namesLine(['Méditation du matin', 'Lecture', 'Eau'], Language.fr), 'Méditation du matin + 2');
    expect(namesLine(['Un très long nom de tracker qui déborde'], Language.fr), 'Un très long nom de tra…');
    expect(namesLine(['Un très long nom de tracker qui déborde', 'Eau'], Language.fr), 'Un très long nom de… + 1');
    expect(namesLine(['睡眠时间记录', '每日心情'], Language.zhCN), '睡眠时间记录和每日心情', reason: '11 characters, 22 wide: fits');
    expect(namesLine(['睡眠时间记录本', '每日心情记录'], Language.zhCN), '睡眠时间记录本 + 1');
    for (final names in [['A' * 40], ['A' * 40, 'B' * 40, 'C'], ['长' * 30, '短']]) {
      expect(lineWidth(namesLine(names, Language.fr)), lessThanOrEqualTo(namesWidth), reason: '$names');
    }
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
