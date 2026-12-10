import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/first_tracker_templates.dart';
import 'package:dian_dian/data/tracker_catalogue.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/providers/language_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // Charles, 2026-12-10, from the first trackers made in prod since 1.4.0:
  // Study (typed by hand in « Other… ») replaces Habits, the tiles in the
  // order people pick them; Cycle stays in « + » (its consent window would
  // be the first gesture's).
  test('six tiles: five templates of the catalogue in the order people pick them, Study instead of Habits, and « Other… »', () {
    expect(firstTrackerTemplates.map((t) => t.id), ['mood', 'study', 'sleep', 'reading', 'exercise', 'other']);
    for (final t in firstTrackerTemplates.where((t) => !t.customTitle)) {
      final template = templateById(t.id)!;
      expect(t.template, same(template));
      expect(t.colors, [for (final l in template.form(TemplateForm.fresh)) l.color], reason: t.id);
      expect(t.settings.template, t.id);
      expect([t.settings.cadence, t.settings.scale, t.settings.reminder, t.settings.templateForm], [template.cadence, template.scale, template.reminder, TemplateForm.fresh]);
    }
    expect(firstTrackerTemplates.where((t) => t.customTitle).single.id, 'other');
  });

  // Charles, 2026-12-10: Yes / A little / No by default read as « chelou »;
  // the colours are made on the screen, one per answer.
  test('« Other… »: no colours of its own (made on the screen), every day, its order not set, reminded in the evening, no template', () {
    final other = firstTrackerTemplates.last;
    expect(other.template, isNull);
    expect(other.colors, isEmpty);
    expect(other.legends(LanguageProvider()), isEmpty);
    expect([other.settings.cadence, other.settings.scale, other.settings.reminder, other.settings.template], [Cadence.daily, null, Reminder.evening, null]);
    for (final lang in Language.values) {
      expect(LanguageProvider.translationFor(lang, other.titleKey), isNotNull, reason: '$lang');
      for (final k in ['firstTracker.colors', 'firstTracker.colorNameHint', 'firstTracker.colorsMax', 'firstTracker.colorTaken', 'legend.colorN']) {
        expect(LanguageProvider.translationFor(lang, k), isNotNull, reason: '$lang $k');
      }
      for (var i = 0; i < 3; i++) {
        expect(LanguageProvider.translationFor(lang, 'firstTracker.tpl.other.$i'), isNull, reason: '$lang: the old default answer $i is gone');
      }
    }
  });

  test('the 1.4.0 texts of the five templates are gone: the catalogue holds their old labels', () {
    for (final id in ['mood', 'sleep', 'exercise', 'reading', 'habits']) {
      expect(LanguageProvider.translationFor(Language.fr, 'firstTracker.tpl.$id.title'), isNull, reason: id);
    }
  });

  test('flow, Today and date strings exist in every language', () {
    const keys = [
      'firstTracker.title', 'firstTracker.subtitle', 'firstTracker.later', 'firstTracker.titleField',
      'firstTracker.continue', 'firstTracker.today', 'firstTracker.notToday', 'firstTracker.open',
      'firstTracker.error', 'firstTracker.retry', 'tracker.today',
    ];
    for (final lang in Language.values) {
      for (final k in keys) {
        expect(LanguageProvider.translationFor(lang, k), isNotNull, reason: '$lang $k');
      }
      for (var i = 1; i <= 7; i++) {
        expect(LanguageProvider.translationFor(lang, 'date.weekday.$i'), isNotNull, reason: '$lang weekday $i');
      }
      for (var i = 1; i <= 12; i++) {
        expect(LanguageProvider.translationFor(lang, 'date.month.$i'), isNotNull, reason: '$lang month $i');
      }
    }
  });

  test('French strings say vous, never tu', () {
    final tu = RegExp(r"\b(tu|ton|ta|tes|toi)\b", caseSensitive: false);
    for (final k in ['firstTracker.title', 'firstTracker.subtitle', 'firstTracker.error']) {
      expect(tu.hasMatch(LanguageProvider.translationFor(Language.fr, k)!), isFalse, reason: k);
    }
  });

  test('formatLongDate spells the date per language', () {
    final d = DateTime(2026, 10, 15); // a Thursday
    expect(LanguageProvider.formatLongDate(Language.fr, d), 'jeudi 15 octobre');
    expect(LanguageProvider.formatLongDate(Language.en, d), 'Thursday, October 15');
    expect(LanguageProvider.formatLongDate(Language.zhCN, d), '10月15日 星期四');
    expect(LanguageProvider.formatLongDate(Language.zhTW, d), '10月15日 星期四');
  });

  test('legends() gives the catalogue\'s labels of today, in order, with their colours', () {
    final mood = firstTrackerTemplates.first;
    final lang = LanguageProvider();
    expect(mood.legends(lang).map((l) => l.label), ['Great', 'Good', 'Okay', 'Meh', 'Low']);
    expect(mood.title(lang), 'Mood');
  });
}
