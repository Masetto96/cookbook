import 'package:cookbook/ui/about_screen.dart';
import 'package:cookbook/data/models.dart';
import 'package:cookbook/data/recipe_draft.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/recipe_detail_screen.dart';
import 'package:cookbook/ui/recipe_editor_screen.dart';
import 'package:cookbook/ui/link/link_recipe_sheet.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/paper.dart';
import 'package:cookbook/ui/widgets/recipe_icon.dart';
import 'package:cookbook/ui/widgets/utensil_icon.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

String _asset(SvgPicture svg) => (svg.bytesLoader as SvgAssetLoader).assetName;

Widget _app(Widget child) => MaterialApp(
      theme: buildNotebookTheme(Brightness.light),
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

Finder _choice(String label) =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.button == true && w.properties.label == label);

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
    testWidgets('$name: "Make it my way" is a labelled button; my version is saved only when I save it',
        (tester) async {
      await pumpNotebook(tester, size: size, location: '/recipe/r2');
      expect(tester.takeException(), isNull);

      // Written out on the page, not hidden in a tooltip.
      final label = find.text('Make it my way');
      expect(label, findsOneWidget);
      final button = find.ancestor(of: label, matching: find.byWidgetPredicate((w) => w is ButtonStyleButton));
      expect(button, findsOneWidget);
      // No "I made this" any more.
      expect(find.byTooltip('I made this'), findsNothing);
      expect(find.textContaining('made this'), findsNothing);

      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();

      // A new recipe, filled with the original; nothing saved yet.
      expect(find.byType(SnackBar), findsNothing, reason: 'no error');
      expect(tester.widget<RecipeEditorScreen>(find.byType(RecipeEditorScreen)).forkOf, 'r2');
      expect(repo.saved, isEmpty);
      final fields = [for (final e in tester.widgetList<EditableText>(find.byType(EditableText))) e.controller.text];
      expect(fields, contains('Pasta e ceci della nonna'));
      expect(fields.any((t) => t.contains('ceci')), isTrue);
      expect(find.text('What I changed'), findsOneWidget);
      expect(find.text('Record by voice'), findsNothing, reason: 'would replace the copied recipe');

      // One way to save: no drafts.
      expect(find.text('Save draft'), findsNothing);
      expect(find.text('Publish'), findsNothing);
      final save = find.widgetWithText(FilledButton, 'Save');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(repo.saved, hasLength(1));
      final mine = repo.saved.single;
      expect((mine.title, mine.authorId, mine.parentRecipeId), ('Pasta e ceci della nonna', 'u1', 'r2'));
      expect(find.byType(RecipeEditorScreen), findsNothing);
      expect(tester.widget<RecipeDetailScreen>(find.byType(RecipeDetailScreen)).recipeId, mine.id);
    });

    testWidgets('$name: going back from "Make it my way" leaves nothing behind', (tester) async {
      final router = await pumpNotebook(tester, size: size, location: '/recipe/r2');
      final button = find.widgetWithText(TextButton, 'Make it my way');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(RecipeEditorScreen), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(RecipeEditorScreen), findsNothing);
      expect(tester.widget<RecipeDetailScreen>(find.byType(RecipeDetailScreen)).recipeId, 'r2');
      expect(repo.saved, isEmpty);
    });
  }

  testWidgets('every recipe drawing has a name, in English and Italian', (tester) async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l = lookupAppLocalizations(locale);
      final names = {for (final k in RecipeIcons.all) recipeIconLabel(l, k)};
      expect(names, hasLength(RecipeIcons.all.length), reason: '${locale.languageCode}: 12 different names');
      expect(names.intersection(RecipeIcons.all.toSet()), isEmpty, reason: 'no raw keys');
    }
  });

  testWidgets('the icon picker: choose, choose another, tap again for automatic', (tester) async {
    String? selected;
    final changes = <String?>[];
    await tester.pumpWidget(_app(StatefulBuilder(
      builder: (context, setState) => RecipeIconPicker(
        selected: selected,
        fallback: RecipeIcons.fallback(RecipeKind.sweet),
        onChanged: (key) {
          changes.add(key);
          setState(() => selected = key);
        },
      ),
    )));

    // Nothing chosen: the kind's drawing is the automatic one.
    expect(_choice('Cake (automatic)'), findsOneWidget);
    expect(find.byType(SvgPicture), findsNWidgets(12));

    await tester.tap(_choice('Tart'));
    await tester.pump();
    expect(changes, ['tart']);
    expect(tester.widget<Semantics>(_choice('Tart')).properties.selected, isTrue);
    expect(_choice('Cake'), findsOneWidget, reason: 'no longer marked automatic');

    await tester.tap(_choice('Jar'));
    await tester.pump();
    expect(changes, ['tart', 'jar']);
    expect(tester.widget<Semantics>(_choice('Tart')).properties.selected, isFalse);

    // The chosen one again: back to automatic.
    await tester.tap(_choice('Jar'));
    await tester.pump();
    expect(changes, ['tart', 'jar', null]);
    expect(_choice('Cake (automatic)'), findsOneWidget);

    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: the recipe page shows its drawing and the utensils with theirs', (tester) async {
      await pumpNotebook(tester, size: size, location: '/recipe/r1');
      expect(tester.takeException(), isNull);

      expect(find.text('Tiramisù della zia Carla'), findsOneWidget);
      final svgs = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).map(_asset).toList();
      expect(svgs, contains('assets/recipe_icons/cake.svg'));
      expect(find.bySemanticsLabel('Cake'), findsOneWidget);

      // Mixer, whisk and baking tin, each with its drawing.
      final utensils = tester.widgetList<UtensilIcon>(find.byType(UtensilIcon)).map((u) => u.utensil).toList();
      expect(utensils, ['mixer', 'whisk', 'baking_tin']);
      for (final label in ['Mixer', 'Whisk', 'Baking tin']) {
        expect(find.text(label), findsOneWidget);
      }

      // The ingredients and the method, numbered.
      expect(find.text('500 g mascarpone'), findsOneWidget);
      expect(find.text('1.'), findsOneWidget);
      expect(find.text('4.'), findsOneWidget);
    });
  }

  testWidgets('lists show each recipe with its drawing', (tester) async {
    // An empty search lists the latest recipes from everyone.
    await pumpNotebook(tester, location: '/search');
    final svgs = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).map(_asset).toList();
    expect(svgs, containsAll(['assets/recipe_icons/pizza.svg', 'assets/recipe_icons/fish.svg']));
    // "Ragù del giovedì" has no drawing chosen: the savoury default.
    expect(svgs, contains('assets/recipe_icons/pot.svg'));
  });

  testWidgets('the editor starts on the automatic drawing and picks one', (tester) async {
    await pumpNotebook(tester, location: '/new');
    expect(find.text('Record by voice'), findsOneWidget);
    expect(find.textContaining('Your voice is not saved'), findsOneWidget);
    expect(find.text('From a link'), findsOneWidget);
    expect(find.text('Drawing'), findsNothing, reason: 'no section of drawings on the page');

    // Only the drawing itself, faint; the twelve are behind it.
    final drawing = _choice('Change the drawing');
    expect(drawing, findsOneWidget);
    expect(tester.widget<Semantics>(drawing).properties.value, 'Pot (automatic)');
    expect(_choice('Fish'), findsNothing);
    String shown() => _asset(tester
        .widget<SvgPicture>(find.descendant(of: find.byType(RecipeIconMenu), matching: find.byType(SvgPicture)).first));
    expect(shown(), 'assets/recipe_icons/pot.svg');

    await tester.ensureVisible(drawing);
    await tester.tap(drawing);
    await tester.pumpAndSettle();
    expect(_choice('Pot (automatic)'), findsOneWidget);
    expect(find.textContaining('Tap it again'), findsOneWidget);

    // Picking one closes the menu and puts it on the page.
    await tester.tap(_choice('Fish'));
    await tester.pumpAndSettle();
    expect(_choice('Fish'), findsNothing);
    expect(tester.widget<Semantics>(drawing).properties.value, 'Fish');
    expect(shown(), 'assets/recipe_icons/fish.svg');

    // Tapping the chosen one again goes back to automatic.
    await tester.tap(drawing);
    await tester.pumpAndSettle();
    expect(tester.widget<Semantics>(_choice('Fish')).properties.selected, isTrue);
    await tester.tap(_choice('Fish'));
    await tester.pumpAndSettle();
    expect(tester.widget<Semantics>(drawing).properties.value, 'Pot (automatic)');
  });

  testWidgets('the drawing menu works from the keyboard', (tester) async {
    String? selected;
    await tester.pumpWidget(_app(StatefulBuilder(
      builder: (context, setState) => RecipeIconMenu(
        selected: selected,
        fallback: RecipeIcons.fallback(RecipeKind.savoury),
        onChanged: (key) => setState(() => selected = key),
      ),
    )));
    final drawing = _choice('Change the drawing');
    bool expanded() => tester.widget<Semantics>(drawing).properties.expanded == true;
    // Whether the keyboard focus is on (or in) what [f] finds.
    bool focusedOn(Finder f) {
      final focused = FocusManager.instance.primaryFocus?.context;
      return focused != null &&
          find.ancestor(of: find.byElementPredicate((e) => e == focused), matching: f).evaluate().isNotEmpty;
    }

    bool anchorFocused() => focusedOn(drawing);

    // Enter opens it, with the circled drawing focused.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(anchorFocused(), isTrue);
    expect(expanded(), isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(expanded(), isTrue);
    expect(focusedOn(_choice('Pot (automatic)')), isTrue);

    // Escape closes it and gives the focus back to the drawing.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(_choice('Fish'), findsNothing);
    expect(anchorFocused(), isTrue);

    // Tab to the next drawing and pick it with Enter.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(selected, 'pasta');
    expect(expanded(), isFalse);
    expect(anchorFocused(), isTrue);
  });

  testWidgets('the editor: a few words wait quietly after the method, the two ways to start side by side', (tester) async {
    bool aboutFieldShown() =>
        find.byWidgetPredicate((w) => w is RuledField && w.hint == 'Where it comes from, when you make it…').evaluate().isNotEmpty;

    for (final size in [const Size(1440, 900), const Size(390, 844)]) {
      await pumpNotebook(tester, size: size, location: '/new');
      expect(tester.takeException(), isNull);

      // Nothing between the title and the ingredients but the kind and
      // the servings; no note under the utensils.
      final title = tester.getTopLeft(find.byWidgetPredicate((w) => w is RuledField && w.hint == 'Name of the dish'));
      final about = tester.getTopLeft(find.text('A few words about it'));
      final method = tester.getTopLeft(find.text('Method'));
      expect(find.textContaining("What you'll need"), findsNothing);
      if (size.width > 1000) expect(about.dx, greaterThan(title.dx + 200), reason: '$size: on the method page');
      expect(about.dy, greaterThan(method.dy), reason: '$size: after the method');

      // One pencil line until it is opened, then the field, ready to write in.
      expect(aboutFieldShown(), isFalse, reason: '$size');
      await tester.ensureVisible(find.text('A few words about it'));
      await tester.tap(find.text('A few words about it'));
      await tester.pumpAndSettle();
      expect(aboutFieldShown(), isTrue, reason: '$size');
      expect(tester.testTextInput.hasAnyClients, isTrue, reason: '$size: focused');

      // One note for both buttons, which sit side by side when there is
      // room; a button that drops to the next line still stands on a rule.
      expect(find.textContaining('Your voice is not saved'), findsOneWidget);
      final voice = tester.getTopLeft(find.text('Record by voice'));
      final link = tester.getTopLeft(find.text('From a link'));
      if (link.dy == voice.dy) {
        expect(link.dx, greaterThan(voice.dx), reason: '$size');
      } else {
        expect((link.dy - voice.dy) % Rules.pitch, 0, reason: '$size');
      }
    }
  });

  testWidgets('the editor: a recipe with a few words shows them, open', (tester) async {
    await pumpNotebook(tester, location: '/recipe/r2');
    await tester.ensureVisible(find.widgetWithText(TextButton, 'Make it my way'));
    await tester.tap(find.widgetWithText(TextButton, 'Make it my way'));
    await tester.pumpAndSettle();
    expect(find.text('Thick, with a ladle of the chickpea water.'), findsOneWidget);
  });

  group('recipe page', () {
    Future<void> tapIt(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
      testWidgets('$name: credits the source with a link to it', (tester) async {
        final opened = <Uri>[];
        openExternalLink = (uri) async => opened.add(uri);
        await pumpNotebook(tester, size: size, location: '/recipe/r6');
        expect(tester.takeException(), isNull);
        await tapIt(tester, find.text('Adapted from giallozafferano.it'));
        expect(opened, [Uri.parse('https://www.giallozafferano.it/ricetta/crostata')]);
      });
    }

    testWidgets('says when it was written, after who wrote it', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r2');
      expect(find.textContaining('· December 4, 2026'), findsOneWidget);
    });

    testWidgets('says nothing about a source when there is none', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r2');
      expect(find.textContaining('Adapted from'), findsNothing);
    });

    testWidgets("Report sends someone else's recipe, with the reason, and thanks", (tester) async {
      await pumpNotebook(tester, location: '/recipe/r2');
      await tapIt(tester, find.widgetWithText(TextButton, 'Report'));
      expect(find.text('Report this recipe'), findsOneWidget);
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)),
          '  Copied word for word from a blog  ');
      await tapIt(tester, find.widgetWithText(FilledButton, 'Send'));

      expect(repo.reports, [(recipeId: 'r2', reason: 'Copied word for word from a blog')]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text("Thanks, we'll take a look."), findsOneWidget);
    });

    testWidgets('Report without a reason, or cancelled', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r2');
      await tapIt(tester, find.widgetWithText(TextButton, 'Report'));
      await tapIt(tester, find.widgetWithText(TextButton, 'Cancel'));
      expect(repo.reports, isEmpty);

      await tapIt(tester, find.widgetWithText(TextButton, 'Report'));
      await tapIt(tester, find.widgetWithText(FilledButton, 'Send'));
      expect(repo.reports, [(recipeId: 'r2', reason: null)]);
    });

    for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
      testWidgets('$name: Copy recipe, at the end, puts the page as text on the clipboard', (tester) async {
        final copied = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
          return null;
        });
        addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

        await pumpNotebook(tester, size: size, location: '/recipe/r2');
        await tapIt(tester, find.byTooltip('More people'));
        await tapIt(tester, find.widgetWithText(TextButton, 'Copy recipe'));

        expect(copied, hasLength(1));
        expect(copied.single, startsWith('*Pasta e ceci della nonna*\nRecipe by Nonna Lia'));
        expect(copied.single, contains('For 5 people'), reason: 'the servings on the page');
        expect(copied.single, contains('- 250 g ceci secchi'));
        expect(copied.single, contains('4. Cook the pasta in the chickpea water.'));
        expect(find.text('Recipe copied. Paste it in a message.'), findsOneWidget);
      });
    }

    testWidgets('Copy recipe on my own recipe too', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r12');
      expect(find.widgetWithText(TextButton, 'Copy recipe'), findsOneWidget);
    });

    testWidgets('no Report on my own recipe', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r12');
      expect(find.text('Adapted from blog.example.com'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Report'), findsNothing);
    });

    testWidgets('no "Make it my way" on my own recipe', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r12');
      expect(find.text('Adapted from blog.example.com'), findsOneWidget);
      expect(find.text('Make it my way'), findsNothing);
      expect(find.byTooltip('Edit'), findsOneWidget, reason: 'I edit my own recipe instead');
    });
  });

  group('from a link', () {
    const url = 'https://www.giallozafferano.it/ricetta/pasta-e-ceci';
    setUp(() {
      linkRecipeClient = (request) async => {
            'title': 'Pasta e ceci',
            'kind': 'savoury',
            'servings': 4,
            'description': '',
            'ingredients': ['200 g ceci', '250 g ditalini'],
            'steps': ['Cuoci i ceci.', 'Aggiungi la pasta.'],
            'utensils': ['pot'],
            'source_url': request.url ?? '',
          };
    });

    List<String> fields(WidgetTester tester) =>
        [for (final e in tester.widgetList<EditableText>(find.byType(EditableText))) e.controller.text];

    Future<void> tapText(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    Future<void> importLink(WidgetTester tester) async {
      await pumpNotebook(tester, location: '/new');
      await tapText(tester, find.text('From a link'));
      await tester.enterText(find.descendant(of: find.byType(LinkRecipeSheet), matching: find.byType(TextField)), url);
      await tapText(tester, find.widgetWithText(FilledButton, 'Read it'));
    }

    testWidgets('fills the page and credits the source', (tester) async {
      await importLink(tester);
      expect(find.byType(LinkRecipeSheet), findsNothing);
      expect(fields(tester), containsAll(['Pasta e ceci', '200 g ceci\n250 g ditalini']));
      expect(find.text('Source: giallozafferano.it'), findsOneWidget);
      expect(find.byTooltip('Remove the source'), findsOneWidget);
      expect(find.text('Filled in from the link. Check everything, then save.'), findsOneWidget);

      await tapText(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(repo.saved.single.sourceUrl, url);
    });

    testWidgets('a PDF fills the page with its description and no source', (tester) async {
      pickPdf = () async => PickedImage(Uint8List.fromList([0x25, 0x50, 0x44, 0x46]), 'torta.pdf', 'application/pdf');
      linkRecipeClient = (request) async => {
            'title': 'Torta di mele',
            'kind': 'sweet',
            'servings': 8,
            'description': 'La torta della nonna Pina.',
            'ingredients': ['3 mele', '200 g farina'],
            'steps': ['Sbucciare le mele.'],
            'utensils': ['oven'],
            'source_url': '',
          };
      await pumpNotebook(tester, location: '/new');
      await tapText(tester, find.text('From a link'));
      await tapText(tester, find.text('Upload a PDF'));

      expect(fields(tester), containsAll(['Torta di mele', 'La torta della nonna Pina.', '3 mele\n200 g farina']));
      expect(find.textContaining('Source:'), findsNothing);
      expect(find.text('Filled in. Check everything, then save.'), findsOneWidget);

      await tapText(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(repo.saved.single.sourceUrl, isNull);
    }, skip: true); // replaced in Task 3: the PDF now starts on the chooser

    testWidgets('the source can be removed before saving', (tester) async {
      await importLink(tester);
      await tapText(tester, find.byTooltip('Remove the source'));
      expect(find.text('Source: giallozafferano.it'), findsNothing);

      await tapText(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(repo.saved.single.sourceUrl, isNull);
    });

    testWidgets('a recipe recorded by voice after an import has no source', (tester) async {
      recordVoiceRecipe = (_) async => const RecipeDraft(
            title: 'La mia pasta',
            kind: 'savoury',
            servings: 2,
            description: '',
            ingredients: ['200 g pasta'],
            steps: ['Cuoci la pasta.'],
            utensils: [],
          );
      await importLink(tester);
      expect(find.text('Source: giallozafferano.it'), findsOneWidget);
      await tapText(tester, find.text('Record by voice'));
      expect(fields(tester), contains('La mia pasta'));
      expect(find.text('Source: giallozafferano.it'), findsNothing);

      await tapText(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(repo.saved.single.sourceUrl, isNull);
    });

    testWidgets('editing my recipe keeps its source', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r12/edit');
      expect(find.text('From a link'), findsNothing);
      expect(find.text('Source: blog.example.com'), findsOneWidget);
      await tapText(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(repo.saved.single.sourceUrl, 'https://blog.example.com/torta');
    });

    testWidgets('my version of a credited recipe keeps the credit, for good', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r6');
      await tapText(tester, find.widgetWithText(TextButton, 'Make it my way'));
      expect(find.text('From a link'), findsNothing);
      expect(find.text('Source: giallozafferano.it'), findsOneWidget);
      expect(find.byTooltip('Remove the source'), findsNothing);

      await tapText(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(repo.saved.single.sourceUrl, 'https://www.giallozafferano.it/ricetta/crostata');
    });
  });

  group('/new/write', () {
    const url = 'https://www.giallozafferano.it/ricetta/pasta-e-ceci';
    const draft = RecipeDraft(
      title: 'Pasta e ceci',
      kind: 'savoury',
      servings: 4,
      description: '',
      ingredients: ['200 g ceci', '250 g ditalini'],
      steps: ['Cuoci i ceci.', 'Aggiungi la pasta.'],
      utensils: ['pot'],
      sourceUrl: url,
    );

    List<String> fields(WidgetTester tester) =>
        [for (final e in tester.widgetList<EditableText>(find.byType(EditableText))) e.controller.text];

    Future<void> save(WidgetTester tester) async {
      final f = find.widgetWithText(FilledButton, 'Save');
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    testWidgets('an imported draft fills the page with its message', (tester) async {
      final router = await pumpNotebook(tester, location: '/mine');
      router.push('/new/write', extra: const ImportedDraft(draft));
      await tester.pumpAndSettle();

      expect(fields(tester), containsAll(['Pasta e ceci', '200 g ceci\n250 g ditalini']));
      expect(find.text('Filled in from the link. Check everything, then save.'), findsOneWidget);
      await save(tester);
      expect(repo.saved.single.sourceUrl, url);
    });

    testWidgets('a draft without a source says only "Filled in"', (tester) async {
      final router = await pumpNotebook(tester, location: '/mine');
      router.push('/new/write',
          extra: const ImportedDraft(RecipeDraft(
            title: 'Torta di mele',
            kind: 'sweet',
            servings: 8,
            description: 'La torta della nonna Pina.',
            ingredients: ['3 mele'],
            steps: ['Sbucciare le mele.'],
            utensils: [],
          )));
      await tester.pumpAndSettle();
      expect(fields(tester), containsAll(['Torta di mele', 'La torta della nonna Pina.']));
      expect(find.text('Filled in. Check everything, then save.'), findsOneWidget);
    });

    testWidgets('a recording fills the page with the voice message', (tester) async {
      final router = await pumpNotebook(tester, location: '/mine');
      router.push('/new/write', extra: const ImportedDraft(draft, byVoice: true));
      await tester.pumpAndSettle();
      expect(fields(tester), contains('Pasta e ceci'));
      expect(find.text('Written down from your recording. Check everything, then save.'), findsOneWidget);
    });

    testWidgets('saving pops with the new id', (tester) async {
      final router = await pumpNotebook(tester, location: '/mine');
      final id = router.push<String>('/new/write');
      await tester.pumpAndSettle();
      expect(fields(tester).every((t) => t.isEmpty), isTrue, reason: 'a blank page');

      Finder field(String hint) => find.descendant(
          of: find.byWidgetPredicate((w) => w is RuledField && w.hint == hint), matching: find.byType(EditableText));
      await tester.enterText(field('Name of the dish'), 'Pane');
      await tester.enterText(field('200 g flour\n2 eggs\nsalt to taste'), '500 g farina');
      await tester.ensureVisible(find.text('Savoury'));
      await tester.tap(find.text('Savoury'));
      await tester.pumpAndSettle();
      await save(tester);

      expect(await id, 'new1');
      expect(repo.saved.single.title, 'Pane');
    });
  });

  testWidgets('feedback: send is off until something is written, then thanks in place', (tester) async {
    final sent = <String>[];
    await tester.pumpWidget(_app(FeedbackNote(send: (body) async => sent.add(body))));

    FilledButton send() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Send'));
    expect(find.text('Tell us what you think'), findsOneWidget);
    expect(find.text('Only the person who made the app reads it.'), findsOneWidget);
    expect(send().onPressed, isNull);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(send().onPressed, isNull, reason: 'only spaces');

    await tester.enterText(find.byType(TextField), '  More cake recipes, please!  ');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();

    expect(sent, ['More cake recipes, please!']);
    expect(find.text('Thanks, sent.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(send().onPressed, isNull);

    // Writing again takes the thanks away.
    await tester.enterText(find.byType(TextField), 'One more thing');
    await tester.pump();
    expect(find.text('Thanks, sent.'), findsNothing);
  });

  testWidgets('feedback: an error is shown and the text is kept', (tester) async {
    await tester.pumpWidget(_app(FeedbackNote(send: (_) async => throw StateError('offline'))));
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
    expect(find.text('Thanks, sent.'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Hello');
  });

  testWidgets('the About page sends feedback through the repository', (tester) async {
    await pumpNotebook(tester, location: '/about');
    await tester.enterText(find.byType(TextField), 'Lovely notebook');
    await tester.pump();
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Send'));
    await tester.tap(find.widgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(repo.feedback, ['Lovely notebook']);
  });
}
