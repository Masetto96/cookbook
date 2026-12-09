import 'package:cookbook/ui/widgets/paper.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// The ruled text style without google_fonts (no network in tests).
const _style = TextStyle(
  fontSize: 16,
  height: 28 / 16,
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
    expect(pitch, closeTo(28, 0.001));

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

  testWidgets('OnRules puts the first baseline on a rule and keeps whole lines', (tester) async {
    const big = TextStyle(fontSize: 30, height: 56 / 30);
    await tester.pumpWidget(_app(const SizedBox(
      width: 160,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OnRules(child: Text('Title', style: big, strutStyle: StrutStyle(fontSize: 30, height: 56 / 30, forceStrutHeight: true))),
          OnRules(child: Text('200 g di farina 00 setacciata con il lievito', style: _style)),
          OnRules(child: SizedBox(height: 44)), // a button: centred in two lines
        ],
      ),
    )));
    const pitch = Rules.pitch;
    final boxes = tester.renderObjectList<RenderOnRules>(find.byType(OnRules)).toList();
    for (final box in boxes) {
      expect(box.size.height % pitch, closeTo(0, 0.001), reason: 'a whole number of lines');
    }
    expect(boxes[2].size.height, 2 * pitch);
    // Where each text's first baseline ends up, from the top of the column.
    final firstBaselines = [
      boxes[0].localToGlobal(Offset.zero).dy + (boxes[0].child!.parentData! as BoxParentData).offset.dy +
          Ruling.baseline(big.copyWith(leadingDistribution: TextLeadingDistribution.even)),
      boxes[1].localToGlobal(Offset.zero).dy + (boxes[1].child!.parentData! as BoxParentData).offset.dy +
          Ruling.baseline(_style),
    ];
    final top = boxes[0].localToGlobal(Offset.zero).dy;
    for (final y in firstBaselines) {
      expect((y - top - Rules.baseline) % pitch, closeTo(0, 1.5), reason: 'stands on a rule');
    }
  });

  testWidgets('a control after a one-line field stays on its line', (tester) async {
    await tester.pumpWidget(_app(RuledField(
      controller: TextEditingController(text: 'secret'),
      style: _style,
      suffix: IconButton(
        padding: EdgeInsets.zero,
        iconSize: 20,
        icon: const Icon(Icons.visibility_outlined),
        onPressed: () {},
      ),
    )));

    // Still one line tall...
    expect(tester.getSize(find.byType(InputDecorator)).height, closeTo(Rules.pitch, 0.01));
    // ...with the eye level with the text, not hanging below the rule.
    final text = tester.getCenter(find.byType(EditableText)).dy;
    final eye = tester.getCenter(find.byIcon(Icons.visibility_outlined)).dy;
    expect(eye, closeTo(text, 1));
  });
}
