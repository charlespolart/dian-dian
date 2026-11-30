import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/invitation.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/year_cells.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/screens/identity_flow.dart';
import 'package:dian_dian/services/audio_service.dart';

import 'helpers.dart';

/// The invitation to create an account (chantier 9, lot 3, case 11).
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('after the 3rd coloured day, then the 7th; each once (the server remembers which were shown)', () {
    expect(invitationThreshold(coloredDays: 2, shown: 0), isNull);
    expect(invitationThreshold(coloredDays: 3, shown: 0), 3);
    expect(invitationThreshold(coloredDays: 6, shown: 3), isNull);
    expect(invitationThreshold(coloredDays: 7, shown: 3), 7);
    expect(invitationThreshold(coloredDays: 12, shown: 0), 7, reason: 'both passed: one invitation, the later one');
    expect(invitationThreshold(coloredDays: 40, shown: 7), isNull);
  });

  test('never over another screen: only on the list or a tracker, with nothing open above (review, I5)', () {
    expect(invitationMayShow(somethingAbove: false, onMainScreen: true), isTrue);
    expect(invitationMayShow(somethingAbove: true, onMainScreen: true), isFalse, reason: 'a dialog, the settings, a pushed screen');
    expect(invitationMayShow(somethingAbove: false, onMainScreen: false), isFalse, reason: 'the settings, the stats, the first tracker');
  });

  test('a coloured day is a date with at least one point, all trackers and years together', () {
    CellModel cell(String page, int year, int day) => CellModel(pageId: page, year: year, month: 1, day: day, color: '#AAAAAA', updatedAt: '');
    final cells = CellsProvider(audio: AudioService.silent())
      ..applyCopy({
        'a': {2025: YearCells.fromList('a', 2025, [cell('a', 2025, 1)]), 2026: YearCells.fromList('a', 2026, [cell('a', 2026, 1), cell('a', 2026, 2)])},
        'b': {2026: YearCells.fromList('b', 2026, [cell('b', 2026, 2)])},
      });
    expect(cells.coloredDays, 3, reason: 'the 2nd of January 2026 counts once');
  });

  testWidgets('the screen: its sentence, the identity buttons, « Plus tard »', (tester) async {
    phone(tester);
    ignoreOverflowUnderTestFont(tester);
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    var later = 0;
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: lang,
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => IdentityFlowScreen(
                  door: IdentityDoor.create,
                  intro: lang.t('invite.message'),
                  onLater: () => later++,
                  onExists: (_, _) async {},
                ),
              ));
            },
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Créez votre compte pour retrouver vos points si vous changez de téléphone'), findsOneWidget);
    expect(find.text('Continuer avec un e-mail'), findsOneWidget);
    await tester.tap(find.text('Plus tard'));
    await tester.pumpAndSettle();
    expect(later, 1);
    expect(find.text('open'), findsOneWidget);
  });
}
