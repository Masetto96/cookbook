import 'dart:io';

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
import 'package:cookbook/ui/widgets/cook_avatar.dart';
import 'package:cookbook/ui/widgets/paper.dart';
import 'package:cookbook/ui/widgets/recipe_icon.dart';
import 'package:cookbook/ui/widgets/tag_words.dart';
import 'package:cookbook/ui/widgets/utensil_icon.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook, tab;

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

/// Scrolls to [f], taps it, and waits for the page to settle.
Future<void> tapText(WidgetTester tester, Finder f) async {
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

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: the "Make it my way" pill keeps off the tags above it, on a line of its own',
        (tester) async {
      // Pane di casa: someone else's, with tags.
      await pumpNotebook(tester, size: size, location: '/recipe/r9');
      expect(tester.takeException(), isNull);

      // Where a text's first line stands, on the screen. Flutter allows
      // asking for a baseline only during layout, or as its own checks do.
      double baseline(Finder text) {
        final box = tester.renderObject<RenderBox>(text);
        RenderObject.debugCheckingIntrinsics = true;
        try {
          return box.localToGlobal(Offset.zero).dy + box.getDistanceToBaseline(TextBaseline.alphabetic)!;
        } finally {
          RenderObject.debugCheckingIntrinsics = false;
        }
      }

      final tagsBaseline = baseline(find.descendant(of: find.byType(TagWords), matching: find.byType(RichText)).first);
      final pill = find.ancestor(of: find.text('Make it my way'), matching: find.byType(TextButton));
      // The outline is drawn 2 px inside the 48 px tap target.
      final pillTop = tester.getRect(pill).top + 2;
      expect(pillTop - tagsBaseline, greaterThanOrEqualTo(Rules.pitch - 4),
          reason: 'a full line between the tags and the pill');

      // The label still stands on a rule.
      expect((baseline(find.text('Make it my way')) - tagsBaseline) % Rules.pitch, lessThan(0.5));
    });
  }

  testWidgets('every recipe drawing has a name, in English and Italian', (tester) async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l = lookupAppLocalizations(locale);
      final names = {for (final k in RecipeIcons.all) recipeIconLabel(l, k)};
      expect(names, hasLength(RecipeIcons.all.length), reason: '${locale.languageCode}: 18 different names');
      expect(names.intersection(RecipeIcons.all.toSet()), isEmpty, reason: 'no raw keys');
    }
  });

  test('eighteen recipe drawings, each a small line drawing', () {
    expect(RecipeIcons.all, [
      // New ones go at the end.
      'pot', 'pasta', 'soup', 'bread', 'pizza', 'fish', 'meat', 'salad', 'cake', 'biscuits', 'tart', 'jar',
      'rice', 'legumes', 'ovendish', 'greens', 'burger', 'saucepan',
    ]);
    for (final k in RecipeIcons.all) {
      final svg = File('assets/recipe_icons/$k.svg').readAsStringSync();
      expect(svg, contains('viewBox="0 0 48 48"'), reason: k);
      expect(svg, contains('stroke-width="2.5"'), reason: k);
      expect(svg, isNot(contains('fill="#')), reason: '$k: lines only');
      expect(svg.length, lessThan(4000), reason: '$k: small');
    }
  });

  testWidgets('a drawing this app does not know is shown as the pot, an unknown ink as ink', (tester) async {
    await tester.pumpWidget(_app(const RecipeIcon('sushi', colorKey: 'neon')));
    final svg = tester.widget<SvgPicture>(find.byType(SvgPicture));
    expect(_asset(svg), 'assets/recipe_icons/pot.svg');
    expect(svg.colorFilter, const ColorFilter.mode(Palette.twilightIndigo, BlendMode.srcIn));
    expect(tester.takeException(), isNull);

    // The editor's menu opens on it all the same: nothing circled, anything can be picked.
    String? selected = 'sushi';
    await tester.pumpWidget(_app(StatefulBuilder(
      builder: (context, setState) => RecipeIconMenu(
        selected: selected,
        fallback: 'pot',
        color: 'neon',
        onChanged: (key) => setState(() => selected = key),
        onColorChanged: (_) {},
      ),
    )));
    await tester.tap(_choice('Change the drawing'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(_choice('Saucepan'));
    await tester.pumpAndSettle();
    expect(selected, 'saucepan');
  });

  testWidgets('the drawing menu shows eighteen drawings, six to a row, on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(RecipeIconMenu(selected: 'rice', fallback: 'pot', onChanged: (_) {})));
    await tester.tap(_choice('Change the drawing'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final l = lookupAppLocalizations(const Locale('en'));
    final rects = [for (final k in RecipeIcons.all) tester.getRect(_choice(recipeIconLabel(l, k)))];
    expect({for (final r in rects) r.top}, hasLength(3), reason: 'three rows');
    for (final r in rects) {
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(320));
      expect(r.height, greaterThanOrEqualTo(44));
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
    expect(find.byType(SvgPicture), findsNWidgets(18));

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

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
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

  test('a recipe card keeps a drawing or ink this app does not know, so that an edit does not erase it', () {
    RecipeCard card({Object? icon, Object? color}) => RecipeCard.fromMap({
          'id': 'r',
          'author_id': 'u',
          'author_username': 'u',
          'author_display_name': 'U',
          'title': 'T',
          'icon': icon,
          'icon_color': color,
        });
    expect(card(color: 'plum').iconColor, 'plum');
    expect(card(icon: 'rice').icon, 'rice');
    // Saved by a newer app: kept as they are (drawn as the pot, in ink).
    expect(card(icon: 'sushi').icon, 'sushi');
    expect(card(color: 'neon').iconColor, 'neon');
    // Ink itself is the default; what is not a key at all is dropped.
    for (final odd in ['', 'ink', null, 3]) {
      expect(card(color: odd).iconColor, isNull, reason: '$odd');
    }
    for (final odd in ['', null, 3]) {
      expect(card(icon: odd).icon, isNull, reason: '$odd');
    }
    // A sweet recipe shows the cake for a drawing it doesn't know, as before.
    final sweet = RecipeCard.fromMap({
      'id': 'r', 'author_id': 'u', 'author_username': 'u', 'author_display_name': 'U', 'title': 'T',
      'kind': 'sweet', 'icon': 'cupcake',
    });
    expect((sweet.icon, sweet.iconKey), ('cupcake', 'cake'));
    // Never read out by its raw key: by what is drawn.
    final l = lookupAppLocalizations(const Locale('en'));
    expect(recipeIconLabel(l, 'sushi'), 'Pot');
    expect(inkLabel(l, 'neon'), 'Blue-black');
  });

  ColorFilter? drawnIn(WidgetTester tester, Finder icon) =>
      tester.widget<SvgPicture>(find.descendant(of: icon, matching: find.byType(SvgPicture))).colorFilter;
  ColorFilter ink(Color? c) => ColorFilter.mode(c!, BlendMode.srcIn);

  for (final (mode, inks) in [(ThemeMode.light, avatarColors), (ThemeMode.dark, avatarColorsNight)]) {
    testWidgets('${mode.name}: lists draw each recipe in its ink', (tester) async {
      themeMode.value = mode;
      await pumpNotebook(tester, location: '/search');
      Finder iconOf(String key) =>
          find.byWidgetPredicate((w) => w is RecipeIcon && w.iconKey == key).first;
      // The pizza is in tomato; the fish has no ink chosen: the notebook's.
      expect(tester.widget<RecipeIcon>(iconOf('pizza')).colorKey, 'tomato');
      expect(drawnIn(tester, iconOf('pizza')), ink(inks['tomato']));
      expect(drawnIn(tester, iconOf('fish')), ink(inks['ink']));
    });
  }

  testWidgets('the recipe page draws its drawing in its ink', (tester) async {
    await pumpNotebook(tester, location: '/recipe/r3');
    final icon = find.byType(RecipeIcon).first;
    expect(tester.widget<RecipeIcon>(icon).colorKey, 'tomato');
    expect(drawnIn(tester, icon), ink(avatarColors['tomato']));
  });

  testWidgets('the editor starts on the automatic drawing and picks one', (tester) async {
    await pumpNotebook(tester, location: '/new/write');
    // The ways to start are on the page before: this one is for writing.
    expect(find.text('Record by voice'), findsNothing);
    expect(find.text('From a link'), findsNothing);
    expect(find.text('Drawing'), findsNothing, reason: 'no section of drawings on the page');

    // Only the drawing itself, faint; the eighteen are behind it.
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

  testWidgets('the ink picker: ink is the default, choose one, back to ink', (tester) async {
    String? selected;
    final changes = <String?>[];
    await tester.pumpWidget(_app(StatefulBuilder(
      builder: (context, setState) => RecipeInkPicker(
        selected: selected,
        onChanged: (c) {
          changes.add(c);
          setState(() => selected = c);
        },
      ),
    )));
    bool isSelected(String label) => tester.widget<Semantics>(_choice(label)).properties.selected == true;

    for (final label in ['Blue-black', 'Tomato', 'Basil', 'Saffron', 'Plum', 'Olive']) {
      expect(_choice(label), findsOneWidget, reason: label);
    }
    expect(isSelected('Blue-black'), isTrue, reason: 'nothing chosen is ink');

    await tester.tap(_choice('Basil'));
    await tester.pump();
    expect(changes, ['basil']);
    expect(isSelected('Basil'), isTrue);
    expect(isSelected('Blue-black'), isFalse);

    // Ink is stored as nothing chosen.
    await tester.tap(_choice('Blue-black'));
    await tester.pump();
    expect(changes, ['basil', null]);
    expect(isSelected('Blue-black'), isTrue);

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });

  testWidgets('the editor: picking an ink keeps the menu open and recolours the drawings', (tester) async {
    await pumpNotebook(tester, location: '/new/write');
    final drawing = _choice('Change the drawing');
    ColorFilter? anchorInk() => tester
        .widget<SvgPicture>(find.descendant(of: find.byType(RecipeIconMenu), matching: find.byType(SvgPicture)).first)
        .colorFilter;
    ColorFilter? inkOf(String choice) =>
        tester.widget<SvgPicture>(find.descendant(of: _choice(choice), matching: find.byType(SvgPicture))).colorFilter;
    final plum = avatarColors['plum']!;

    await tester.ensureVisible(drawing);
    await tester.tap(drawing);
    await tester.pumpAndSettle();
    // Every drawing and ink in the menu is big enough to tap.
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tester.tap(_choice('Plum'));
    await tester.pumpAndSettle();

    // Still open, every drawing now in plum; the automatic one on the page stays faint.
    expect(_choice('Fish'), findsOneWidget);
    expect(tester.widget<Semantics>(_choice('Plum')).properties.selected, isTrue);
    expect(inkOf('Fish'), ColorFilter.mode(plum.withValues(alpha: 0.72), BlendMode.srcIn));
    expect(inkOf('Pot (automatic)'), ColorFilter.mode(plum, BlendMode.srcIn));
    expect(anchorInk(), ColorFilter.mode(plum.withValues(alpha: 0.6), BlendMode.srcIn));

    // A drawing still closes it, and stands on the page in plum.
    await tester.tap(_choice('Fish'));
    await tester.pumpAndSettle();
    expect(_choice('Fish'), findsNothing);
    expect(anchorInk(), ColorFilter.mode(plum, BlendMode.srcIn));
  });

  group('the ink is saved', () {
    Future<void> tapText(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    testWidgets('editing my recipe keeps its ink', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r12/edit');
      await tapText(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(repo.saved.single.iconColor, 'saffron');
    });

    testWidgets('editing my recipe changes its ink, or back to ink', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r12/edit');
      await tapText(tester, _choice('Change the drawing'));
      await tapText(tester, _choice('Basil'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tapText(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(repo.saved.last.iconColor, 'basil');

      await pumpNotebook(tester, location: '/recipe/r12/edit');
      await tapText(tester, _choice('Change the drawing'));
      await tapText(tester, _choice('Blue-black'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tapText(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(repo.saved.last.iconColor, isNull);
    });

    testWidgets('"Make it my way" starts in the original\'s ink', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r3');
      await tapText(tester, find.widgetWithText(TextButton, 'Make it my way'));
      await tapText(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(repo.saved.single.iconColor, 'tomato');
    });
  });

  group('the time', () {
    Finder box(String label) => find.descendant(
        of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label),
        matching: find.byType(EditableText));
    String text(WidgetTester tester, String label) => tester.widget<EditableText>(box(label)).controller.text;

    Future<void> save(WidgetTester tester) async {
      final f = find.widgetWithText(FilledButton, 'Save');
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    testWidgets('around a time blank, a tap brings the keyboard back after Back hid it', (tester) async {
      await pumpNotebook(tester, size: const Size(390, 844), location: '/new/write');
      // Mid-screen: at the top it would sit under the notebook's top bar.
      Scrollable.ensureVisible(tester.element(box('Hours')), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.enterText(box('Hours'), '1');
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      // Android's Back hides the keyboard; the blank keeps its focus.
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      await tester.pump();
      expect(tester.testTextInput.isVisible, isFalse);
      expect(tester.widget<EditableText>(box('Hours')).focusNode.hasFocus, isTrue);

      // Under the line of writing, still inside the 48 px place to tap.
      final field = tester.getRect(box('Hours'));
      await tester.tapAt(Offset(field.center.dx, field.bottom + 4));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets('the recipe page shows it with the servings, or nothing', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r2');
      expect(find.text('Savoury · 1 h 30 min'), findsOneWidget);
      expect(find.text('For 4 people'), findsOneWidget);

      await pumpNotebook(tester, location: '/recipe/r3');
      expect(find.text('Savoury · For 4 people'), findsOneWidget);
    });

    testWidgets('editing a recipe shows its time and saves it', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r2/edit');
      expect((text(tester, 'Hours'), text(tester, 'Minutes')), ('1', '30'));
      await save(tester);
      expect(repo.saved.last.totalMinutes, 90);

      await pumpNotebook(tester, location: '/recipe/r2/edit');
      await tester.enterText(box('Hours'), '');
      await tester.enterText(box('Minutes'), '45');
      await save(tester);
      expect(repo.saved.last.totalMinutes, 45);

      await pumpNotebook(tester, location: '/recipe/r2/edit');
      await tester.enterText(box('Hours'), '');
      await tester.enterText(box('Minutes'), '');
      await save(tester);
      expect(repo.saved.last.totalMinutes, isNull, reason: 'empty boxes: no time');
    });

    testWidgets('a recipe without a time starts with empty boxes and saves none', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r12/edit');
      expect((text(tester, 'Hours'), text(tester, 'Minutes')), ('', ''));
      await save(tester);
      expect(repo.saved.single.totalMinutes, isNull);
    });

    testWidgets('the boxes take digits only, minutes up to 59, hours up to a week', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r12/edit');
      await tester.enterText(box('Minutes'), '5a');
      expect(text(tester, 'Minutes'), '5');
      await tester.enterText(box('Minutes'), '75');
      expect(text(tester, 'Minutes'), '5', reason: 'over 59 is refused');
      await tester.enterText(box('Hours'), '169');
      expect(text(tester, 'Hours'), '', reason: 'over a week is refused');
      await tester.enterText(box('Hours'), '168');
      await save(tester);
      expect(repo.saved.single.totalMinutes, maxTotalMinutes, reason: '168 h 5 min is cut to a week');
    });

    testWidgets('"Make it my way" starts with the original\'s time', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r2');
      final f = find.widgetWithText(TextButton, 'Make it my way');
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
      expect((text(tester, 'Hours'), text(tester, 'Minutes')), ('1', '30'));
      await save(tester);
      expect(repo.saved.single.totalMinutes, 90);
    });

    testWidgets('changing only the time asks before leaving', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r2/edit');
      await tester.enterText(box('Minutes'), '45');
      await tester.pump();
      await tester.tap(tab('Friends'));
      await tester.pumpAndSettle();
      expect(find.text("You're writing a recipe. Leave this page?"), findsOneWidget);
    });

    testWidgets('an imported draft fills in its time', (tester) async {
      final router = await pumpNotebook(tester, location: '/mine');
      router.push('/new/write',
          extra: const ImportedDraft(RecipeDraft(
            title: 'Pane',
            kind: 'savoury',
            servings: 8,
            totalMinutes: 75,
            description: '',
            ingredients: ['500 g farina'],
            steps: ['Impasta.'],
            utensils: [],
          )));
      await tester.pumpAndSettle();
      expect((text(tester, 'Hours'), text(tester, 'Minutes')), ('1', '15'));
    });
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('the drawing menu shows twelve inks, six to a row, on a small phone, text at ${scale}x', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      String? color;
      await tester.pumpWidget(MediaQuery(
        data: MediaQueryData(size: const Size(320, 640), textScaler: TextScaler.linear(scale)),
        child: _app(StatefulBuilder(
          builder: (context, setState) => RecipeIconMenu(
            selected: null,
            fallback: 'pot',
            onChanged: (_) {},
            color: color,
            onColorChanged: (c) => setState(() => color = c),
          ),
        )),
      ));
      await tester.tap(_choice('Change the drawing'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      const names = [
        'Blue-black', 'Tomato', 'Basil', 'Saffron', 'Plum', 'Olive', //
        'Berry', 'Paprika', 'Cocoa', 'Sea', 'Blueberry', 'Lavender',
      ];
      final rects = [for (final n in names) tester.getRect(_choice(n))];
      expect({for (final r in rects) r.top}, hasLength(2), reason: 'two rows');
      expect(rects.where((r) => r.top == rects.first.top), hasLength(6));
      for (final r in rects) {
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.right, lessThanOrEqualTo(320));
        expect(r.width, greaterThanOrEqualTo(44));
      }

      await tester.tap(_choice('Sea'));
      await tester.pumpAndSettle();
      expect(color, 'sea');
    });
  }

  testWidgets('a drawing or ink this app does not know: the menu offers what is shown, focused and circled',
      (tester) async {
    // Saved by a newer app: drawn as the kind's drawing (the cake) in ink.
    await tester.pumpWidget(_app(RecipeIconMenu(
      selected: 'sushi',
      fallback: 'cake',
      color: 'neon',
      onChanged: (_) {},
      onColorChanged: (_) {},
    )));
    final drawing = _choice('Change the drawing');
    expect(tester.widget<Semantics>(drawing).properties.value, 'Cake (automatic)');
    expect(_asset(tester.widget<SvgPicture>(
            find.descendant(of: find.byType(RecipeIconMenu), matching: find.byType(SvgPicture)).first)),
        'assets/recipe_icons/cake.svg');

    await tester.tap(drawing);
    await tester.pumpAndSettle();
    // The keyboard lands in the menu, on the drawing shown.
    final focused = FocusManager.instance.primaryFocus?.context;
    expect(focused, isNotNull);
    expect(
        find.ancestor(of: find.byElementPredicate((e) => e == focused), matching: _choice('Cake (automatic)')),
        findsOneWidget);
    // The ink shown is the one circled.
    expect(tester.widget<Semantics>(_choice('Blue-black')).properties.selected, isTrue);
  });

  testWidgets('the keyboard focus ring sits inside the option, clear of its neighbours', (tester) async {
    // The options touch (six to a row on a 320 px phone), so a ring drawn on
    // the edge would meet the next option's circle.
    final focusRing = find.byWidgetPredicate((w) =>
        w is DecoratedBox &&
        w.decoration is ShapeDecoration &&
        (w.decoration as ShapeDecoration).shape is CircleBorder &&
        ((w.decoration as ShapeDecoration).shape as CircleBorder).side != BorderSide.none);
    void expectInside(String option) {
      expect(focusRing, findsOneWidget, reason: option);
      final ring = tester.getRect(focusRing);
      final box = tester.getRect(_choice(option));
      expect(ring.left - box.left, greaterThanOrEqualTo(2), reason: option);
      expect(box.right - ring.right, greaterThanOrEqualTo(2), reason: option);
      expect(ring.top - box.top, greaterThanOrEqualTo(2), reason: option);
      expect(box.bottom - ring.bottom, greaterThanOrEqualTo(2), reason: option);
    }

    await tester.pumpWidget(_app(RecipeIconPicker(selected: null, fallback: 'pot', autofocus: true, onChanged: (_) {})));
    await tester.pump();
    expectInside('Pot (automatic)');

    await tester.pumpWidget(_app(RecipeInkPicker(selected: null, onChanged: (_) {})));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expectInside('Blue-black');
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

  testWidgets('the editor: a few words wait quietly after the method', (tester) async {
    bool aboutFieldShown() =>
        find.byWidgetPredicate((w) => w is RuledField && w.hint == 'Where it comes from, when you make it…').evaluate().isNotEmpty;

    for (final size in [const Size(1440, 900), const Size(390, 844)]) {
      await pumpNotebook(tester, size: size, location: '/new/write');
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
      await tapIt(tester, find.widgetWithText(TextButton, 'Spam'));
      await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)),
          '  Copied word for word from a blog  ');
      await tapIt(tester, find.widgetWithText(FilledButton, 'Send'));

      expect(repo.reports, [
        (kind: ReportKind.recipe, targetId: 'r2', reason: 'spam', note: 'Copied word for word from a blog')
      ]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text("Thanks, we'll take a look."), findsOneWidget);
    });

    testWidgets('Report without a note, or cancelled', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r2');
      await tapIt(tester, find.widgetWithText(TextButton, 'Report'));
      await tapIt(tester, find.widgetWithText(TextButton, 'Cancel'));
      expect(repo.reports, isEmpty);

      await tapIt(tester, find.widgetWithText(TextButton, 'Report'));
      await tapIt(tester, find.widgetWithText(TextButton, 'Illegal'));
      await tapIt(tester, find.widgetWithText(FilledButton, 'Send'));
      expect(repo.reports, [(kind: ReportKind.recipe, targetId: 'r2', reason: 'illegal', note: null)]);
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

    testWidgets('the source can be removed before saving', (tester) async {
      await importLink(tester);
      await tapText(tester, find.byTooltip('Remove the source'));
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

  group('tags', () {
    bool? toggled(WidgetTester tester, String label) => tester
        .widget<Semantics>(find
            .ancestor(
              of: find.widgetWithText(TextButton, label),
              matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.toggled != null),
            )
            .first)
        .properties
        .toggled;

    testWidgets('the editor: tick what kind of dish it is; saved in the list\'s order', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r5/edit');
      expect(find.text('Tags'), findsOneWidget);
      expect(toggled(tester, 'Vegetarian'), isFalse);
      // Profile-only tastes are not offered for a recipe.
      expect(find.text('Big tables'), findsNothing);

      await tapText(tester, find.widgetWithText(TextButton, 'Slow'));
      await tapText(tester, find.widgetWithText(TextButton, 'Meat'));
      await tapText(tester, find.widgetWithText(TextButton, 'Spicy'));
      await tapText(tester, find.widgetWithText(TextButton, 'Spicy')); // and off again
      expect(toggled(tester, 'Meat'), isTrue);
      expect(toggled(tester, 'Spicy'), isFalse);

      await tapText(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(repo.saved.single.tags, ['meat', 'slow']);
    });

    testWidgets('ticking only a tag asks before leaving', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r5/edit');
      await tapText(tester, find.widgetWithText(TextButton, 'Meat'));
      await tester.tap(find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.button == true && w.properties.label == 'Friends'));
      await tester.pumpAndSettle();
      expect(find.text("You're writing a recipe. Leave this page?"), findsOneWidget);
    });

    testWidgets('my version starts with the original\'s tags', (tester) async {
      await pumpNotebook(tester, location: '/recipe/r9');
      await tapText(tester, find.widgetWithText(TextButton, 'Make it my way'));
      expect(toggled(tester, 'Vegetarian'), isTrue);
      expect(toggled(tester, 'Baking'), isTrue);
      expect(toggled(tester, 'Meat'), isFalse);

      await tapText(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(repo.saved.single.tags, ['vegetarian', 'baking']);
    });

    for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
      testWidgets('$name: the editor\'s tags fit and are big enough to tap', (tester) async {
        await pumpNotebook(tester, size: size, location: '/recipe/r5/edit');
        expect(tester.takeException(), isNull);
        // (The page's small time boxes rule out the whole-page guideline.)
        final words = find.descendant(of: find.byType(WordToggles), matching: find.byType(TextButton));
        expect(words, findsNWidgets(RecipeTag.all.length));
        for (final e in words.evaluate()) {
          expect(e.size!.height, greaterThanOrEqualTo(44));
          expect(e.size!.width, greaterThanOrEqualTo(44));
        }
      });

      testWidgets('$name: the recipe page says its tags, and nothing without any', (tester) async {
        await pumpNotebook(tester, size: size, location: '/recipe/r9');
        expect(tester.takeException(), isNull);
        expect(find.text('Vegetarian · Baking'), findsOneWidget);

        await pumpNotebook(tester, size: size, location: '/recipe/r1');
        expect(find.textContaining('Vegetarian'), findsNothing);
        expect(find.text('Tags'), findsNothing);
      });
    }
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

    testWidgets('phone: saving with something missing scrolls up to the first problem, said aloud', (tester) async {
      final handle = tester.ensureSemantics();
      final router = await pumpNotebook(tester, size: const Size(390, 844), location: '/mine');
      router.push('/new/write');
      await tester.pumpAndSettle();
      await save(tester); // at the bottom of the page: the name is far above
      expect(repo.saved, isEmpty);
      final problem = find.text('Required').first;
      expect(problem, findsOneWidget);
      final y = tester.getRect(problem).center.dy;
      expect(y, inExclusiveRange(0, 844), reason: 'scrolled into sight');
      // "Choose savoury or sweet." is read out when it appears.
      final kind = find.bySemanticsLabel('Choose savoury or sweet.');
      await tester.ensureVisible(kind);
      expect(tester.getSemantics(kind), isSemantics(isLiveRegion: true));
      handle.dispose();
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

  testWidgets('feedback: over the daily limit says so, and the text is kept', (tester) async {
    await tester.pumpWidget(_app(FeedbackNote(
        send: (_) async => throw const PostgrestException(message: 'daily_limit', details: 'feedback'))));
    await tester.enterText(find.byType(TextField), 'Hello again');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Send'));
    await tester.pumpAndSettle();
    expect(find.text("That's a lot of messages for one day. Try again tomorrow."), findsOneWidget);
    expect(find.text('Thanks, sent.'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Hello again');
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

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: the About page links to the code on GitHub and to Ko-fi', (tester) async {
      final opened = <Uri>[];
      openExternalLink = (uri) async => opened.add(uri);
      await pumpNotebook(tester, size: size, location: '/about');
      expect(tester.takeException(), isNull);

      expect(find.textContaining('The cookbook is free and always will be'), findsOneWidget);

      final github = find.widgetWithText(OutlinedButton, 'Code on GitHub');
      await tester.ensureVisible(github);
      await tester.tap(github);
      await tester.pumpAndSettle();

      final kofi = find.widgetWithText(OutlinedButton, 'Buy me a coffee');
      await tester.ensureVisible(kofi);
      await tester.tap(kofi);
      await tester.pumpAndSettle();

      expect(opened, [Uri.parse('https://github.com/Masetto96/cookbook'), Uri.parse('https://ko-fi.com/ricettario')]);
    });
  }
}
