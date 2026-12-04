import 'package:cookbook/ui/widgets/paper.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// The ruled text style without google_fonts (no network in tests).
const _style = TextStyle(
  fontSize: 17,
  height: 32 / 17,
  leadingDistribution: TextLeadingDistribution.even,
);

// Same input defaults as the app theme (which needs google_fonts).
Widget _app(Widget child) => MaterialApp(
      theme: ThemeData(
        inputDecorationTheme: const InputDecorationTheme(
          floatingLabelBehavior: FloatingLabelBehavior.always,
          contentPadding: EdgeInsets.fromLTRB(0, 10, 0, 10),
          border: UnderlineInputBorder(),
        ),
      ),
      home: Scaffold(body: Padding(padding: const EdgeInsets.all(20), child: child)),
    );

void main() {
  testWidgets('a ruled text field keeps every line on a rule', (tester) async {
    final controller = TextEditingController(text: 'one\ntwo\nthree');
    await tester.pumpWidget(_app(TextField(
      controller: controller,
      maxLines: null,
      style: _style,
      strutStyle: Ruling.strut(_style),
      decoration: RuledInputBorder.decoration(style: _style, bleed: 20, helperText: 'help'),
    )));

    final pitch = Ruling.pitch(_style);
    expect(pitch, closeTo(32, 0.001));

    // The text starts at the top of the field's container (textTop == 0)...
    final fieldTop = tester.getTopLeft(find.byType(InputDecorator)).dy;
    final textTop = tester.getTopLeft(find.byType(EditableText)).dy;
    expect(textTop - fieldTop, closeTo(0, 0.01));

    // ...its first baseline is where Ruling expects it...
    final editable = tester.allRenderObjects.whereType<RenderEditable>().single;
    expect(
      editable.computeDistanceToActualBaseline(TextBaseline.alphabetic),
      closeTo(Ruling.baseline(_style), 0.01),
    );
    // ...and every line is exactly one pitch tall.
    expect(editable.size.height, closeTo(3 * pitch, 0.01));

    // One rule under each line, bleeding 20 px beyond the field.
    final width = tester.getSize(find.byType(InputDecorator)).width;
    final rules = Ruling.rules(_style, 0, 3 * pitch + 6).toList();
    expect(rules, hasLength(3));
    expect(
      tester.renderObject(find.byType(InputDecorator)),
      paints
        ..line(p1: Offset(-20, rules[0]), p2: Offset(width + 20, rules[0]))
        ..line(p1: Offset(-20, rules[1]), p2: Offset(width + 20, rules[1]))
        ..line(p1: Offset(-20, rules[2]), p2: Offset(width + 20, rules[2])),
    );
    for (final (i, y) in rules.indexed) {
      final baseline = Ruling.baseline(_style) + i * pitch;
      expect(y - baseline, inInclusiveRange(0, 4), reason: 'rule $i sits just under its baseline');
    }
  });

  testWidgets('ruled text wraps onto the next rule', (tester) async {
    await tester.pumpWidget(_app(SizedBox(
      width: 120,
      child: RuledLines(
        style: _style,
        child: RuledText('200 g di farina 00 setacciata con il lievito', style: _style),
      ),
    )));
    final height = tester.getSize(find.byType(RuledText)).height;
    final pitch = Ruling.pitch(_style);
    expect(height / pitch, closeTo((height / pitch).roundToDouble(), 0.001));
    expect(height / pitch, greaterThan(1));
  });
}
