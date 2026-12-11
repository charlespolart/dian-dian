import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/widgets/app_dialog.dart';
import 'package:dian_dian/widgets/create_tracker_dialog.dart';
import 'package:dian_dian/widgets/dashed_border.dart';
import 'package:dian_dian/widgets/press_scale.dart';
import 'package:dian_dian/widgets/tracker_setting_choices.dart';

import 'helpers.dart';

// Chantier 5, lot 1, task 6: creating a tracker — from a template's sheet,
// or one's own with the cadence question.

class CreateHarness {
  final sink = RecordingSink();
  final events = <String>[];
  late final PagesProvider pages;
  late final Widget widget;
  NewTracker? result;
  bool closed = false;

  CreateHarness({Language? language}) {
    pages = PagesProvider(audio: AudioService.silent(), sink: sink)..applyBootstrap([]);
    final lang = LanguageProvider();
    if (language != null) lang.setLang(language);
    widget = MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: lang),
        ChangeNotifierProvider.value(value: pages),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await CreateTrackerDialog.show(context, track: events.add);
              closed = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
  }

  Map<String, dynamic> get created => sink.log.single[1] as Map<String, dynamic>;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<CreateHarness> open(WidgetTester tester, {Language? language}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final h = CreateHarness(language: language);
    await tester.pumpWidget(h.widget);
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  testWidgets('the nine templates are offered as chips', (tester) async {
    await open(tester);
    expect(find.text('Start from a template'), findsOneWidget);
    for (final name in ['Mood', 'Sleep', 'Exercise', 'Reading', 'Habits', 'Cycle', 'Study', 'Spending', 'Emotions']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text('Or your own tracker'), findsOneWidget);
  });

  testWidgets('a template opens its sheet; « Create » without touching anything makes it with its settings, and opens it', (tester) async {
    final h = await open(tester);
    await tapText(tester, 'Cycle');
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Cycle', reason: 'its name, editable');
    for (final text in ['Heavy', 'Medium', 'Light', 'TOP', 'BOTTOM', 'Not medical advice, not contraception.', 'Estimate the next periods',
        'Morning 9:00 am, evening 8:30 pm (in Settings › Reminders)', '‹ Templates']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue, reason: 'on for Cycle');
    await tapText(tester, 'Create');
    expect([h.closed, h.sink.log], [isFalse, isEmpty], reason: 'Cycle asks its consent first (open points)');
    expect(find.text('Health data'), findsOneWidget);
    await tester.tap(find.byKey(const Key('healthConsent.accept')));
    await tester.pumpAndSettle();
    expect(h.closed, isTrue);
    expect(h.created['healthConsent'], true);
    expect(h.result!.legends, hasLength(3), reason: 'a template opens the tracker with its legend');
    expect({for (final k in ['title', 'cadence', 'scale', 'reminder', 'template', 'templateForm', 'estimate']) k: h.created[k]},
        {'title': 'Cycle', 'cadence': 'occasional', 'scale': true, 'reminder': 'none', 'template': 'cycle', 'templateForm': 'new', 'estimate': true});
    expect((h.created['legends'] as List).map((l) => l['templateSlot']), [0, 1, 2]);
    expect(h.events, isEmpty, reason: 'a template is counted by the server, without the account');
  });

  testWidgets('Habits names one habit: the name starts empty and asks which one; « Create » waits for it (Charles, 2026-12-11)', (tester) async {
    final h = await open(tester);
    await tapText(tester, 'Habits');
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '', reason: '« Habits » tracks nothing in particular');
    expect(field.decoration!.hintText, 'Which habit? e.g. Meditate');
    expect(field.focusNode?.hasFocus ?? field.autofocus, isTrue, reason: 'the keyboard opens on the question');
    expect(find.text('One habit per tracker: give it its name. “Rest” is a day off on purpose.'), findsOneWidget);
    await tapText(tester, 'Create');
    expect([h.closed, h.sink.log], [isFalse, isEmpty], reason: 'nothing made without a name');
    await tester.enterText(find.byType(TextField), 'Meditate');
    await tester.pump();
    await tapText(tester, 'Create');
    expect([h.created['title'], h.created['template']], ['Meditate', 'habits']);
  });

  testWidgets('Habits in French: « Quelle habitude ? »', (tester) async {
    await open(tester, language: Language.fr);
    await tapText(tester, 'Habitudes');
    expect(tester.widget<TextField>(find.byType(TextField)).decoration!.hintText, 'Quelle habitude\u00A0? ex.\u00A0: Méditer');
  });

  testWidgets('on a template\'s sheet: renamed, « Only when it happens » puts the reminder to No', (tester) async {
    final h = await open(tester);
    await tapText(tester, 'Exercise');
    expect(find.text('APART'), findsNWidgets(2), reason: 'Rest and Sick');
    await tester.enterText(find.byType(TextField), 'Running');
    await tapText(tester, 'Only when it happens');
    await tapText(tester, 'Create');
    expect([h.created['title'], h.created['cadence'], h.created['reminder'], h.created['template']], ['Running', 'occasional', 'none', 'exercise']);
  });

  testWidgets('back to « Every day » on a template\'s sheet brings its reminder back (Charles, 2026-12-10)', (tester) async {
    final h = await open(tester);
    await tapText(tester, 'Sleep');
    await tapText(tester, 'Only when it happens');
    await tapText(tester, 'Every day');
    await tapText(tester, 'Create');
    expect([h.created['cadence'], h.created['reminder']], ['daily', 'morning'], reason: 'Sleep reminds in the morning');
  });

  testWidgets('a reminder chosen while « Only the days it happens » stays when back to « Every day »', (tester) async {
    final h = await open(tester);
    await tapText(tester, 'Mood');
    await tapText(tester, 'Only when it happens');
    await tapText(tester, 'No');
    await tapText(tester, 'Every day');
    await tapText(tester, 'Create');
    expect([h.created['cadence'], h.created['reminder']], ['daily', 'none']);
  });

  testWidgets('the reminder of a template\'s sheet can be changed', (tester) async {
    final h = await open(tester);
    await tapText(tester, 'Mood');
    await tapText(tester, 'Morning');
    await tapText(tester, 'Create');
    expect(h.created['reminder'], 'morning');
  });

  testWidgets('« ‹ Templates » goes back to the chips', (tester) async {
    final h = await open(tester);
    await tapText(tester, 'Sleep');
    expect(find.text('Rounded to the nearest hour. Colour the day you wake up.'.replaceAll('Colour', 'Color')), findsOneWidget);
    await tapText(tester, '‹ Templates');
    expect(find.text('Start from a template'), findsOneWidget);
    expect(h.sink.log, isEmpty);
  });

  testWidgets('one\'s own tracker: the question comes with the name, nothing chosen; « Create » waits for an answer', (tester) async {
    final h = await open(tester);
    expect(find.text('You will color it…'), findsNothing, reason: 'no name yet');
    await tester.enterText(find.byType(TextField), 'Pill');
    await tester.pumpAndSettle();
    expect(find.text('You will color it…'), findsOneWidget);
    expect(find.text('Every day, even the days without'), findsOneWidget);
    expect(find.text('An empty day = not noted yet · reminder in the evening'), findsOneWidget);
    expect(find.text('An empty day = nothing that day · no reminder'), findsOneWidget);
    expect(find.text('You can change this anytime in the tracker\'s settings.'), findsOneWidget);
    await tapText(tester, 'Create');
    expect([h.closed, h.sink.log], [false, isEmpty], reason: 'no answer yet');
    await tapText(tester, 'Only the days it happens');
    await tapText(tester, 'Create');
    expect(h.result!.legends, isEmpty, reason: 'one\'s own opens without a legend: its tip shows where they are made');
    expect(h.created, {'id': h.result!.page.id, 'title': 'Pill', 'cadence': 'occasional', 'reminder': 'none'});
    expect(h.events, ['tracker_created.custom.occasional']);
  });

  testWidgets('a name that is a template\'s, in any language and case, is proposed under the field; it can be ignored', (tester) async {
    final h = await open(tester);
    await tester.enterText(find.byType(TextField), 'sport');
    await tester.pumpAndSettle();
    expect(find.text('"Exercise" is also a template (Workout, A little, Rest, Sick).'), findsOneWidget);
    await tapText(tester, 'Every day, even the days without');
    await tapText(tester, 'Create');
    expect([h.created['title'], h.created['template'], h.created['cadence']], ['sport', null, 'daily'], reason: 'kept as one\'s own');
    expect(h.events, ['tracker_created.custom.daily']);
  });

  testWidgets('« TAKE » opens the proposed template\'s sheet', (tester) async {
    await open(tester, language: Language.fr);
    await tester.enterText(find.byType(TextField), 'HUMEUR');
    await tester.pumpAndSettle();
    expect(find.text('«\u00A0Humeur\u00A0» est aussi un modèle (Génial, Super, Bien, Bof, Mou).'), findsOneWidget);
    // A finger's target (Apple: 44 pt), not the height of its words.
    expect(tester.getSize(find.ancestor(of: find.text('PRENDRE'), matching: find.byType(PressScale)).first).height, greaterThanOrEqualTo(44));
    await tapText(tester, 'PRENDRE');
    expect(find.text('‹ Modèles'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Humeur');
  });

  testWidgets('on a sheet, the cadence\'s hint says nothing of the reminder: its own row says it (final review, M3)', (tester) async {
    await open(tester);
    await tapText(tester, 'Sleep');
    expect(find.text('Empty day = not noted yet'), findsOneWidget);
    await tapText(tester, 'Only when it happens');
    expect(find.text('Empty day = nothing that day'), findsOneWidget);
    expect(find.textContaining('reminder in the'), findsNothing, reason: 'Sleep reminds in the morning');
  });

  testWidgets('the buttons stay in view, under the body that scrolls, on both views (final review, M2)', (tester) async {
    await open(tester);
    Finder scrolled(String text) => find.ancestor(of: find.text(text), matching: find.byType(SingleChildScrollView));
    expect(scrolled('Create'), findsNothing);
    expect(scrolled('Cancel'), findsNothing);
    await tapText(tester, 'Cycle');
    expect(scrolled('Create'), findsNothing);
    expect(scrolled('‹ Templates'), findsNothing);
  });

  testWidgets('« Cancel » makes nothing', (tester) async {
    final h = await open(tester);
    await tapText(tester, 'Cancel');
    expect([h.closed, h.result, h.sink.log], [true, null, isEmpty]);
  });

  testWidgets('lot 2: a template\'s sheet says what its stats are', (tester) async {
    await open(tester);
    await tapText(tester, 'Sleep');
    expect(find.textContaining('Its stats: '), findsOneWidget);
  });

  testWidgets('lot 2, after the review: Cycle\'s stats line speaks of an estimate only while its switch is on', (tester) async {
    await open(tester);
    await tapText(tester, 'Cycle');
    expect(find.textContaining('an estimate of the next one'), findsOneWidget);
    await tester.ensureVisible(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(find.textContaining('Its stats: '), findsOneWidget);
    expect(find.textContaining('an estimate of the next one'), findsNothing);
  });

  // Open points, 2026-12-08: the consent before a Cycle tracker.
  testWidgets('Cycle: « Cancel » on the consent makes nothing — the sheet stays as it was, and « Create » asks again', (tester) async {
    final h = await open(tester);
    await tapText(tester, 'Cycle');
    await tester.enterText(find.byType(TextField), 'Règles');
    await tapText(tester, 'Only when it happens');
    await tapText(tester, 'Create');
    await tester.tap(find.byKey(const Key('healthConsent.cancel')));
    await tester.pumpAndSettle();
    expect([h.closed, h.sink.log, find.text('Health data').evaluate().isEmpty], [isFalse, isEmpty, isTrue]);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Règles');
    expect(find.text('Estimate the next periods'), findsOneWidget, reason: 'still the sheet, as it was');
    await tapText(tester, 'Create');
    expect(find.text('Health data'), findsOneWidget);
    await tester.tap(find.byKey(const Key('healthConsent.accept')));
    await tester.pumpAndSettle();
    expect([h.created['title'], h.created['healthConsent']], ['Règles', true]);
  });

  testWidgets('no other template asks: Sleep is made at once, without a consent', (tester) async {
    final h = await open(tester);
    await tapText(tester, 'Sleep');
    await tapText(tester, 'Create');
    expect([h.closed, find.text('Health data').evaluate().isEmpty, h.created.containsKey('healthConsent')], [isTrue, isTrue, isFalse]);
  });

  // --- The mockups of 2026-11-24 (histoires 1, 3, 4 and 6): parity pass ---

  group('as the mockups draw it', () {
    double top(WidgetTester tester, String text) => tester.getTopLeft(find.text(text).first).dy;

    testWidgets('the chips: a template\'s three dots before its name', (tester) async {
      await open(tester);
      final chip = find.ancestor(of: find.text('Sleep'), matching: find.byType(PressScale)).first;
      final dots = find.descendant(of: chip, matching: find.byKey(const Key('create.chip.dot')));
      expect(dots, findsNWidgets(3));
      expect(tester.getTopLeft(dots.last).dx, lessThan(tester.getTopLeft(find.text('Sleep')).dx));
    });

    testWidgets('a dashed line between the templates and one\'s own; « Create » without a « + », faded until it can create', (tester) async {
      await open(tester, language: Language.fr);
      final line = find.byKey(const Key('create.separator'));
      expect(line, findsOneWidget);
      expect(top(tester, 'Émotions'), lessThan(tester.getTopLeft(line).dy));
      expect(tester.getTopLeft(line).dy, lessThan(top(tester, 'Ou un tracker perso')));
      expect(find.text('Créer'), findsOneWidget);
      expect(find.text('+ Créer'), findsNothing);
      double fade() => tester.widget<Opacity>(find.ancestor(of: find.text('Créer'), matching: find.byType(Opacity)).first).opacity;
      expect(fade(), lessThan(1));
      await tester.enterText(find.byType(TextField), 'Piano');
      await tester.pumpAndSettle();
      await tapText(tester, 'Tous les jours, même les jours sans');
      expect(fade(), 1);
    });

    testWidgets('a name that is a template\'s: the proposal in a dashed frame, « PRENDRE » at its end', (tester) async {
      await open(tester, language: Language.fr);
      await tester.enterText(find.byType(TextField), 'sport');
      await tester.pumpAndSettle();
      const proposal = '«\u00A0Sport\u00A0» est aussi un modèle (Séance, Un peu, Repos, Malade).';
      expect(find.ancestor(of: find.text(proposal), matching: find.byType(DashedBorder)), findsOneWidget);
      expect(find.ancestor(of: find.text('PRENDRE'), matching: find.byType(DashedBorder)), findsOneWidget);
    });

    testWidgets('one\'s own: each answer has its round mark, filled once chosen', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'Pill');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('choice.radio')), findsNWidgets(2));
      expect(find.byKey(const Key('choice.radio.on')), findsNothing);
      await tapText(tester, 'Only the days it happens');
      expect(find.byKey(const Key('choice.radio.on')), findsOneWidget);
    });

    testWidgets('a template\'s sheet: « Modèle · Sommeil », its labelled parts in the mockup\'s order, the stats box after the reminder', (tester) async {
      await open(tester, language: Language.fr);
      await tapText(tester, 'Sommeil');
      final order = [
        'Modèle · Sommeil', 'Nom', 'Légende, prête', '9 h et +', '5 h et −', "Arrondi à l'heure la plus proche. On colorie le jour du réveil.",
        'Vous le coloriez…', 'Rappel', 'Matin 9 h 00, soir 20 h 30 (dans Réglages › Rappels)',
      ];
      for (final t in order) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      final ys = [for (final t in order) top(tester, t)];
      expect(ys, [...ys]..sort(), reason: 'top to bottom: $order');
      expect(tester.getTopLeft(find.byKey(const Key('sheet.stats'))).dy, greaterThan(top(tester, 'Matin 9 h 00, soir 20 h 30 (dans Réglages › Rappels)')));
      expect(tester.getTopLeft(find.byType(TextField)).dy, greaterThan(top(tester, 'Nom')));
      expect(tester.getTopLeft(find.byType(TextField)).dy, lessThan(top(tester, 'Légende, prête')));
      expect(find.text('‹ Modèles'), findsOneWidget);
      expect(find.text('Créer'), findsOneWidget);
    });

    testWidgets('a template\'s sheet: HAUT and BAS are words at the line\'s end, the colours parted by dashed lines', (tester) async {
      await open(tester, language: Language.fr);
      await tapText(tester, 'Sommeil');
      expect(find.ancestor(of: find.text('HAUT'), matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).border != null)),
          findsNothing, reason: 'no frame around the marker');
      expect(find.byKey(const Key('legendPreview.rule')), findsNWidgets(5));
    });

    testWidgets('a template\'s sheet: the cadence as two short buttons side by side, what an empty day means under them', (tester) async {
      await open(tester, language: Language.fr);
      await tapText(tester, 'Sommeil');
      double segment(String t) => tester.getTopLeft(find.ancestor(of: find.text(t), matching: find.byType(ChoiceSegment))).dy;
      expect(segment('Tous les jours'), segment('Seulement quand ça arrive'));
      expect(tester.getTopLeft(find.text('Tous les jours')).dx, lessThan(tester.getTopLeft(find.text('Seulement quand ça arrive')).dx));
      expect(find.text('Case vide = pas encore noté'), findsOneWidget);
      expect(find.text('Case vide = rien ce jour-là'), findsNothing);
      expect(top(tester, 'Case vide = pas encore noté'), greaterThan(top(tester, 'Tous les jours')));
      await tapText(tester, 'Seulement quand ça arrive');
      expect(find.text('Case vide = rien ce jour-là'), findsOneWidget);
      expect(find.text('Case vide = pas encore noté'), findsNothing);
    });
  });

  // Charles, 2026-12-10, on his iPhone: the name typed, the question under it
  // was out of sight behind the keyboard, and « Create » did nothing.
  group('the question of the rhythm, keyboard up', () {
    const pick = 'Choose one of the two answers to create the tracker.';

    Future<CreateHarness> openOnIphone(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1179, 2556); // iPhone 16 Pro
      tester.view.devicePixelRatio = 3;
      tester.view.viewPadding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
      tester.view.padding = const FakeViewPadding(top: 62 * 3, bottom: 34 * 3);
      addTearDown(tester.view.reset);
      final h = CreateHarness();
      await tester.pumpWidget(h.widget);
      await tester.pump();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 3); // the keyboard
      await tester.pumpAndSettle();
      return h;
    }

    bool inView(WidgetTester tester, Finder f) {
      final viewport = tester.getRect(find.descendant(of: find.byType(AppDialog), matching: find.byType(Scrollable)).first);
      final r = tester.getRect(f);
      return r.top >= viewport.top - 0.5 && r.bottom <= viewport.bottom + 0.5;
    }

    testWidgets('a name typed: the question scrolls into view', (tester) async {
      await openOnIphone(tester);
      await tester.enterText(find.byType(TextField), 'Piano');
      await tester.pumpAndSettle();
      expect(inView(tester, find.text('Only the days it happens')), isTrue);
    });

    testWidgets('« Create » without an answer: the keyboard closes, a line asks for one, in view; answered, it goes', (tester) async {
      final h = await openOnIphone(tester);
      await tester.enterText(find.byType(TextField), 'Piano');
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(h.closed, isFalse);
      expect(tester.testTextInput.isVisible, isFalse, reason: 'the keyboard out of the way');
      expect(find.text(pick), findsOneWidget);
      expect(inView(tester, find.text(pick)), isTrue);
      await tester.tap(find.text('Every day, even the days without'));
      await tester.pumpAndSettle();
      expect(find.text(pick), findsNothing, reason: 'answered');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect([h.closed, h.created['title'], h.created['cadence']], [isTrue, 'Piano', 'daily']);
    });

    testWidgets('the keyboard\'s ✓ without an answer does the same', (tester) async {
      final h = await openOnIphone(tester);
      await tester.enterText(find.byType(TextField), 'Piano');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect([h.closed, tester.testTextInput.isVisible], [isFalse, isFalse]);
      expect(find.text(pick), findsOneWidget);
    });

    testWidgets('« Create » without a name: the field takes the keyboard', (tester) async {
      final h = await openOnIphone(tester);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect([h.closed, tester.testTextInput.isVisible], [isFalse, isTrue]);
      expect(find.text(pick), findsNothing);
    });
  });
}
