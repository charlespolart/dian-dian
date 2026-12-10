import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/services/ad_service.dart';
import 'package:dian_dian/widgets/ad_banner.dart';
import 'package:dian_dian/widgets/undo_delete_bar.dart';

void main() {
  // The real tree: the bar is a sibling of the stage in the shell's Stack,
  // under MaterialApp and the app's providers, under no Scaffold.
  Widget host(LanguageProvider lang) => ChangeNotifierProvider.value(
        value: lang,
        child: MaterialApp(
          home: Stack(children: [
            Positioned(
              left: 16,
              right: 16,
              bottom: 24,
              child: UndoDeleteBar(pageName: 'Mood', onUndo: () {}, duration: const Duration(seconds: 8)),
            ),
          ]),
        ),
      );

  // The bar shows over the list for 8 seconds after a deletion: it must not
  // cover the ad banner (nor its close button), pinned above the system bar,
  // nor the + button at the list's bottom right.
  testWidgets('the undo bar sits above the system bar and the banner, and ends left of the + button', (tester) async {
    addTearDown(AdService().enable);
    AdService().enable();
    late BuildContext context;
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(viewPadding: EdgeInsets.only(bottom: 48)),
      child: Builder(builder: (c) {
        context = c;
        return const SizedBox();
      }),
    ));
    expect(UndoDeleteBar.bottomOffset(context, premium: false), 48 + AdBannerWidget.reservedHeight(premium: false) + 24);
    expect(UndoDeleteBar.bottomOffset(context, premium: true), 48 + 24);
    // The + button: 16 from the right edge, 48 wide.
    expect(UndoDeleteBar.rightInset, greaterThanOrEqualTo(16 + 48 + 8));
  });

  testWidgets('the undo bar never inherits the MaterialApp fallback style (the yellow double underline)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(host(LanguageProvider()));
    await tester.pump();
    final riches = tester.widgetList<RichText>(find.descendant(of: find.byType(UndoDeleteBar), matching: find.byType(RichText)));
    expect(riches.length, 2, reason: 'the label and the Undo button');
    for (final rich in riches) {
      final style = rich.text.style!;
      expect(style.decoration, TextDecoration.none, reason: rich.text.toPlainText());
      expect(style.debugLabel ?? '', isNot(contains('fallback')));
    }
  });

  testWidgets('the label and the button come from the translations, in the app\'s language', (tester) async {
    SharedPreferences.setMockInitialValues({'app_language': 'fr'});
    await tester.pumpWidget(host(LanguageProvider()));
    await tester.pump();
    expect(find.text('«\u00A0Mood\u00A0» supprimé'), findsOneWidget);
    expect(find.text('Annuler'), findsOneWidget);
    expect(find.text('Undo'), findsNothing);
  });

  test('every language has the bar\'s two keys', () {
    for (final lang in Language.values) {
      expect(LanguageProvider.translationFor(lang, 'tracker.deleted'), contains('{name}'), reason: lang.name);
      expect(LanguageProvider.translationFor(lang, 'common.undo'), isNotNull, reason: lang.name);
    }
  });

  testWidgets('the bar is no taller than UndoDeleteBar.height (the sync toast stacks above it)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(host(LanguageProvider()));
    await tester.pump();
    expect(tester.getSize(find.byType(UndoDeleteBar)).height, lessThanOrEqualTo(UndoDeleteBar.height));
  });
}
