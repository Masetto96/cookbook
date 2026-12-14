import 'dart:io';

import 'package:cookbook/data/models.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/cook_avatar.dart';
import 'package:cookbook/ui/widgets/recipe_icon.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/contrast.dart';

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: Center(child: child)));

SvgPicture _svg(WidgetTester tester) => tester.widget<SvgPicture>(find.byType(SvgPicture));

String _asset(SvgPicture svg) => (svg.bytesLoader as SvgAssetLoader).assetName;

// A drawing or ink in the picker, by its name.
Finder _option(String label) =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.button == true && w.properties.label == label);

void main() {
  test('fourteen drawings to pick from, each with a name in the four languages', () {
    expect(avatarKeys, [
      // The first five keep their place: a cook's ring is drawn from it.
      'spoon', 'whisk', 'moka', 'lemon', 'garlic',
      'tomato', 'chili', 'mushroom', 'cheese', 'rolling_pin', 'broccoli', 'carrot', 'olives', 'apple',
    ]);
    expect(AvatarPicker.defaultDrawingNames.keys, avatarKeys);
    for (final locale in AppLocalizations.supportedLocales) {
      final l = lookupAppLocalizations(locale);
      final names = {for (final k in avatarKeys) avatarLabel(l, k)};
      expect(names, hasLength(avatarKeys.length), reason: '${locale.languageCode}: 14 different names');
      expect(names.intersection(avatarKeys.toSet()), isEmpty, reason: '${locale.languageCode}: no raw keys');
    }
    expect(avatarLabel(lookupAppLocalizations(const Locale('en')), 'cleaver'), 'cleaver');
  });

  const inkKeys = [
    'ink', 'tomato', 'basil', 'saffron', 'plum', 'olive', //
    'berry', 'paprika', 'cocoa', 'sea', 'blueberry', 'lavender',
  ];

  test('twelve inks, the same for avatars and recipes, readable on both papers', () {
    // The first six keep their place: an ink's ring is drawn from it.
    expect(avatarColors.keys, inkKeys);
    expect(avatarColorsNight.keys, inkKeys);
    expect(RecipeIconColors.all, inkKeys);
    expect(AvatarPicker.defaultColorNames.keys, inkKeys);
    for (final k in inkKeys) {
      expect(contrast(avatarColors[k]!, Palette.cream), greaterThanOrEqualTo(5.0), reason: '$k by day');
      expect(contrast(avatarColorsNight[k]!, Palette.nightPaper), greaterThanOrEqualTo(6.0), reason: '$k by night');
    }
  });

  test('every ink has its own name in the four languages', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l = lookupAppLocalizations(locale);
      final names = {for (final k in inkKeys) inkLabel(l, k)};
      expect(names, hasLength(12), reason: locale.languageCode);
      expect(names.intersection(inkKeys.toSet()), isEmpty, reason: '${locale.languageCode}: no raw keys');
    }
  });

  testWidgets('every ink is drawn in its night colour at night, on avatars and recipe drawings', (tester) async {
    Widget night(Widget child) =>
        MaterialApp(theme: buildNotebookTheme(Brightness.dark), home: Scaffold(body: Center(child: child)));
    expect(avatarColorsNight['sea'], const Color(0xFF8FCBD6));
    for (final MapEntry(key: k, value: c) in avatarColorsNight.entries) {
      final filter = ColorFilter.mode(c, BlendMode.srcIn);
      await tester.pumpWidget(night(CookAvatar(avatarKey: 'spoon', colorKey: k)));
      expect(_svg(tester).colorFilter, filter, reason: '$k avatar');
      await tester.pumpWidget(night(RecipeIcon('pot', colorKey: k)));
      expect(_svg(tester).colorFilter, filter, reason: '$k recipe');
    }
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('the picker fits a small phone with every drawing and ink, text at ${scale}x', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: AvatarPicker(onChanged: (k, c) {}),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      // Every drawing and every ink (the tomato is both: .first and .last).
      for (final option in [
        for (final name in AvatarPicker.defaultDrawingNames.values) _option(name).first,
        for (final name in AvatarPicker.defaultColorNames.values) _option(name).last,
      ]) {
        final rect = tester.getRect(option);
        expect(rect.width, greaterThanOrEqualTo(44), reason: '$option');
        expect(rect.height, greaterThanOrEqualTo(44), reason: '$option');
        expect(rect.left, greaterThanOrEqualTo(0), reason: '$option');
        expect(rect.right, lessThanOrEqualTo(320), reason: '$option');
      }
      expect(_option('Lavender'), findsOneWidget);
    });
  }

  testWidgets('every drawing renders in every ink', (tester) async {
    for (final key in avatarKeys) {
      for (final MapEntry(key: color, value: ink) in avatarColors.entries) {
        await tester.pumpWidget(_app(CookAvatar(avatarKey: key, colorKey: color, size: 48)));
        expect(tester.takeException(), isNull);
        final svg = _svg(tester);
        expect(_asset(svg), 'assets/avatars/$key.svg');
        expect(svg.colorFilter, ColorFilter.mode(ink, BlendMode.srcIn));
        expect(tester.getSize(find.byType(CookAvatar)), const Size.square(48));
      }
    }
  });

  testWidgets('unknown keys fall back to the spoon in ink', (tester) async {
    await tester.pumpWidget(_app(const CookAvatar(avatarKey: 'cleaver', colorKey: 'neon')));
    final svg = _svg(tester);
    expect(_asset(svg), 'assets/avatars/spoon.svg');
    expect(svg.colorFilter, const ColorFilter.mode(Palette.twilightIndigo, BlendMode.srcIn));
    expect(tester.getSize(find.byType(CookAvatar)), const Size.square(40));
  });

  testWidgets('the logo renders, in ink unless told otherwise', (tester) async {
    await tester.pumpWidget(_app(const AppLogo(size: 32)));
    expect(_asset(_svg(tester)), 'assets/logo.svg');
    expect(_svg(tester).colorFilter, const ColorFilter.mode(Palette.twilightIndigo, BlendMode.srcIn));
    expect(tester.getSize(find.byType(AppLogo)), const Size.square(32));

    await tester.pumpWidget(_app(const AppLogo(color: Palette.cream)));
    expect(_svg(tester).colorFilter, const ColorFilter.mode(Palette.cream, BlendMode.srcIn));
  });

  testWidgets('the coloured logo keeps its own colours', (tester) async {
    await tester.pumpWidget(_app(const AppLogo.coloured(size: 120)));
    expect(tester.takeException(), isNull);
    expect(_asset(_svg(tester)), 'assets/logo_colour.svg');
    expect(_svg(tester).colorFilter, isNull);
    expect(tester.getSize(find.byType(AppLogo)), const Size.square(120));
  });

  testWidgets('the picker reports each change and previews it', (tester) async {
    final changes = <(String, String)>[];
    await tester.pumpWidget(_app(AvatarPicker(
      initialKey: 'moka',
      initialColor: 'basil',
      onChanged: (k, c) => changes.add((k, c)),
    )));

    CookAvatar preview() => tester.widget<CookAvatar>(find.byType(CookAvatar));
    expect((preview().avatarKey, preview().colorKey), ('moka', 'basil'));

    await tester.tap(_option('Whisk'));
    await tester.pump();
    expect(changes, [('whisk', 'basil')]);

    await tester.tap(_option('Plum'));
    await tester.pump();
    expect(changes, [('whisk', 'basil'), ('whisk', 'plum')]);
    expect((preview().avatarKey, preview().colorKey), ('whisk', 'plum'));

    // Choosing what is already chosen changes nothing.
    await tester.tap(_option('Plum'));
    await tester.pump();
    expect(changes, hasLength(2));
  });

  testWidgets('an ink or drawing this app does not know is kept when only the other one changes', (tester) async {
    final changes = <(String, String)>[];
    await tester.pumpWidget(_app(AvatarPicker(
      initialKey: 'cleaver',
      initialColor: 'mint',
      onChanged: (k, c) => changes.add((k, c)),
    )));
    // Shown, and circled, as the spoon in ink.
    expect(tester.widget<Semantics>(_option('Wooden spoon')).properties.selected, isTrue);
    expect(tester.widget<Semantics>(_option('Ink')).properties.selected, isTrue);

    await tester.tap(_option('Whisk'));
    await tester.pump();
    expect(changes.last, ('whisk', 'mint'));

    await tester.pumpWidget(_app(AvatarPicker(
      key: const ValueKey('again'),
      initialKey: 'cleaver',
      initialColor: 'mint',
      onChanged: (k, c) => changes.add((k, c)),
    )));
    await tester.tap(_option('Sea'));
    await tester.pump();
    expect(changes.last, ('cleaver', 'sea'));
  });

  testWidgets('the tomato is a drawing and an ink: each is picked on its own row', (tester) async {
    final changes = <(String, String)>[];
    await tester.pumpWidget(_app(AvatarPicker(onChanged: (k, c) => changes.add((k, c)))));
    expect(_option('Tomato'), findsNWidgets(2));

    await tester.tap(_option('Tomato').first);
    await tester.pump();
    await tester.tap(_option('Tomato').last);
    await tester.pump();
    expect(changes, [('tomato', 'ink'), ('tomato', 'tomato')]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the picker can be used by keyboard and screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    final changes = <(String, String)>[];
    await tester.pumpWidget(_app(AvatarPicker(
      onChanged: (k, c) => changes.add((k, c)),
      drawingNames: const {'lemon': 'Limone'},
    )));

    // Translated names are used; missing ones fall back to the key.
    expect(find.bySemanticsLabel('Limone'), findsOneWidget);
    expect(
      tester.getSemantics(_option('spoon')),
      matchesSemantics(
        label: 'spoon',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
      ),
    );
    expect(find.bySemanticsLabel('Your avatar: spoon, Ink'), findsOneWidget);

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    // Tab to the third drawing (the moka pot) and press space.
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    }
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(changes, [('moka', 'ink')]);
    handle.dispose();
  });

  testWidgets('without its preview, with bigger options: still picks', (tester) async {
    final changes = <(String, String)>[];
    await tester.pumpWidget(_app(SingleChildScrollView(
      child: AvatarPicker(showPreview: false, choiceSize: 72, onChanged: (k, c) => changes.add((k, c))),
    )));
    expect(find.byType(CookAvatar), findsNothing);
    expect(tester.getSize(_option('Whisk')), const Size.square(72));
    expect(tester.getSize(_option('Plum')), const Size.square(72));

    await tester.tap(_option('Whisk'));
    await tester.pump();
    expect(changes, [('whisk', 'ink')]);
    expect(tester.takeException(), isNull);
  });

  test('the drawings are small, single-ink SVGs', () {
    for (final path in [for (final k in avatarKeys) 'assets/avatars/$k.svg', 'assets/logo.svg']) {
      final file = File(path);
      final svg = file.readAsStringSync();
      expect(file.lengthSync(), lessThan(4096), reason: path);
      expect(svg, contains('viewBox="0 0 48 48"'), reason: path);
      final colours = RegExp(r'#[0-9a-fA-F]{3,8}').allMatches(svg).map((m) => m[0]).toSet();
      expect(colours, {'#000000'}, reason: path);
    }
  });
}
