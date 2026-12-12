import 'package:cookbook/data/import_store.dart';
import 'package:cookbook/data/recipe_draft.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/ui/new_recipe_screen.dart';
import 'package:cookbook/ui/recipe_editor_screen.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

/// /new/write: the editor for a new recipe, blank or filled from an import.
/// On the web, back/forward and reload drop go_router's extra; the import's
/// copy in the browser tab (memory here) brings it back.
void main() {
  final imported = ImportedDraft(RecipeDraft.fromJson({
    'title': 'Pasta e ceci',
    'kind': 'savoury',
    'servings': 4,
    'ingredients': ['200 g ceci', '250 g ditalini'],
    'steps': ['Cuoci i ceci.', 'Aggiungi la pasta.'],
    'utensils': ['pot'],
    'source_url': 'https://www.giallozafferano.it/ricetta/pasta-e-ceci',
  }));
  const id = 'abc12345';
  const linkFilled = 'Filled in from the link. Check everything, then save.';

  setUp(() {
    Repository.instance = FakeRepository();
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
    forgetImport();
  });

  String path(GoRouter router) => router.state.uri.path;

  List<String> fields(WidgetTester tester) =>
      [for (final e in tester.widgetList<EditableText>(find.byType(EditableText))) e.controller.text];

  void expectBlankEditor(WidgetTester tester) {
    expect(tester.takeException(), isNull);
    expect(find.byType(RecipeEditorScreen), findsOneWidget);
    expect(fields(tester).every((t) => t.isEmpty), isTrue);
  }

  testWidgets('no extra: a blank editor', (tester) async {
    await pumpNotebook(tester, location: '/new/write');
    expectBlankEditor(tester);
  });

  testWidgets('a wrong kind of extra: a blank editor', (tester) async {
    final router = await pumpNotebook(tester, location: '/new');
    router.push('/new/write', extra: 'not a draft');
    await tester.pumpAndSettle();
    expectBlankEditor(tester);
    expect(path(router), '/new/write');
  });

  testWidgets('a reload brings the import back', (tester) async {
    keepImport(id, imported);
    final router = await pumpNotebook(tester, location: '/new/write?import=$id');
    expect(tester.takeException(), isNull);
    expect(fields(tester), contains('Pasta e ceci'));
    expect(find.text(linkFilled), findsOneWidget);
    expect(path(router), '/new/write');
  });

  testWidgets('a wrong kind of extra with an id: filled from the copy', (tester) async {
    keepImport(id, imported);
    final router = await pumpNotebook(tester, location: '/new');
    router.push('/new/write?import=$id', extra: 42);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(fields(tester), contains('Pasta e ceci'));
  });

  testWidgets('an id with no copy goes back to New recipe', (tester) async {
    final router = await pumpNotebook(tester, location: '/new/write?import=gone0000');
    expect(tester.takeException(), isNull);
    expect(find.byType(NewRecipeScreen), findsOneWidget);
    expect(find.byType(RecipeEditorScreen), findsNothing);
    expect(path(router), '/new');
  });

  testWidgets('saving forgets the import', (tester) async {
    keepImport(id, imported);
    final router = await pumpNotebook(tester, location: '/new/write?import=$id');
    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(path(router), '/recipe/new1');
    expect(keptImport(id), isNull);
    // The recipe took the editor's place; back is New recipe, as rebuilt
    // from the address.
    router.pop();
    await tester.pumpAndSettle();
    expect(path(router), '/new');
  });

  testWidgets('signing out forgets the import', (tester) async {
    keepImport(id, imported);
    var signedIn = true;
    final router = await pumpNotebook(tester, location: '/new', signedIn: () => signedIn);
    signedIn = false;
    router.refresh();
    await tester.pumpAndSettle();
    expect(path(router), '/login');
    expect(keptImport(id), isNull, reason: 'the next person in this tab must not find it');
  });
}
