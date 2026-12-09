import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Chantier 12: what each phone needs for the widgets' summary and links
// (plan amendments A5, A7, A10).
void main() {
  group('iOS', () {
    test('the widgets\' links reach the app\'s channel, never a Flutter route', () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, matches(RegExp(r'<key>FlutterDeepLinkingEnabled</key>\s*<false/>')));
      expect(plist, contains('<string>mydiandian</string>'));
      final delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
      expect(delegate, contains('WidgetLinksPlugin.register(with:'));
      expect(File('ios/Runner/WidgetLinksPlugin.swift').readAsStringSync(), contains('app.mydiandian/widget_links'));
    });

    test('the app and its widgets share the App Group', () {
      for (final path in ['ios/Runner/Runner.entitlements', 'ios/DianDianWidgets/DianDianWidgets.entitlements']) {
        expect(File(path).readAsStringSync(), matches(RegExp(r'application-groups</key>\s*<array>\s*<string>group.app.mydiandian</string>')), reason: path);
      }
    });

    test('UserDefaults declared for the App Group, in the app and in the widgets', () {
      for (final path in ['ios/Runner/PrivacyInfo.xcprivacy', 'ios/DianDianWidgets/PrivacyInfo.xcprivacy']) {
        final manifest = File(path).readAsStringSync();
        expect(manifest, contains('NSPrivacyAccessedAPICategoryUserDefaults'), reason: path);
        expect(manifest, contains('<string>1C8F.1</string>'), reason: path);
      }
    });

    test('the extension: iOS 17, its own id, the app\'s version, embedded before Thin Binary', () {
      final project = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
      expect(project, contains('PRODUCT_BUNDLE_IDENTIFIER = app.mydiandian.widgets;'));
      expect(RegExp(r'DianDianWidgets\.appex in Embed Foundation Extensions').allMatches(project), hasLength(2));
      final phases = RegExp(r'buildPhases = \(([^)]*)\);').allMatches(project).map((m) => m.group(1)!).firstWhere((p) => p.contains('Thin Binary'));
      expect(phases.indexOf('Embed Foundation Extensions'), lessThan(phases.indexOf('Thin Binary')));
      final info = File('ios/DianDianWidgets/Info.plist').readAsStringSync();
      expect(info, contains(r'$(FLUTTER_BUILD_NAME)'));
      expect(info, contains(r'$(FLUTTER_BUILD_NUMBER)'));
      expect(info, contains('com.apple.widgetkit-extension'));
      for (final region in ['fr', '"zh-Hans"', '"zh-Hant"']) {
        expect(project, contains('\t\t\t\t$region,\n'), reason: region);
      }
    });
  });
}
