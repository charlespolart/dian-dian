import 'package:shared_preferences/shared_preferences.dart';

/// How often a lifetime paid on top of a renewing subscription (case 26) is
/// said again at launch: once a week at most (chantier 2). Every saying
/// counts, after a purchase included — never twice in a row.
class DoublePaymentReminder {
  static const key = 'double_payment_shown_at';
  static const every = Duration(days: 7);

  static bool due(SharedPreferences prefs, DateTime now) {
    final last = DateTime.tryParse(prefs.getString(key) ?? '');
    return last == null || now.difference(last) >= every;
  }

  static Future<void> shown(SharedPreferences prefs, DateTime now) => prefs.setString(key, now.toIso8601String());
}
