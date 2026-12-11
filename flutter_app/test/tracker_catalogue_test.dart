import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/tracker_catalogue.dart';
import 'package:dian_dian/data/tracker_catalogue_data.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/providers/language_provider.dart';

/// The nine templates of chantier 5 (spec « Les modèles »), the same on the
/// phone and on the server, which recognises existing trackers with them.
void main() {
  test('the phone and the server have the same catalogue', () {
    final server = jsonDecode(File('../backend/src/lib/trackerTemplates.json').readAsStringSync());
    expect(jsonDecode(jsonEncode(trackerCatalogueData)), server);
  });

  test('nine templates, their ids fixed once', () {
    expect(trackerTemplates.map((t) => t.id), ['mood', 'sleep', 'exercise', 'reading', 'habits', 'cycle', 'study', 'spending', 'emotions']);
  });

  test('each template says how it is coloured, whether it is a scale, its reminder, its estimate', () {
    final sleep = templateById('sleep')!;
    expect([sleep.cadence, sleep.scale, sleep.reminder, sleep.estimate], [Cadence.daily, true, Reminder.morning, false]);
    final cycle = templateById('cycle')!;
    expect([cycle.cadence, cycle.scale, cycle.reminder, cycle.estimate], [Cadence.occasional, true, Reminder.none, true]);
    expect(templateById('emotions')!.scale, isFalse);
  });

  test('the new labels, top to bottom, and the old form of the four that changed', () {
    expect(templateById('sleep')!.form(TemplateForm.fresh).map((l) => l.label(Language.fr)), ['9 h et +', '8 h', '7 h', '6 h', '5 h et −']);
    expect(templateById('sleep')!.form(TemplateForm.old).map((l) => l.label(Language.fr)), ['8 h+', '7–8 h', '6–7 h', '5–6 h', '< 5 h']);
    final sport = templateById('exercise')!;
    expect(sport.form(TemplateForm.fresh).map((l) => l.label(Language.fr)), ['Séance', 'Un peu', 'Repos', 'Malade']);
    expect(sport.form(TemplateForm.fresh).map((l) => l.color), ['#51CF66', '#8CE99A', '#74C0FC', '#FFA8A8']);
    expect([for (final l in sport.form(TemplateForm.fresh)) if (!l.inScale) l.label(Language.fr)], ['Repos', 'Malade'], reason: 'apart');
    expect([for (final l in sport.form(TemplateForm.fresh)) if (l.nothing) l.label(Language.fr)], ['Repos'], reason: 'the « nothing » colour');
    expect(sport.form(TemplateForm.old).length, 5);
    expect(templateById('habits')!.form(TemplateForm.fresh).map((l) => l.label(Language.fr)), ['Fait', 'À moitié', 'Repos', 'Raté']);
    expect(templateById('mood')!.hasOldForm, isFalse, reason: 'Mood did not change');
  });

  // The mockups of 2026-11-24 (planche « Les neuf modèles »): a scale in one
  // hue, light to dark; Émotions' Fatigue a pale blue, Tristesse a violet.
  test('the new templates\' colours are the mockups\': Cycle reds, Études violets, Dépenses greens', () {
    List<String> colors(String id) => [for (final l in templateById(id)!.form(TemplateForm.fresh)) l.color];
    expect(colors('cycle'), ['#C92A2A', '#FA5252', '#FFA8A8']);
    expect(colors('study'), ['#5F3DC4', '#7950F2', '#9775FA', '#B197FC', '#E5DBFF']);
    expect(colors('spending'), ['#2B8A3E', '#40C057', '#69DB7C', '#B2F2BB', '#E6F7E9']);
    expect(colors('emotions'), ['#FFD43B', '#8CE99A', '#A5D8FF', '#FFA94D', '#B197FC']);
    for (final t in trackerTemplates) {
      for (final f in t.forms) {
        final cs = [for (final l in t.form(f)) l.color.toUpperCase()];
        expect(cs.toSet(), hasLength(cs.length), reason: '${t.id}: a day is one colour, never two alike');
      }
    }
  });

  test('every label in the four languages fits the server\'s limits', () {
    for (final t in trackerTemplates) {
      for (final lang in Language.values) {
        expect(t.title(lang).length, lessThanOrEqualTo(35));
        for (final form in t.forms) {
          for (final l in t.form(form)) {
            expect(l.label(lang).length, lessThanOrEqualTo(30), reason: '${t.id} ${l.label(lang)}');
          }
        }
      }
    }
  });

  test('a name typed that is a template, in any language, case and accents aside', () {
    expect(templateNamed('sport')?.id, 'exercise');
    expect(templateNamed('  ÉTUDES ')?.id, 'study');
    expect(templateNamed('etudes')?.id, 'study');
    expect(templateNamed('Sleep')?.id, 'sleep');
    expect(templateNamed('睡眠')?.id, 'sleep');
    expect(templateNamed('Pilule'), isNull);
  });

  test('the usage lines the spec writes', () {
    expect(templateById('sleep')!.usage(Language.fr), "Arrondi à l'heure la plus proche. On colorie le jour du réveil.");
    expect(templateById('cycle')!.usage(Language.fr), 'Ni avis médical, ni contraception.');
    expect(templateById('mood')!.usage(Language.fr), isNull);
  });

  test('lot 2: the values of the colours that say an amount, in minutes, for the forms that have one', () {
    List<int?> v(String id, TemplateForm f) => [for (final l in templateById(id)!.form(f)) l.value];
    expect(v('sleep', TemplateForm.fresh), [540, 480, 420, 360, 300]);
    expect(v('sleep', TemplateForm.old), [null, null, null, null, null], reason: 'the old Sommeil speaks in slices');
    expect(v('reading', TemplateForm.fresh), [60, 30, 15, 0]);
    expect(v('study', TemplateForm.fresh), [180, 120, 60, 30, 0]);
    expect(v('spending', TemplateForm.fresh).every((x) => x == null), isTrue, reason: 'no average in euros');
  });

  test('lot 2: every template says what its stats are, in the four languages', () {
    for (final t in trackerTemplates) {
      for (final l in Language.values) {
        expect(t.statsLine(l), isNotEmpty, reason: '${t.id} ${l.name}');
      }
    }
    expect(templateById('sleep')!.statsLine(Language.fr), startsWith('Ses stats\u00A0: '));
  });
}

