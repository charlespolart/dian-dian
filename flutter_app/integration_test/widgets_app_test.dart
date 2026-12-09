// The real app on a simulator against a RUNNING local backend on :3001 — the
// home-screen widgets' summary, chantier 12 (final review). Run with no
// session (`xcrun simctl keychain <sim> reset`):
//   cd flutter_app && flutter test integration_test/widgets_app_test.dart -d <device id>
// A summary a previous run left behind (the app killed during a sign-out)
// is removed once the launch settles without a session — through our own
// channel on iOS, where home_widget's removal killed the app.
import 'package:flutter_test/flutter_test.dart';
import 'package:home_widget/home_widget.dart';
import 'package:integration_test/integration_test.dart';

import 'package:dian_dian/data/widget_summary.dart';
import 'package:dian_dian/main.dart' as app;
import 'package:dian_dian/services/widget_bridge.dart';

import 'offline_sync_app_test.dart' show settleFor, waitFor;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a launch without a session removes the summary left behind', (tester) async {
    await HomeWidget.setAppGroupId(HomeWidgetBridge.appGroup);
    await HomeWidget.saveWidgetData<String>(widgetSummaryKey, '{"v":1,"trackers":[{"name":"Humeur"}]}');
    expect(await HomeWidget.getWidgetData<String>(widgetSummaryKey), isNotNull);

    app.main();
    await waitFor(tester, find.text('Continue without an account'));
    await settleFor(tester, const Duration(seconds: 2));
    expect(await HomeWidget.getWidgetData<String>(widgetSummaryKey), isNull, reason: 'the last account\'s trackers leave the home screen');
  });
}
