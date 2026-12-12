import 'dart:async';
import 'dart:typed_data';

import 'package:cookbook/data/import_store.dart';
import 'package:cookbook/data/recipe_draft.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/ui/link/link_recipe_sheet.dart';
import 'package:cookbook/ui/new_recipe_screen.dart';
import 'package:cookbook/ui/recipe_editor_screen.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/paper.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook, tab;

const _url = 'https://www.giallozafferano.it/ricetta/pasta-e-ceci';
const _ways = ['Write it myself', 'Record by voice', 'From a link', 'Add screenshots', 'Paste the text', 'Upload a PDF'];

Map<String, dynamic> _answer({String source = _url}) => {
      'title': 'Pasta e ceci',
      'kind': 'savoury',
      'servings': 4,
      'description': '',
      'ingredients': ['200 g ceci', '250 g ditalini'],
      'steps': ['Cuoci i ceci.', 'Aggiungi la pasta.'],
      'utensils': ['pot'],
      'source_url': source,
    };

final _pdf = PickedImage(Uint8List.fromList([0x25, 0x50, 0x44, 0x46]), 'torta.pdf', 'application/pdf');

void main() {
  late FakeRepository repo;
  late List<LinkRequest> sent;

  setUp(() {
    repo = FakeRepository();
    Repository.instance = repo;
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
    sent = [];
    linkRecipeClient = (request) async {
      sent.add(request);
      return _answer(source: request.url ?? '');
    };
    pickScreenshots = () async => [PickedImage(Uint8List.fromList([1, 2, 3]), 'a.png', 'image/png')];
    pickPdf = () async => _pdf;
  });

  String path(GoRouter router) => router.state.uri.path;

  List<String> fields(WidgetTester tester) =>
      [for (final e in tester.widgetList<EditableText>(find.byType(EditableText))) e.controller.text];

  Future<void> tapIt(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: the six ways, Write it myself first and apart', (tester) async {
      await pumpNotebook(tester, size: size, location: '/new');
      expect(tester.takeException(), isNull);
      expect(find.byType(NewRecipeScreen), findsOneWidget);
      expect(find.text('New recipe'), findsWidgets);
      expect(find.text('How do you want to add it?'), findsOneWidget);

      final tops = [for (final w in _ways) tester.getTopLeft(find.text(w)).dy];
      final gaps = [for (var i = 1; i < tops.length; i++) tops[i] - tops[i - 1]];
      expect(gaps.every((g) => g > 0), isTrue, reason: 'top to bottom: $tops');
      expect(gaps.first, greaterThan(gaps.last), reason: 'Write it myself set apart');
      for (final g in gaps) {
        expect(g % Rules.pitch, 0, reason: 'every row on the rules');
      }
      expect(find.text('A blog, a recipe site, Instagram'), findsOneWidget);
      expect(find.text('Start with a blank page'), findsOneWidget);

      final note = find.textContaining('Nothing is saved until you press Save.');
      if (name == 'wide') {
        expect(tester.getTopLeft(note).dx, greaterThan(tester.getTopLeft(find.text(_ways.first)).dx + 200),
            reason: 'on the right page');
      } else {
        expect(note, findsNothing);
      }
    });
  }

  testWidgets('a screen reader can open each way', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpNotebook(tester, location: '/new');
    final row = find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'From a link');
    final node = tester.getSemantics(row);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(node.getSemanticsData().hint, 'A blog, a recipe site, Instagram');

    tester.semantics.tap(find.semantics.byLabel('From a link'));
    await tester.pumpAndSettle();
    expect(find.byType(LinkRecipeSheet), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('"+ New recipe" from "Make it my way" starts a new one', (tester) async {
    final router = await pumpNotebook(tester, location: '/recipe/r2');
    router.push('/new?from=r2');
    await tester.pumpAndSettle();
    expect(find.byType(RecipeEditorScreen), findsOneWidget);
    await tapIt(tester, tab('+ New recipe'));
    expect(find.byType(NewRecipeScreen), findsOneWidget);
    expect(path(router), '/new');
    expect(router.state.uri.queryParameters['from'], isNull);
  });

  testWidgets('From a link → sheet → filled editor', (tester) async {
    final router = await pumpNotebook(tester, location: '/new');
    await tapIt(tester, find.text('From a link'));
    expect(tester.widget<LinkRecipeSheet>(find.byType(LinkRecipeSheet)).mode, LinkMode.link);
    await tester.enterText(find.descendant(of: find.byType(LinkRecipeSheet), matching: find.byType(TextField)), _url);
    await tapIt(tester, find.widgetWithText(FilledButton, 'Read it'));

    expect(find.byType(RecipeEditorScreen), findsOneWidget);
    expect(fields(tester), contains('Pasta e ceci'));
    expect(find.text('Source: giallozafferano.it'), findsOneWidget);
    expect(find.text('Filled in from the link. Check everything, then save.'), findsOneWidget);
    expect(path(router), '/new/write');
    // A copy in the tab, named in the address, for a reload on the web.
    final id = router.state.uri.queryParameters['import'];
    expect(id, isNotNull);
    expect(keptImport(id)?.draft.title, 'Pasta e ceci');
  });

  testWidgets('an import, saved, opens the recipe; back skips the chooser', (tester) async {
    final router = await pumpNotebook(tester, location: '/mine');
    await tapIt(tester, tab('+ New recipe'));
    await tapIt(tester, find.text('From a link'));
    await tester.enterText(find.descendant(of: find.byType(LinkRecipeSheet), matching: find.byType(TextField)), _url);
    await tapIt(tester, find.widgetWithText(FilledButton, 'Read it'));
    final id = router.state.uri.queryParameters['import'];
    await tapIt(tester, find.widgetWithText(FilledButton, 'Save'));

    expect(path(router), '/recipe/new1');
    expect(keptImport(id), isNull, reason: 'saved: the copy for a reload is gone');
    router.pop();
    await tester.pumpAndSettle();
    expect(path(router), '/mine');
  });

  testWidgets('a cancelled sheet stays here', (tester) async {
    final router = await pumpNotebook(tester, location: '/new');
    await tapIt(tester, find.text('From a link'));
    await tapIt(tester, find.widgetWithText(TextButton, 'Cancel'));
    expect(find.byType(NewRecipeScreen), findsOneWidget);
    expect(path(router), '/new');
  });

  testWidgets('Paste the text → sheet in text mode', (tester) async {
    await pumpNotebook(tester, location: '/new');
    await tapIt(tester, find.text('Paste the text'));
    expect(tester.widget<LinkRecipeSheet>(find.byType(LinkRecipeSheet)).mode, LinkMode.text);
  });

  testWidgets('Add screenshots → sheet with the chosen ones', (tester) async {
    await pumpNotebook(tester, location: '/new');
    await tapIt(tester, find.text('Add screenshots'));
    final sheet = tester.widget<LinkRecipeSheet>(find.byType(LinkRecipeSheet));
    expect(sheet.mode, LinkMode.screenshots);
    expect(sheet.images.map((i) => i.name), ['a.png']);
    expect(find.text('1 screenshot'), findsOneWidget);
  });

  testWidgets('Add screenshots: cancelled picker stays here', (tester) async {
    pickScreenshots = () async => [];
    final router = await pumpNotebook(tester, location: '/new');
    await tapIt(tester, find.text('Add screenshots'));
    expect(find.byType(LinkRecipeSheet), findsNothing);
    expect(path(router), '/new');
  });

  testWidgets('Add screenshots: a picker that fails says so', (tester) async {
    pickScreenshots = () async => throw Exception('no gallery');
    await pumpNotebook(tester, location: '/new');
    await tapIt(tester, find.text('Add screenshots'));
    expect(find.byType(LinkRecipeSheet), findsNothing);
    expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
  });

  testWidgets('Upload a PDF → reads it → filled editor without a source', (tester) async {
    linkRecipeClient = (request) async {
      sent.add(request);
      return {
        'title': 'Torta di mele',
        'kind': 'sweet',
        'servings': 8,
        'description': 'La torta della nonna Pina.',
        'ingredients': ['3 mele', '200 g farina'],
        'steps': ['Sbucciare le mele.'],
        'utensils': ['oven'],
        'source_url': '',
      };
    };
    await pumpNotebook(tester, location: '/new');
    await tapIt(tester, find.text('Upload a PDF'));

    expect(sent.single.pdf?.name, 'torta.pdf');
    expect(sent.single.url, isNull);
    expect(fields(tester), containsAll(['Torta di mele', 'La torta della nonna Pina.', '3 mele\n200 g farina']));
    expect(find.textContaining('Source:'), findsNothing);
    expect(find.text('Filled in. Check everything, then save.'), findsOneWidget);

    await tapIt(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(repo.saved.single.sourceUrl, isNull);
  });

  testWidgets('Upload a PDF: no PDF chosen sends nothing', (tester) async {
    pickPdf = () async => null;
    final router = await pumpNotebook(tester, location: '/new');
    await tapIt(tester, find.text('Upload a PDF'));
    expect(sent, isEmpty);
    expect(find.byType(LinkRecipeSheet), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(path(router), '/new');
  });

  for (final (how, picker) in [
    ('known before reading', () async => throw const PdfTooLarge()),
    ('found after reading', () async => PickedImage(Uint8List(maxPdfBytes + 1), 'big.pdf', 'application/pdf')),
  ]) {
    testWidgets('Upload a PDF over 10 MB is refused ($how)', (tester) async {
      pickPdf = picker;
      await pumpNotebook(tester, location: '/new');
      await tapIt(tester, find.text('Upload a PDF'));
      expect(sent, isEmpty);
      expect(find.byType(LinkRecipeSheet), findsNothing);
      expect(find.text('This PDF file is over 10 MB. Save it again without photos, or with smaller ones.'),
          findsOneWidget);
    });
  }

  testWidgets('Record by voice → filled editor with the voice message', (tester) async {
    recordVoiceRecipe = (_) async => const RecipeDraft(
          title: 'La mia pasta',
          kind: 'savoury',
          servings: 2,
          description: '',
          ingredients: ['200 g pasta'],
          steps: ['Cuoci la pasta.'],
          utensils: [],
        );
    await pumpNotebook(tester, location: '/new');
    await tapIt(tester, find.text('Record by voice'));
    expect(fields(tester), contains('La mia pasta'));
    expect(find.text('Written down from your recording. Check everything, then save.'), findsOneWidget);
  });

  testWidgets('a second tap while busy opens nothing', (tester) async {
    var calls = 0;
    final recording = Completer<RecipeDraft?>();
    recordVoiceRecipe = (_) {
      calls++;
      return recording.future;
    };
    await pumpNotebook(tester, location: '/new');
    await tester.tap(find.text('Record by voice'));
    await tester.pump();
    await tester.tap(find.text('Record by voice'));
    await tester.tap(find.text('Write it myself'));
    await tester.pump();
    expect(calls, 1);
    expect(find.byType(RecipeEditorScreen), findsNothing);

    recording.complete(null);
    await tester.pumpAndSettle();
    await tapIt(tester, find.text('Write it myself'));
    expect(find.byType(RecipeEditorScreen), findsOneWidget, reason: 'free again once the recording is cancelled');
  });

  testWidgets('Write it myself → blank editor; back returns here', (tester) async {
    final router = await pumpNotebook(tester, location: '/new');
    await tapIt(tester, find.text('Write it myself'));
    expect(find.byType(RecipeEditorScreen), findsOneWidget);
    expect(fields(tester).every((t) => t.isEmpty), isTrue);
    expect(path(router), '/new/write');
    expect(router.state.uri.queryParameters, isNot(contains('import')));

    router.pop();
    await tester.pumpAndSettle();
    expect(find.byType(NewRecipeScreen), findsOneWidget);
    expect(path(router), '/new');
  });

  testWidgets('saving opens the recipe; back skips the chooser', (tester) async {
    final router = await pumpNotebook(tester, location: '/mine');
    await tapIt(tester, tab('+ New recipe'));
    await tapIt(tester, find.text('Write it myself'));

    Finder field(String hint) => find.descendant(
        of: find.byWidgetPredicate((w) => w is RuledField && w.hint == hint), matching: find.byType(EditableText));
    await tester.enterText(field('Name of the dish'), 'Pane');
    await tester.enterText(field('200 g flour\n2 eggs\nsalt to taste'), '500 g farina');
    await tapIt(tester, find.text('Savoury'));
    await tapIt(tester, find.widgetWithText(FilledButton, 'Save'));

    expect(path(router), '/recipe/new1');
    expect(find.byType(NewRecipeScreen), findsNothing);
    expect(router.canPop(), isTrue);
    router.pop();
    await tester.pumpAndSettle();
    expect(path(router), '/mine');
  });

  testWidgets('"Make it my way" skips the chooser', (tester) async {
    await pumpNotebook(tester, location: '/new?from=r2');
    expect(find.byType(RecipeEditorScreen), findsOneWidget);
    expect(find.byType(NewRecipeScreen), findsNothing);
    expect(find.text('Write it myself'), findsNothing);
  });
}
