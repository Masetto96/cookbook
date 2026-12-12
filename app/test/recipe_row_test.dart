import 'package:cookbook/data/repository.dart';
import 'package:cookbook/ui/home_screen.dart' show KindChoice;
import 'package:cookbook/ui/recipe_list.dart' show RecipeRow;
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/recipe_icon.dart' show RecipeIcon;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

/// The drawing of the first recipe row sits level with its title: their
/// middles within a few pixels of each other.
void _drawingBesideTitle(WidgetTester tester, String what) {
  final row = find.byType(RecipeRow).first;
  final title = tester.widget<RecipeRow>(row).recipe.title;
  final drawing = tester.getRect(find.descendant(of: row, matching: find.byType(RecipeIcon)));
  final words = tester.getRect(find.descendant(of: row, matching: find.text(title)));
  expect((words.center.dy - drawing.center.dy).abs(), lessThanOrEqualTo(3),
      reason: '$what: the title ($words) is not level with the drawing ($drawing)');
}

void main() {
  setUp(() {
    Repository.instance = FakeRepository();
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('phone, My recipes with both kinds: the drawing is beside the title', (tester) async {
    await pumpNotebook(tester, size: const Size(390, 844), location: '/mine');
    expect(tester.takeException(), isNull);
    _drawingBesideTitle(tester, 'my recipe, kind under the title');
  });

  for (final kind in ['Savoury', 'Sweet']) {
    testWidgets('phone, My recipes with only $kind: the title alone is level with the drawing', (tester) async {
      await pumpNotebook(tester, size: const Size(390, 844), location: '/mine');
      await tester.tap(find.descendant(of: find.byType(KindChoice), matching: find.text(kind)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(RecipeRow), findsWidgets, reason: 'the fake has $kind recipes of mine');
      _drawingBesideTitle(tester, 'my $kind recipe, title alone');
    });
  }

  testWidgets('phone, From friends: the drawing is beside the title, the author under it', (tester) async {
    // Friends' recipes live under Recipes, which opens on From friends on a phone.
    await pumpNotebook(tester, size: const Size(390, 844), location: '/recipes');
    expect(tester.takeException(), isNull);
    _drawingBesideTitle(tester, 'a friend\'s recipe');
  });

  testWidgets('wide, My recipes under a kind heading: the title alone is still beside the drawing',
      (tester) async {
    await pumpNotebook(tester, location: '/mine');
    expect(tester.takeException(), isNull);
    _drawingBesideTitle(tester, 'my recipe, title alone');
  });
}
