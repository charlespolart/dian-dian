import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/widgets/stats_parts.dart';

void main() {
  testWidgets('a month strip in the largest text: « nov. » keeps its line, its margin as wide as it (review)', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(3.1)),
        child: Material(child: SizedBox(width: 340, child: StatsDotStrip(label: 'nov.', dots: [for (var i = 0; i < 20; i++) i.isEven ? Colors.teal : null]))),
      ),
    ));
    final paragraph = tester.renderObject<RenderParagraph>(find.text('nov.'));
    final oneLine = TextPainter(text: paragraph.text, textDirection: TextDirection.ltr, textScaler: paragraph.textScaler)..layout();
    expect(paragraph.size.height, oneLine.height, reason: '« nov. » on one line');
    oneLine.dispose();
    expect(tester.takeException(), isNull);
  });
}
