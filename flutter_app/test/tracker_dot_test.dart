import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/models/legend_model.dart';
import 'package:dian_dian/widgets/tracker_dot.dart';

import 'helpers.dart';

// The dot that stands for a tracker beside its name (the reminders' prompt,
// Réglages › Rappels), as the mockups of 2026-11-24 draw it.

void main() {
  LegendModel legend(String color, int position) => LegendModel.fromJson(legendJson('l$position', 'p', color, position));

  test('its legend\'s second colour, by position: Sommeil\'s « 8 h », Humeur\'s « Super »', () {
    expect(trackerDotColor([legend('#1864AB', 0), legend('#1C7ED6', 1), legend('#339AF0', 2)]), '#1C7ED6');
    expect(trackerDotColor([legend('#FFD43B', 1), legend('#FFEC99', 0)]), '#FFD43B', reason: 'by position, not by the list\'s order');
  });

  test('one colour: that one; no legend: none', () {
    expect(trackerDotColor([legend('#FA5252', 0)]), '#FA5252');
    expect(trackerDotColor(const []), isNull);
  });
}
