import 'package:cookbook/ui/recipe_editor_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ingredients: one per line, trimmed, blank lines dropped', () {
    expect(
      splitIngredientLines('  200 g farina \n\n2 uova\r\n   \nsale q.b.\n'),
      ['200 g farina', '2 uova', 'sale q.b.'],
    );
    expect(splitIngredientLines('  \n \n'), isEmpty);
  });

  test('steps: paragraphs separated by one or more blank lines', () {
    expect(
      splitSteps('Mix flour\nand eggs.\n\nRest.\n \n\n\nBake.\r\n\r\nServe. \n'),
      ['Mix flour\nand eggs.', 'Rest.', 'Bake.', 'Serve.'],
    );
    expect(splitSteps('\n\n'), isEmpty);
  });

  test('loading joins steps with a blank line, which splits back the same', () {
    const steps = ['One\nstill one.', 'Two.'];
    expect(splitSteps(steps.join('\n\n')), steps);
  });
}
