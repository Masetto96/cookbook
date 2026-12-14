import 'dart:math' as math;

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
      decoration: RuledInputBorder.decoration(
        style: _style,
        scaler: TextScaler.noScaling,
        bleed: 20,
        helperText: 'help',
      ),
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

  // A step's number beside its text, as on the recipe page: with the phone's
  // text enlarged, the first line used to sit low enough to be pulled up to
  // the rule above in the one-line number, but not in the wrapped text.
  testWidgets('enlarged text: a wrapped text stands on the same rule as a one-line one beside it', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(_app(const SizedBox(
      width: 200,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 60, child: Lines('1.', style: _style)),
          Expanded(child: Lines('Beat the yolks with the sugar until pale and fluffy', style: _style)),
        ],
      ),
    )));
    final paragraphs = tester.renderObjectList<RenderParagraph>(find.byType(RichText)).toList();
    expect(paragraphs[0].size.height, lessThan(Rules.pitch * 1.5), reason: 'the number takes one line');
    expect(paragraphs[1].size.height, greaterThan(Rules.pitch * 2), reason: 'the text wraps');
    final baselines = [
      for (final p in paragraphs) p.localToGlobal(Offset.zero).dy + p.computeDistanceToActualBaseline(TextBaseline.alphabetic),
    ];
    expect(baselines[1], closeTo(baselines[0], 0.01), reason: 'both on the same rule');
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

  // The phone's text size enlarges (or shrinks) the line height with the
  // letters: a field's second line then drifted off the page's rules (32 px
  // lines on 28 px rules at 1.15x), and its own rules with it.
  for (final scale in [0.85, 1.15, 1.5, 2.0]) {
    testWidgets('text at ${scale}x: every line of a field and of wrapped text stands on a page rule', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_app(SizedBox(
        width: 300,
        height: 700,
        child: RuledPaper(
          child: PageScroll(
            sides: (left: 0, right: 0),
            children: [
              RuledField(controller: TextEditingController(text: 'one\ntwo\nthree'), style: _style, maxLines: null),
              const Lines('Beat the yolks with the sugar until pale and fluffy, then fold in the whites',
                  style: _style),
            ],
          ),
        ),
      )));
      const pitch = Rules.pitch;
      final paperTop = tester.getTopLeft(find.byType(RuledPaper)).dy;
      void onRule(double baseline, String what) {
        final off = (baseline - paperTop - Rules.baseline) % pitch;
        expect(math.min(off, pitch - off), lessThan(0.5), reason: '$what stands on a rule');
      }

      // The field: its first baseline on a rule, every line whole rules tall.
      final editable = tester.allRenderObjects.whereType<RenderEditable>().single;
      final editableTop = editable.localToGlobal(Offset.zero).dy;
      onRule(
          editableTop + editable.computeDistanceToActualBaseline(TextBaseline.alphabetic), 'the field\'s first line');
      final line = editable.size.height / 3;
      expect(line % pitch, closeTo(0, 0.01), reason: 'a line of the field is $line px, not whole rules');

      // Its own rules on the page's, one under each line.
      final scaler = MediaQuery.textScalerOf(tester.element(find.byType(EditableText)));
      final field = tester.getRect(find.byType(InputDecorator));
      final rules = Ruling.rules(_style, field.top, field.bottom, scaler: scaler).toList();
      expect(rules, hasLength(3));
      for (final y in rules) {
        final off = (y - 0.5 - paperTop - Rules.rule) % pitch;
        expect(math.min(off, pitch - off), lessThan(1), reason: 'the field\'s rule at $y is on a page rule');
      }

      // Wrapped text: every line on a rule.
      final paragraph = tester
          .renderObjectList<RenderParagraph>(find.byType(RichText))
          .singleWhere((p) => p.text.toPlainText().startsWith('Beat'));
      final all = TextSelection(baseOffset: 0, extentOffset: paragraph.text.toPlainText().length);
      final lines = {for (final b in paragraph.getBoxesForSelection(all)) b.top.roundToDouble()}.length;
      expect(lines, greaterThan(1), reason: 'the text wraps');
      final top = paragraph.localToGlobal(Offset.zero).dy;
      final first = top + paragraph.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      final step = paragraph.size.height / lines;
      for (var i = 0; i < lines; i++) {
        onRule(first + i * step, 'line ${i + 1} of the wrapped text');
      }
    });
  }
}
