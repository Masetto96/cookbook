import 'package:cookbook/data/recipe_draft.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/ui/recipe_detail_screen.dart';
import 'package:cookbook/ui/recipe_editor_screen.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook, tab;

/// Leaving a recipe being written asks first, so it is not lost by mistake.
void main() {
  late FakeRepository repo;
  setUp(() {
    repo = FakeRepository();
    Repository.instance = repo;
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
  });

  const question = "You're writing a recipe. Leave this page?";
  final stay = find.widgetWithText(FilledButton, 'Keep writing');
  final leave = find.widgetWithText(TextButton, 'Leave without saving');

  String path(GoRouter router) => router.state.uri.path;

  Future<void> tapIt(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> writeTitle(WidgetTester tester, String title) async {
    await tester.enterText(find.byType(EditableText).first, title);
    await tester.pump();
  }

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: another tab while editing asks; Keep writing stays, Leave without saving goes',
        (tester) async {
      final router = await pumpNotebook(tester, size: size, location: '/recipe/r5/edit');
      await writeTitle(tester, 'Ragù della domenica');

      await tapIt(tester, tab('Friends'));
      expect(find.text(question), findsOneWidget);
      expect(find.text("What you've written will be lost."), findsOneWidget);

      await tapIt(tester, stay);
      expect(find.text(question), findsNothing);
      expect(path(router), '/recipe/r5/edit');
      expect(find.text('Ragù della domenica'), findsOneWidget, reason: 'what I wrote is still there');

      await tapIt(tester, tab('Friends'));
      await tapIt(tester, leave);
      expect(find.text(question), findsNothing);
      expect(find.byType(RecipeEditorScreen), findsNothing);
      expect(path(router), '/friends');
      expect(repo.saved, isEmpty);
    });
  }

  testWidgets('nothing changed: leaves without asking', (tester) async {
    final router = await pumpNotebook(tester, location: '/recipe/r5/edit');
    await tapIt(tester, tab('Friends'));
    expect(find.text(question), findsNothing);
    expect(path(router), '/friends');
  });

  testWidgets('changed back to how it was: leaves without asking', (tester) async {
    final router = await pumpNotebook(tester, location: '/recipe/r5/edit');
    await writeTitle(tester, 'Ragù della domenica');
    await writeTitle(tester, 'Ragù del giovedì');
    await tapIt(tester, tab('Friends'));
    expect(find.text(question), findsNothing);
    expect(path(router), '/friends');
  });

  testWidgets('going back asks too', (tester) async {
    final router = await pumpNotebook(tester, location: '/recipe/r5');
    router.push('/recipe/r5/edit');
    await tester.pumpAndSettle();
    await writeTitle(tester, 'Ragù della domenica');

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text(question), findsOneWidget);
    await tapIt(tester, stay);
    expect(find.byType(RecipeEditorScreen), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    await tapIt(tester, leave);
    expect(find.byType(RecipeEditorScreen), findsNothing);
    expect(tester.widget<RecipeDetailScreen>(find.byType(RecipeDetailScreen)).recipeId, 'r5');
    expect(repo.saved, isEmpty);
  });

  testWidgets('a picked drawing counts as writing', (tester) async {
    await pumpNotebook(tester, location: '/new/write');
    await tapIt(tester, find.text('Sweet'));
    await tapIt(tester, tab('Friends'));
    expect(find.text(question), findsOneWidget);
  });

  testWidgets('a new recipe written from "Write it myself" asks once, not once per page left', (tester) async {
    final router = await pumpNotebook(tester, location: '/new');
    await tapIt(tester, find.text('Write it myself'));
    expect(path(router), '/new/write');
    await writeTitle(tester, 'Frittata');

    await tapIt(tester, tab('Friends'));
    expect(find.text(question), findsOneWidget);
    await tapIt(tester, leave);
    expect(find.text(question), findsNothing, reason: 'leaving /new with it does not ask again');
    expect(path(router), '/friends');
  });

  testWidgets('a blank new recipe leaves without asking', (tester) async {
    final router = await pumpNotebook(tester, location: '/new/write');
    await tapIt(tester, tab('Friends'));
    expect(find.text(question), findsNothing);
    expect(path(router), '/friends');
  });

  testWidgets('an imported recipe asks even untouched: leaving would lose the import', (tester) async {
    final router = await pumpNotebook(tester, location: '/new');
    router.push(
      '/new/write',
      extra: const ImportedDraft(RecipeDraft(
        title: 'Torta di mele',
        kind: 'sweet',
        servings: 8,
        description: '',
        ingredients: ['3 mele'],
        steps: ['Sbucciare le mele.'],
        utensils: ['oven'],
      )),
    );
    await tester.pumpAndSettle();
    expect(find.text('Torta di mele'), findsOneWidget);

    await tapIt(tester, tab('Friends'));
    expect(find.text(question), findsOneWidget);
  });

  testWidgets('"Make it my way" untouched leaves without asking; changed, it asks', (tester) async {
    final router = await pumpNotebook(tester, location: '/recipe/r2');
    router.push('/new?from=r2');
    await tester.pumpAndSettle();
    await tapIt(tester, tab('Friends'));
    expect(find.text(question), findsNothing);
    expect(path(router), '/friends');

    router.go('/recipe/r2');
    await tester.pumpAndSettle();
    router.push('/new?from=r2');
    await tester.pumpAndSettle();
    await writeTitle(tester, 'Pasta e ceci a modo mio');
    await tapIt(tester, tab('Friends'));
    expect(find.text(question), findsOneWidget);
  });

  testWidgets('saving does not ask', (tester) async {
    await pumpNotebook(tester, location: '/recipe/r5/edit');
    await writeTitle(tester, 'Ragù della domenica');
    await tapIt(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text(question), findsNothing);
    expect(repo.saved.single.title, 'Ragù della domenica');
    expect(find.byType(RecipeEditorScreen), findsNothing);
  });
}
