import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/widgets/cell_editor_dialog.dart';

/// The day editor's arrows (CONFIRMATION, point 27): real days of its year only.
void main() {
  Future<void> open(WidgetTester tester, {required int month, required int day, int year = 2026}) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(create: (_) => LegendsProvider(audio: AudioService.silent())),
        ChangeNotifierProvider(create: (_) => CellsProvider(audio: AudioService.silent())),
      ],
      child: MaterialApp(home: Scaffold(body: CellEditorDialog(month: month, day: day, year: year))),
    ));
    await tester.pump();
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.text('>'));
    await tester.pump();
  }

  Future<void> previous(WidgetTester tester) async {
    await tester.tap(find.text('<'));
    await tester.pump();
  }

  testWidgets('from 28 February to 1 March, and back: never a 29th, 30th or 31st of February', (tester) async {
    await open(tester, month: 2, day: 28);
    await next(tester);
    expect(find.text('1 Mar 2026'), findsOneWidget);
    await previous(tester);
    expect(find.text('28 Feb 2026'), findsOneWidget);
  });

  testWidgets('30 April is followed by 1 May', (tester) async {
    await open(tester, month: 4, day: 30);
    await next(tester);
    expect(find.text('1 May 2026'), findsOneWidget);
  });

  testWidgets('31 December is followed by 1 January of the next year (chantier 7)', (tester) async {
    await open(tester, month: 12, day: 31);
    await next(tester);
    expect(find.text('1 Jan 2027'), findsOneWidget);
  });

  testWidgets('1 January is preceded by 31 December of the year before (chantier 7)', (tester) async {
    await open(tester, month: 1, day: 1);
    await previous(tester);
    expect(find.text('31 Dec 2025'), findsOneWidget);
  });
}
