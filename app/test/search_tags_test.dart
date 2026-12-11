import 'package:cookbook/data/models.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/ui/recipe_list.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

/// A cookbook with more than one page of recipes.
class _BigCookbook extends FakeRepository {
  @override
  Future<List<RecipeCard>> recipes({String? query, String? kind, String? tag, int page = 0}) async {
    askedTags.add(tag);
    return page == 0 ? List.filled(20, FakeRepository.cards.first) : [FakeRepository.cards.last];
  }
}

Future<void> _tap(WidgetTester tester, String word) async {
  final f = find.widgetWithText(TextButton, word);
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  late FakeRepository repo;
  setUp(() {
    repo = FakeRepository();
    Repository.instance = repo;
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
  });

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: Search by tag: one at a time, with the kind, and off again', (tester) async {
      await pumpNotebook(tester, size: size, location: '/search');
      expect(tester.takeException(), isNull);
      expect(find.text('Pizza del venerdì'), findsOneWidget);
      // The nine recipe tags, none for profiles only.
      expect(find.widgetWithText(TextButton, 'Gluten-free'), findsOneWidget);
      expect(find.text('Feeds a crowd'), findsNothing);
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));

      await _tap(tester, 'Vegetarian');
      expect(tester.takeException(), isNull);
      expect(find.text('Pasta e ceci della nonna'), findsOneWidget); // r2
      expect(find.text('Pane di casa'), findsOneWidget); // r9
      expect(find.text('Pizza del venerdì'), findsNothing);

      // Another tag takes its place.
      await _tap(tester, 'Fish & seafood');
      expect(find.text('Branzino al forno'), findsOneWidget);
      expect(find.text('Pane di casa'), findsNothing);

      // With the kind: no sweet fish.
      await _tap(tester, 'Sweet');
      expect(find.text('Branzino al forno'), findsNothing);
      expect(find.textContaining('Nothing found'), findsOneWidget);
      await _tap(tester, 'All');
      expect(find.text('Branzino al forno'), findsOneWidget);

      // Tapping the chosen tag again shows everything.
      await _tap(tester, 'Fish & seafood');
      expect(find.text('Pizza del venerdì'), findsOneWidget);
      expect(find.text('Branzino al forno'), findsOneWidget);
    });
  }

  testWidgets('Search by tag and by words together', (tester) async {
    await pumpNotebook(tester, location: '/search');
    await _tap(tester, 'Vegetarian');
    await tester.enterText(find.byType(EditableText), 'pane');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Pane di casa'), findsOneWidget);
    expect(find.text('Pasta e ceci della nonna'), findsNothing);
  });

  test('the next page keeps the tag', () async {
    final big = _BigCookbook();
    Repository.instance = big;
    final pager = RecipePager(tag: 'vegetarian');
    await pager.loadMore();
    await pager.loadMore();
    expect(pager.items, hasLength(21));
    expect(big.askedTags, ['vegetarian', 'vegetarian']);
    pager.dispose();
  });
}
