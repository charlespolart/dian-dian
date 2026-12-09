// The real app on a simulator or a phone against a RUNNING local backend on
// :3001 — « J'ai déjà un compte » (chantier 9, lot 3). Run (backend up,
// simulator booted, an account to join seeded):
//   cd backend && npx tsx scripts/seed-join-account.ts   # prints the --dart-define arguments
//   cd flutter_app && flutter test integration_test/join_app_test.dart -d <device id> <those arguments>
// Starts without an account, makes the first tracker with today's day,
// then from the settings proves the seeded address by its code: « Ce compte
// existe déjà » says what each side holds, « Continuer » joins, the phone
// lands on the account with both trackers. Deletes the account at the end.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

import 'package:dian_dian/main.dart' as app;
import 'package:dian_dian/providers/auth_provider.dart';

Future<void> settleFor(WidgetTester tester, Duration total) async {
  final end = DateTime.now().add(total);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> waitFor(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 20)}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) {
      final shown = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? t.textSpan?.toPlainText()).toList();
      throw TestFailure('not found in time: $finder\nOn screen: $shown');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('« I already have an account »: the address and its code, « This account already exists », the phone lands on it', (tester) async {
    const email = String.fromEnvironment('JOIN_EMAIL');
    const code = String.fromEnvironment('JOIN_CODE');
    expect(email, isNotEmpty, reason: 'run with the --dart-define printed by backend/scripts/seed-join-account.ts');

    app.main();
    await waitFor(tester, find.text('Continue without an account'));
    await tester.tap(find.text('Continue without an account'));
    await waitFor(tester, find.text('Mood'), timeout: const Duration(seconds: 30));
    await tester.tap(find.text('Mood'));
    await waitFor(tester, find.text('Great'));
    await tester.tap(find.text('Great'));
    await waitFor(tester, find.text('Open my tracker'));
    await tester.tap(find.text('Open my tracker'));
    await waitFor(tester, find.text('<'));
    // The first coloured day brings the reminders' proposal (chantier 4).
    await waitFor(tester, find.text('Not now'));
    await tester.tap(find.text('Not now'));
    await settleFor(tester, const Duration(seconds: 2)); // the tracker has opened, the proposal gone
    await tester.tap(find.text('<').first); // back to the list (the other one is the month's)
    await waitFor(tester, find.byKey(const ValueKey('pageList.settings')));
    await settleFor(tester, const Duration(seconds: 2)); // the list has slid in
    await tester.tap(find.byKey(const ValueKey('pageList.settings')));
    await waitFor(tester, find.text('I already have an account'));
    await settleFor(tester, const Duration(seconds: 2)); // the settings have slid in
    await tester.ensureVisible(find.text('I already have an account'));
    await tester.tap(find.text('I already have an account'));

    await waitFor(tester, find.text('Continue with email'));
    await settleFor(tester, const Duration(seconds: 1)); // it has arrived
    await tester.tap(find.text('Continue with email'));
    await waitFor(tester, find.byKey(const ValueKey('prompt.field')));
    await settleFor(tester, const Duration(seconds: 1)); // it has arrived
    await tester.enterText(find.byKey(const ValueKey('prompt.field')), email);
    await tester.tap(find.text('Continue').last);
    await waitFor(tester, find.byKey(const ValueKey('code.field')));
    await settleFor(tester, const Duration(seconds: 1)); // it has arrived
    await tester.enterText(find.byKey(const ValueKey('code.field')), code);
    await tester.tap(find.text('Continue').last);

    await waitFor(tester, find.text('This account already exists'));
    await settleFor(tester, const Duration(seconds: 1)); // it has arrived
    expect(find.text('On this phone'), findsOneWidget);
    expect(find.text('1 tracker · 1 dot'), findsNWidgets(2), reason: 'one on each side');
    expect(find.text("This phone's tracker will be added to your account. Nothing is deleted."), findsOneWidget);
    await tester.tap(find.text('Continue').last);

    await waitFor(tester, find.text('1 tracker added to your account.'), timeout: const Duration(seconds: 30));
    await settleFor(tester, const Duration(seconds: 1)); // it has arrived
    await waitFor(tester, find.text('OK'));
    await tester.tap(find.text('OK'));
    await waitFor(tester, find.text('Sport'));
    expect(find.text('Mood'), findsWidgets, reason: 'both trackers, on the account joined');
    final auth = Provider.of<AuthProvider>(tester.element(find.text('Sport').first), listen: false);
    expect([auth.kind, auth.email], ['attached', email]);

    expect(await auth.deleteAccount(), isTrue);
    // The deletion goes on after its answer (RevenueCat forgets the customer,
    // then the Premium state notifies): the tree stays until it has ended.
    await settleFor(tester, const Duration(seconds: 4));
  });
}
