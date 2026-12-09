import 'dart:convert';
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

    test('the gallery names the six widgets as the plans do, in the four languages', () {
      // Final review, m4: the lock widget is « Écran verrouillé », not the app's name. Lot 2: widget 5.
      final swift = File('ios/DianDianWidgets/DianDianWidgets.swift').readAsStringSync();
      final names = [for (final m in RegExp(r'configurationDisplayName\("([^"]+)"\)').allMatches(swift)) m.group(1)!];
      expect(names, ['Today', 'My trackers', 'The month', 'The year', 'Color without opening', 'Lock Screen']);
      final strings = (jsonDecode(File('ios/DianDianWidgets/Localizable.xcstrings').readAsStringSync()) as Map)['strings'] as Map;
      String? of(String key, String lang) => ((((strings[key] as Map?)?['localizations'] as Map?)?[lang] as Map?)?['stringUnit'] as Map?)?['value'] as String?;
      expect([for (final n in names) of(n, 'fr')], ["Aujourd'hui", 'Mes trackers', 'Le mois', "L'année", 'Colorier sans ouvrir', 'Écran verrouillé']);
      for (final lang in ['zh-Hans', 'zh-Hant']) {
        expect([for (final n in names) of(n, lang)], everyElement(isNotNull), reason: lang);
      }
    });
  });

  group('Android', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    String block(String start, String end) {
      final i = manifest.indexOf(start);
      expect(i, isNot(-1), reason: start);
      return manifest.substring(i, manifest.indexOf(end, i) + end.length);
    }

    test('the widgets\' links reach the app\'s channel, never a Flutter route', () {
      // FlutterActivity reads its own activity's meta-data (A7).
      final main = block('<activity\n            android:name=".MainActivity"', '</activity>');
      expect(main, matches(RegExp(r'<meta-data\s+android:name="flutter_deeplinking_enabled"\s+android:value="false"\s*/>')));
      final activity = File('android/app/src/main/kotlin/app/mydiandian/MainActivity.kt').readAsStringSync();
      expect(activity, contains('app.mydiandian/widget_links'));
      expect(activity, contains('Links.launchLink(intent, savedInstanceState != null)'));
    });

    test('the five widgets, each with its description', () {
      for (final (name, xml, configured) in [
        ('TodayWidget', 'widget_today', true),
        ('TrackersWidget', 'widget_trackers', false),
        ('MonthWidget', 'widget_month', true),
        ('YearWidget', 'widget_year', true),
        ('ColorWidget', 'widget_color', true),
      ]) {
        final receiver = block('<receiver\n            android:name="app.mydiandian.widgets.$name"', '</receiver>');
        expect(receiver, contains('android:exported="false"'), reason: name);
        expect(receiver, contains('android.appwidget.action.APPWIDGET_UPDATE'), reason: name);
        expect(receiver, contains('android:resource="@xml/$xml"'), reason: name);
        final info = File('android/app/src/main/res/xml/$xml.xml').readAsStringSync();
        expect(info.contains('android:configure="app.mydiandian.widgets.ChooseTrackerActivity"'), configured, reason: xml);
        // The picker opens when the widget is added, and again on a long press (A3).
        expect(info.contains('android:widgetFeatures="reconfigurable"'), configured, reason: xml);
        expect(info, isNot(contains('configuration_optional')), reason: xml);
        expect(info, contains('android:updatePeriodMillis="0"'), reason: xml);
        expect(info, contains('android:previewImage="@drawable/${xml.replaceFirst('widget_', 'widget_preview_')}"'), reason: xml);
        expect(File('android/app/src/main/res/drawable-nodpi/${xml.replaceFirst('widget_', 'widget_preview_')}.png').existsSync(), isTrue, reason: xml);
      }
      final picker = block('<activity\n            android:name="app.mydiandian.widgets.ChooseTrackerActivity"', '</activity>');
      expect(picker, contains('android:exported="true"'));
      expect(picker, contains('android.appwidget.action.APPWIDGET_CONFIGURE'));
      // Widget 5's taps reach the app's own receiver only (lot 2).
      final colors = block('<receiver\n            android:name="app.mydiandian.widgets.ColorReceiver"', '/>');
      expect(colors, contains('android:exported="false"'));
      expect(colors, isNot(contains('intent-filter')));
    });

    test('redrawn when the clock, the time zone or the language changes (A15)', () {
      final receiver = block('<receiver\n            android:name="app.mydiandian.widgets.TimeChangedReceiver"', '</receiver>');
      for (final action in ['android.intent.action.TIME_SET', 'android.intent.action.TIMEZONE_CHANGED', 'android.intent.action.LOCALE_CHANGED']) {
        expect(receiver, contains(action));
      }
      expect(receiver, isNot(contains('DATE_CHANGED')));
    });

    test('the widgets\' own texts in the four languages', () {
      final keys = RegExp(r'<string name="([a-z_]+)"');
      Set<String> of(String dir) => keys.allMatches(File('android/app/src/main/res/$dir/strings_widgets.xml').readAsStringSync()).map((m) => m.group(1)!).toSet();
      final english = of('values');
      expect(english, containsAll(['widget_open', 'widget_choose', 'widget_today_name', 'widget_trackers_name', 'widget_month_name', 'widget_year_name',
          'widget_color_name', 'widget_color_description']));
      for (final dir in ['values-fr', 'values-b+zh+Hans', 'values-b+zh+Hant']) {
        expect(of(dir), english, reason: dir);
      }
      final fr = File('android/app/src/main/res/values-fr/strings_widgets.xml').readAsStringSync();
      expect(fr, contains('Choisir le tracker'));
      expect(fr, contains('<string name="widget_color_name">Colorier sans ouvrir</string>'));
      expect(File('android/app/src/main/res/values-b+zh+Hans/strings_widgets.xml').readAsStringSync(), isNot(contains('您')));
    });
  });
}
