import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The calendar day each window of the app last showed, on this phone: the
/// tips never come on the day of another window (chantier 8, « En
/// dernier »). Written by what's new (`whats_new`), the reminders prompt
/// (`reminders`), the invitation (`invitation`); chantiers 5 (lots 2–3) and
/// 6 add `stats_ready` and `premium_popup`.
abstract final class WindowDays {
  static const _prefix = 'window_day_';

  /// The last note: the window and its day, for those who keep them in memory.
  static final changes = ValueNotifier<(String, DateTime)?>(null);

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static Future<void> note(String window, {DateTime? at}) async {
    final day = _day(at ?? DateTime.now());
    await (await SharedPreferences.getInstance()).setString('$_prefix$window', day.toIso8601String());
    changes.value = (window, day);
  }

  static Future<DateTime?> of(String window) async => DateTime.tryParse((await SharedPreferences.getInstance()).getString('$_prefix$window') ?? '');

  /// Every window's day.
  static Future<Map<String, DateTime>> all() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      for (final k in prefs.getKeys())
        if (k.startsWith(_prefix) && DateTime.tryParse(prefs.getString(k) ?? '') != null) k.substring(_prefix.length): DateTime.parse(prefs.getString(k)!),
    };
  }
}
