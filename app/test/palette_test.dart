import 'package:cookbook/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/contrast.dart';

void main() {
  test('the day paper is cream, the night paper is unchanged', () {
    expect(Palette.cream, const Color(0xFFF6ECD6));
    expect(Palette.table, const Color(0xFFEADCBE));
    expect(Palette.nightPaper, const Color(0xFF2A2C40));
    expect(Notebook.day().paper, Palette.cream);
    expect(Notebook.night().paper, Palette.nightPaper);
  });

  test('the sheets under the day paper and the toggle tab are tints of the cream', () {
    final n = Notebook.day();
    final paper = HSLColor.fromColor(n.paper).hue;
    for (final (name, c) in [
      for (final (i, s) in n.sheets.indexed) ('sheet $i', s),
      ('toggle tab', n.toggleTab),
      ('table', n.table),
    ]) {
      expect((HSLColor.fromColor(c).hue - paper).abs(), lessThan(3), reason: name);
      expect(c.computeLuminance(), lessThan(n.paper.computeLuminance()), reason: '$name: darker than the paper');
    }
  });

  test('everything written on the day paper keeps 4.5:1 on cream', () {
    final n = Notebook.day();
    for (final (name, c) in [('ink', n.ink), ('pencil', n.pencil), ('error', n.error)]) {
      expect(contrast(c, n.paper), greaterThanOrEqualTo(4.5), reason: name);
    }
  });
}
