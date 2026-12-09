import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/cover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  // On the web every frame draws the whole scene again: a weave of one line
  // per 4 px made the login take ~300 ms a frame, so typing lagged.
  testWidgets('the cloth weave costs the same few draws at any size', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(CustomPaint(painter: ClothPainter(Notebook.day(), geometry: const CoverGeometry.zoomed())));

    final cloth = tester.renderObject(find.byType(CustomPaint));
    // The pages' two edges, the spine's edge and the band's two edges.
    expect(cloth, paintsExactlyCountTimes(#drawLine, 5));
  });

  // The logo's crimson-violet pencil tip would vanish on the night paper.
  for (final brightness in Brightness.values) {
    testWidgets('the cover label is cream paper and crimson-violet ink ($brightness)', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: buildNotebookTheme(brightness),
        home: const Center(child: CoverLabel(logoSize: 120)),
      ));
      final boxes = tester
          .widgetList<Container>(find.descendant(of: find.byType(CoverLabel), matching: find.byType(Container)))
          .map((c) => c.decoration! as BoxDecoration)
          .toList();
      expect(boxes.first.color, Palette.cream);
      expect((boxes.last.border! as Border).top.color, Palette.crimsonViolet.withValues(alpha: 0.55));
    });
  }
}
