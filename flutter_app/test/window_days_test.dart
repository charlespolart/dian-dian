import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/window_days.dart';

// The day each window of the app last showed (chantier 8: no tip that day).

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('each window keeps its day; the latest of them is the last', () async {
    await WindowDays.note('reminders', at: DateTime(2026, 12, 7, 21));
    await WindowDays.note('whats_new', at: DateTime(2026, 12, 9, 8));
    expect(await WindowDays.of('reminders'), DateTime(2026, 12, 7));
    expect((await WindowDays.all())['whats_new'], DateTime(2026, 12, 9));
  });

  test('a note is heard at once by who listens (the tips keep it in memory)', () async {
    final heard = <String>[];
    void listen() => heard.add(WindowDays.changes.value!.$1);
    WindowDays.changes.addListener(listen);
    await WindowDays.note('invitation', at: DateTime(2026, 12, 9, 8));
    WindowDays.changes.removeListener(listen);
    expect(heard, ['invitation']);
  });
}
