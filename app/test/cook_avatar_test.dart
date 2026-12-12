import 'dart:io';

import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/cook_avatar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: Center(child: child)));

SvgPicture _svg(WidgetTester tester) => tester.widget<SvgPicture>(find.byType(SvgPicture));

String _asset(SvgPicture svg) => (svg.bytesLoader as SvgAssetLoader).assetName;

// A drawing or ink in the picker, by its name.
Finder _option(String label) =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.button == true && w.properties.label == label);

void main() {
  test('thirteen drawings to pick from, each with a name in the four languages', () {
    expect(avatarKeys, [
      // The first five keep their place: a cook's ring is drawn from it.
      'spoon', 'whisk', 'moka', 'lemon', 'garlic',
      'tomato', 'chili', 'mushroom', 'cheese', 'rolling_pin', 'broccoli', 'carrot', 'olives',
    ]);
    expect(AvatarPicker.defaultDrawingNames.keys, avatarKeys);
    for (final locale in AppLocalizations.supportedLocales) {
      final l = lookupAppLocalizations(locale);
      final names = {for (final k in avatarKeys) avatarLabel(l, k)};
      expect(names, hasLength(avatarKeys.length), reason: '${locale.languageCode}: 13 different names');
      expect(names.intersection(avatarKeys.toSet()), isEmpty, reason: '${locale.languageCode}: no raw keys');
    }
    expect(avatarLabel(lookupAppLocalizations(const Locale('en')), 'cleaver'), 'cleaver');
  });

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

    await tester.pumpWidget(_app(const AppLogo(color: Palette.eggshell)));
    expect(_svg(tester).colorFilter, const ColorFilter.mode(Palette.eggshell, BlendMode.srcIn));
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
