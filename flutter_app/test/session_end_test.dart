import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/session_dialogs.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<Object?> run(WidgetTester tester, Future<Object?> Function(BuildContext context) open) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final lang = LanguageProvider();
    await lang.setLang(Language.fr);
    Object? result;
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: lang,
      child: MaterialApp(
        home: Builder(builder: (context) => TextButton(onPressed: () async => result = await open(context), child: const Text('go'))),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    return result;
  }

  group('H10, signing out with changes waiting', () {
    testWidgets('online: the queue leaves first, then the sign-out goes ahead without a question', (tester) async {
      var flushed = false;
      await run(tester, (context) => SessionDialogs.confirmSignOut(context, flush: () async => flushed = true, pending: () => 0));
      expect(flushed, isTrue);
      expect(find.text('Rester connecté'), findsNothing);
    });

    testWidgets('offline with 3 waiting: the question of the spec; « Rester connecté » keeps the session', (tester) async {
      Future<bool> attempt(String button) async {
        bool? go;
        await run(tester, (context) async => go = await SessionDialogs.confirmSignOut(context, flush: () async => false, pending: () => 3));
        expect(find.text('3 modifications ne sont pas envoyées'), findsOneWidget);
        expect(find.text('Vous êtes hors ligne. Si vous vous déconnectez maintenant, elles seront perdues.'), findsOneWidget);
        await tester.tap(find.text(button));
        await tester.pumpAndSettle();
        return go!;
      }

      expect(await attempt('Rester connecté'), isFalse);
      expect(await attempt('Me déconnecter quand même'), isTrue);
    });

    testWidgets('offline with nothing waiting: no question', (tester) async {
      final go = await run(tester, (context) => SessionDialogs.confirmSignOut(context, flush: () async => false, pending: () => 0));
      expect(go, isTrue);
      expect(find.text('Rester connecté'), findsNothing);
    });
  });

  testWidgets('H24, case 50: the account was deleted on another device, in the spec\'s words', (tester) async {
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.accountDeleted, pending: 0));
    expect(find.text('Ce compte a été supprimé depuis un autre appareil.'), findsOneWidget);
  });

  testWidgets('H24: with the changes it leaves', (tester) async {
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.accountDeleted, pending: 2));
    expect(find.text("Ce compte a été supprimé depuis un autre appareil. Les 2 modifications faites hors ligne n'ont pas été envoyées."), findsOneWidget);
  });

  testWidgets('H25: the session was closed; the changes wait for the reconnection', (tester) async {
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.reconnect, pending: 4));
    expect(find.text('Reconnectez-vous\u00A0: vos 4 modifications en attente seront envoyées.'), findsOneWidget);
    await tester.tap(find.text('Me reconnecter'));
    await tester.pumpAndSettle();
    expect(find.text('Me reconnecter'), findsNothing);
  });

  testWidgets('a session closed with nothing waiting still says so: the welcome screen never comes back without a word (case 7)', (tester) async {
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.reconnect, pending: 0));
    expect(find.text('Votre session a été fermée'), findsOneWidget);
    expect(find.text('Reconnectez-vous pour retrouver vos trackers.'), findsOneWidget);
  });

  testWidgets('the password was changed (case 51)', (tester) async {
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.passwordChanged, pending: 0));
    expect(find.text('Le mot de passe de ce compte a changé'), findsOneWidget);
    expect(find.text('Reconnectez-vous.'), findsOneWidget);
  });

  testWidgets('the password was changed with changes waiting: they wait for the reconnection', (tester) async {
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.passwordChanged, pending: 2));
    expect(find.text('Reconnectez-vous\u00A0: vos 2 modifications en attente seront envoyées.'), findsOneWidget);
  });

  testWidgets('signed out from another device (case 52)', (tester) async {
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.revoked, pending: 0));
    expect(find.text('Vous avez été déconnecté de ce compte depuis un autre appareil.'), findsOneWidget);
  });

  testWidgets('deleted from this phone: « Vos données ont été supprimées. » (case 66)', (tester) async {
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.deletedHere, pending: 0));
    expect(find.text('Vos données ont été supprimées.'), findsOneWidget);
  });

  testWidgets('an identity given on another device (case 55, lot 3): said, « Me connecter à ce compte »', (tester) async {
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.identityAdded, pending: 0));
    expect(find.text('Ce compte a maintenant un identifiant, créé depuis un autre appareil.'), findsOneWidget);
    expect(find.text('Me connecter à ce compte'), findsOneWidget);
  });

  testWidgets('the invisible account joined an account from another device: the same words, the changes wait', (tester) async {
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.joined, pending: 2));
    expect(find.text('Ce compte a maintenant un identifiant, créé depuis un autre appareil.'), findsOneWidget);
    expect(find.text('Reconnectez-vous\u00A0: vos 2 modifications en attente seront envoyées.'), findsOneWidget);
  });

  testWidgets('case 55, its second button: « Continuer sans compte avec les trackers de cet appareil » — nobody is left at the door', (tester) async {
    var apart = 0;
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.identityAdded, pending: 0, onContinueApart: () async => apart++));
    expect(find.text('Me connecter à ce compte'), findsOneWidget);
    // As the spec lists them: signing in first, going on apart under it; a label on two lines is centred.
    const apartLabel = 'Continuer sans compte avec les trackers de cet appareil';
    expect(tester.getCenter(find.text('Me connecter à ce compte')).dy, lessThan(tester.getCenter(find.text(apartLabel)).dy));
    expect(tester.widget<Text>(find.text(apartLabel)).textAlign, TextAlign.center);
    // Two choices of equal standing (review of lot 5, M19): the second is no muted « cancel ».
    expect(tester.widget<Text>(find.text(apartLabel)).style?.color, AppColors.text);
    await tester.tap(find.text('Continuer sans compte avec les trackers de cet appareil'));
    await tester.pumpAndSettle();
    expect(apart, 1);
  });

  testWidgets('…« Me connecter à ce compte » asks nothing more: the welcome screen is there', (tester) async {
    var apart = 0;
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.joined, pending: 0, onContinueApart: () async => apart++));
    await tester.tap(find.text('Me connecter à ce compte'));
    await tester.pumpAndSettle();
    expect(apart, 0);
  });

  testWidgets('its account joined by the key into another, from another device: said once (case 55)', (tester) async {
    await run(tester, (context) => SessionDialogs.keysMerged(context));
    expect(find.text("Vos trackers ont été réunis avec ceux d'un autre de vos appareils."), findsOneWidget);
  });

  testWidgets('merged with another account (case 77): « Ce compte a été réuni avec un autre. Reconnectez-vous. »', (tester) async {
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.merged, pending: 0));
    expect(find.text('Ce compte a été réuni avec un autre.'), findsOneWidget);
    expect(find.text('Reconnectez-vous.'), findsOneWidget);
  });

  testWidgets('the account erased by the server (cases 7, 61): « Les trackers liés à cet appareil ont été effacés après 12 mois sans ouverture de l\'app. »', (tester) async {
    await run(tester, (context) => SessionDialogs.sessionEnded(context, SessionEnd.purged, pending: 0));
    expect(find.text('Les trackers liés à cet appareil ont été effacés après 12 mois sans ouverture de l\'app.'), findsOneWidget);
  });

  testWidgets('H25: signing in to another account warns that the waiting changes will be lost, and lets go back', (tester) async {
    bool? go;
    await run(tester, (context) async => go = await SessionDialogs.confirmOtherAccount(context, pending: 4));
    expect(find.text('4 modifications en attente seront perdues'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(go, isFalse);
    await run(tester, (context) async => go = await SessionDialogs.confirmOtherAccount(context, pending: 4));
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();
    expect(go, isTrue);
  });

  test('the texts exist in the four languages', () {
    for (final key in SessionDialogs.textKeys) {
      for (final lang in Language.values) {
        expect(LanguageProvider.translationFor(lang, key), isNotNull, reason: '$key in ${lang.name}');
      }
    }
  });
}
