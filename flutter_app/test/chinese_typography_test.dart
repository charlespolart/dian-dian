import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/reminder_texts.dart';
import 'package:dian_dian/data/whats_new.dart';
import 'package:dian_dian/providers/language_provider.dart';

// Seen on the simulator (device check-list, 2026-12-10): the Simplified
// Chinese Stats page read « 「睡眠」模板 » while Settings read « “恢复购买” ».
// Simplified Chinese quotes with “ ” (GB/T 15834), Traditional with 「 」.

void main() {
  List<String> texts(Language lang) {
    final r = reminderTexts(lang);
    return [
      for (final key in LanguageProvider.keysOf(lang)) LanguageProvider.textOf(lang, key)!,
      for (final t in [...r.named, ...r.generic]) ...[t.one, t.many],
      r.lastMessage,
      for (final notes in whatsNew.values) ...?notes[lang],
    ];
  }

  test('Simplified Chinese quotes with “ ”, never 「 」', () {
    expect(texts(Language.zhCN).where((t) => t.contains('「') || t.contains('」')), isEmpty);
  });

  test('Traditional Chinese quotes with 「 」, never “ ”', () {
    expect(texts(Language.zhTW).where((t) => t.contains('“') || t.contains('”')), isEmpty);
  });
}
