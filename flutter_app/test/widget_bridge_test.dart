import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/services/widget_bridge.dart';

// Chantier 12, final review: home_widget 0.9.4 on iOS hands a null to
// UserDefaults (NSNull, « Attempt to insert non-property list object »)
// and the app dies; the summary is removed through our own channel there.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <String>[];

  setUp(() {
    calls.clear();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('home_widget'), (c) async {
      if (c.method == 'saveWidgetData') {
        calls.add('home_widget.save(${(c.arguments as Map)['data'] == null ? 'null' : 'json'})');
        return true;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(const MethodChannel('app.mydiandian/widget_links'), (c) async {
      calls.add('ours.${c.method}');
      return null;
    });
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('iPhone: the summary is written by home_widget and removed by our channel, never as a null', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final bridge = HomeWidgetBridge();
    await bridge.save('{"v":1}');
    await bridge.save(null);
    expect(calls, ['home_widget.save(json)', 'ours.removeSummary']);
  });

  test('Android: home_widget removes it (its null is a removal there)', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final bridge = HomeWidgetBridge();
    await bridge.save('{"v":1}');
    await bridge.save(null);
    expect(calls, ['home_widget.save(json)', 'home_widget.save(null)']);
  });
}
