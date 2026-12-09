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
      calls.add('links.${c.method}');
      return null;
    });
    messenger.setMockMethodCallHandler(const MethodChannel('app.mydiandian/widgets'), (c) async {
      calls.add('ours.${c.method}(${c.arguments is Map ? (c.arguments as Map).values.join(',') : ''})');
      if (c.method == 'entries') return {'dd_widget_gesture.a': '{"id":"a"}'};
      return null;
    });
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('iPhone: the summary is written by home_widget and removed by our channel, never as a null', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final bridge = HomeWidgetBridge();
    await bridge.save('{"v":1}');
    await bridge.save(null);
    expect(calls, ['home_widget.save(json)', 'ours.remove([dd_widget_summary])']);
  });

  test('Android: home_widget removes it (its null is a removal there)', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final bridge = HomeWidgetBridge();
    await bridge.save('{"v":1}');
    await bridge.save(null);
    expect(calls, ['home_widget.save(json)', 'home_widget.save(null)']);
  });

  // Lot 2: the widgets' gestures and the reminders' plan go through our channel.
  test('entries and remove go through our channel', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final bridge = HomeWidgetBridge();
    expect(await bridge.entries('dd_widget_gesture.'), {'dd_widget_gesture.a': '{"id":"a"}'});
    await bridge.remove(['dd_widget_gesture.a', 'dd_widget_gesture.b']);
    await bridge.remove(const []);
    expect(calls, ['ours.entries(dd_widget_gesture.)', 'ours.remove([dd_widget_gesture.a, dd_widget_gesture.b])']);
  });

  test('the reminders\' plan is written by home_widget and removed by our channel', () async {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      debugDefaultTargetPlatformOverride = platform;
      calls.clear();
      final bridge = HomeWidgetBridge();
      await bridge.saveReminders('{"items":[]}');
      await bridge.saveReminders(null);
      expect(calls, ['home_widget.save(json)', 'ours.remove([dd_widget_reminders])'], reason: platform.name);
    }
  });

  test('a gesture made while the app runs is heard (Android)', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final bridge = HomeWidgetBridge();
    var heard = 0;
    final sub = bridge.arrived.listen((_) => heard++);
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
      'app.mydiandian/widgets',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('gestures')),
      (_) {},
    );
    await Future<void>.delayed(Duration.zero);
    expect(heard, 1);
    await sub.cancel();
  });

  test('without the plugin, no entries and nothing breaks', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('app.mydiandian/widgets'), null);
    final bridge = HomeWidgetBridge();
    expect(await bridge.entries('dd_widget_gesture.'), isEmpty);
    await bridge.remove(['x']);
  });
}
