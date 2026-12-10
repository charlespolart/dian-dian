import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/widgets/top_bar.dart';

import 'helpers.dart';

// 2.0.0, device test (Charles, 2026-12-10): « Mes stats », a tracker's Stats,
// the tips notebook, « Créer mon compte » and the e-mail flow had Material's
// back — larger, another arrow, silent. One back for every screen.
void main() {
  testWidgets('the app\'s back: « < » in the pixel font, a finger\'s target, the press sound, « Retour » to a screen reader', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final semantics = tester.ensureSemantics();
    final rec = await recordingAudio();
    final lang = LanguageProvider();
    await tester.runAsync(() => lang.setLang(Language.fr));
    var backs = 0;
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider<AudioService>.value(value: rec.service), ChangeNotifierProvider.value(value: lang)],
      child: MaterialApp(home: Scaffold(body: Align(alignment: Alignment.topLeft, child: BackChevron(onTap: () => backs++)))),
    ));
    expect(find.text('<'), findsOneWidget);
    final size = tester.getSize(find.byType(BackChevron));
    expect(size.width, greaterThanOrEqualTo(44));
    expect(size.height, greaterThanOrEqualTo(44));
    expect(tester.getSemantics(find.byType(BackChevron)), isSemantics(label: 'Retour', isButton: true, hasTapAction: true));
    await tester.tap(find.byType(BackChevron));
    await tester.pumpAndSettle();
    expect(backs, 1);
    expect(rec.players.played, [SoundCue.press]);
    semantics.dispose();
  });

  testWidgets('the top bar is that back and its title', (tester) async {
    var backs = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: TopBar(onBack: () => backs++, title: 'Réglages'))));
    expect(find.byType(BackChevron), findsOneWidget);
    await tester.tap(find.byType(BackChevron));
    expect(backs, 1);
  });
}
