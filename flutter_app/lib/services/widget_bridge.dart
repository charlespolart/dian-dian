import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

import '../data/widget_summary.dart';

/// The way to the home-screen widgets (chantier 12): the summary written or
/// removed, the widgets told to draw again, the kinds on the home screen.
abstract class WidgetBridge {
  /// Writes the summary; null removes it (no session).
  Future<void> save(String? json);

  /// Asks every widget kind to draw again.
  Future<void> refresh();

  /// The kinds installed: `today`, `trackers`, `month`, `year`, `lock`, `color`.
  Future<Set<String>> installedKinds();
}

/// The iOS kinds and the Android classes, by kind.
const widgetIosKinds = {
  'today': 'DianDianToday',
  'trackers': 'DianDianTrackers',
  'month': 'DianDianMonth',
  'year': 'DianDianYear',
  'lock': 'DianDianLock',
  'color': 'DianDianColor',
};
const widgetAndroidClasses = {
  'today': 'app.mydiandian.widgets.TodayWidget',
  'trackers': 'app.mydiandian.widgets.TrackersWidget',
  'month': 'app.mydiandian.widgets.MonthWidget',
  'year': 'app.mydiandian.widgets.YearWidget',
  'color': 'app.mydiandian.widgets.ColorWidget',
};

/// The kind of an installed widget, from its iOS kind or its Android class
/// (home_widget gives the short class name, `.widgets.TodayWidget`: the
/// segment after the last dot is compared).
String? widgetKindOf({String? iOSKind, String? androidClassName}) {
  if (iOSKind != null) {
    for (final e in widgetIosKinds.entries) {
      if (e.value == iOSKind) return e.key;
    }
  }
  if (androidClassName != null) {
    final simple = androidClassName.split('.').last;
    for (final e in widgetAndroidClasses.entries) {
      if (e.value.split('.').last == simple) return e.key;
    }
  }
  return null;
}

class HomeWidgetBridge implements WidgetBridge {
  static const appGroup = 'group.app.mydiandian';

  bool _grouped = false;

  bool get _supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);

  /// A platform without the plugin (tests, web, desktop) or a refusal of the
  /// plugin: the widgets are a convenience, never a failure of the app.
  Future<T?> _call<T>(Future<T?> Function() work) async {
    if (!_supported) return null;
    try {
      if (!_grouped) {
        await HomeWidget.setAppGroupId(appGroup);
        _grouped = true;
      }
      return await work();
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('Widgets: $e');
      return null;
    }
  }

  /// Our widgets' channel (also the links'): on iOS it removes the summary.
  static const _ours = MethodChannel('app.mydiandian/widget_links');

  /// Written by home_widget; removed by our channel on iOS, where
  /// home_widget 0.9.4 hands the null to UserDefaults as NSNull and the app
  /// dies (final review: found by the iOS tests' host).
  @override
  Future<void> save(String? json) => _call<void>(() async {
        if (json == null && defaultTargetPlatform == TargetPlatform.iOS) return _ours.invokeMethod<void>('removeSummary');
        await HomeWidget.saveWidgetData<String>(widgetSummaryKey, json);
      });

  @override
  Future<void> refresh() => _call<void>(() async {
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          for (final kind in widgetIosKinds.values) {
            await HomeWidget.updateWidget(iOSName: kind);
          }
        } else {
          for (final name in widgetAndroidClasses.values) {
            await HomeWidget.updateWidget(qualifiedAndroidName: name);
          }
        }
      });

  @override
  Future<Set<String>> installedKinds() async =>
      await _call(() async => {
            for (final w in await HomeWidget.getInstalledWidgets())
              ?widgetKindOf(iOSKind: w.iOSKind, androidClassName: w.androidClassName),
          }) ??
      const {};
}
