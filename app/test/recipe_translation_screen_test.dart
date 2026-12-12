import 'dart:async';

import 'package:cookbook/data/recipe_language.dart';
import 'package:cookbook/data/recipe_translation.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

/// r2 written wholly in Italian, so the detector is sure of it.
void _italianR2(FakeRepository repo) => repo.rewriteTexts(
      'r2',
      description: "Densa, con un mestolo dell'acqua dei ceci.",
      ingredients: [
        '200 g ceci secchi',
        '250 g ditalini',
        '1 rametto di rosmarino',
        "2 spicchi d'aglio",
        'olio, sale q.b.'
      ],
      steps: [
        'Metti i ceci in ammollo per tutta la notte.',
        "Cuocili con il rosmarino finché sono morbidi. Tieni un mestolo dell'acqua.",
        "Soffriggi l'aglio nell'olio, aggiungi metà dei ceci e schiacciali.",
        "Cuoci la pasta nell'acqua dei ceci.",
      ],
    );

Map<String, dynamic> _translated({List<String>? ingredients}) => {
      'status': 'translated',
      'source_language': 'it',
      'description': 'Thick, with a ladle of the chickpea water.',
      'fork_note': null,
      'ingredients': ingredients ??
          [
            '200 g dried chickpeas',
            '250 g ditalini',
            '1 sprig of rosemary',
            '2 cloves of garlic',
            'oil, salt to taste'
          ],
      'steps': [
        'Soak the chickpeas overnight.',
        'Simmer them with the rosemary until soft. Keep a ladle of the water.',
        'Fry the garlic in oil, add half the chickpeas and crush them.',
        'Cook the pasta in the chickpea water.',
      ],
      'cached': true,
    };

final _button = find.text('Translate into English');

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  late FakeRepository repo;
  late List<({String recipeId, String language, String? sourceHint})> calls;
  late Future<Map<String, dynamic>> Function() answer;
  final realClient = translateRecipeClient;

  setUp(() {
    repo = FakeRepository();
    Repository.instance = repo;
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
    calls = [];
    answer = () async => _translated();
    translateRecipeClient = ({required recipeId, required language, sourceHint}) {
      calls.add((recipeId: recipeId, language: language, sourceHint: sourceHint));
      return answer();
    };
  });
  tearDown(() => translateRecipeClient = realClient);

  Future<List<String>> remembered() async =>
      (await SharedPreferences.getInstance()).getStringList('translated_recipes') ?? const [];

  testWidgets('an Italian recipe offers a translation into English; in Italian it does not', (tester) async {
    _italianR2(repo);
    await pumpNotebook(tester, location: '/recipe/r2');
    expect(tester.takeException(), isNull);
    expect(_button, findsOneWidget);
    expect(find.byIcon(Icons.translate), findsOneWidget);
    expect(calls, isEmpty, reason: 'nothing translated before a tap');

    await pumpNotebook(tester, location: '/recipe/r2', locale: const Locale('it'));
    expect(find.text('Traduci in italiano'), findsNothing);
    expect(find.byIcon(Icons.translate), findsNothing);
  });

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: tapping it shows the recipe in English, and "show the original" brings it back',
        (tester) async {
      _italianR2(repo);
      await pumpNotebook(tester, size: size, location: '/recipe/r2');

      await _tap(tester, _button);
      expect(tester.takeException(), isNull);
      expect(calls, hasLength(1));
      expect(calls.single.recipeId, 'r2');
      expect(calls.single.language, 'en');
      expect(calls.single.sourceHint, 'it');

      expect(find.text('200 g dried chickpeas'), findsOneWidget);
      expect(find.text('200 g ceci secchi'), findsNothing);
      expect(find.text('Cook the pasta in the chickpea water.'), findsOneWidget);
      expect(find.text('Thick, with a ladle of the chickpea water.'), findsOneWidget);
      expect(find.textContaining('Translated from Italian'), findsOneWidget);
      expect(find.text('show the original'), findsOneWidget);
      expect(_button, findsNothing);
      // The title is the cook's own.
      expect(find.text('Pasta e ceci della nonna'), findsOneWidget);
      expect(await remembered(), ['r2']);

      await _tap(tester, find.text('show the original'));
      expect(find.text('200 g ceci secchi'), findsOneWidget);
      expect(find.text("Cuoci la pasta nell'acqua dei ceci."), findsOneWidget);
      expect(find.text('200 g dried chickpeas'), findsNothing);
      expect(find.textContaining('Translated from'), findsNothing);
      expect(_button, findsOneWidget);
      expect(await remembered(), isEmpty);
      expect(calls, hasLength(1));
    });
  }

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: the button and the way back can be tapped with a finger, and have names', (tester) async {
      _italianR2(repo);
      await pumpNotebook(tester, size: size, location: '/recipe/r2');
      expect(tester.getSize(find.ancestor(of: _button, matching: find.byType(TextButton))).height,
          greaterThanOrEqualTo(48));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      await _tap(tester, _button);
      final back = find.ancestor(of: find.text('show the original'), matching: find.byType(TextButton));
      expect(tester.getSize(back).height, greaterThanOrEqualTo(48));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });
  }

  testWidgets('while it works, "Translating…" is said to screen readers', (tester) async {
    _italianR2(repo);
    final pending = Completer<Map<String, dynamic>>();
    answer = () => pending.future;
    await pumpNotebook(tester, location: '/recipe/r2');

    await tester.tap(_button);
    await tester.pump();
    final working = find.text('Translating…');
    expect(working, findsOneWidget);
    expect(
      find.ancestor(
          of: working, matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.liveRegion == true)),
      findsWidgets,
    );
    expect(_button, findsNothing);

    pending.complete(_translated());
    await tester.pumpAndSettle();
    expect(working, findsNothing);
    expect(find.text('200 g dried chickpeas'), findsOneWidget);
  });

  testWidgets('a recipe in mixed languages offers the button and sends no guess', (tester) async {
    // Italian ingredients, as many English words in the steps: no telling.
    repo.rewriteTexts('r2', ingredients: [
      '200 g ceci secchi',
      '250 g ditalini',
      '1 rametto di rosmarino',
      "2 spicchi d'aglio",
      'olio, sale q.b.',
    ], steps: [
      'Soak the chickpeas overnight.',
      'Cook the pasta in the chickpea water.',
    ]);
    expect(detectRecipeLanguage(recipeTextForDetection(await repo.recipe('r2'))), isNull);
    await pumpNotebook(tester, location: '/recipe/r2');
    expect(_button, findsOneWidget);

    await _tap(tester, _button);
    expect(calls.single.language, 'en');
    expect(calls.single.sourceHint, isNull);
    expect(find.text('200 g dried chickpeas'), findsOneWidget);
  });

  testWidgets('a recipe read translated opens translated next time, without a tap', (tester) async {
    _italianR2(repo);
    await pumpNotebook(tester, location: '/recipe/r2');
    await _tap(tester, _button);
    expect(calls, hasLength(1));

    await pumpNotebook(tester, location: '/recipe/r2');
    expect(calls, hasLength(2));
    expect(find.text('200 g dried chickpeas'), findsOneWidget);
    expect(find.textContaining('Translated from Italian'), findsOneWidget);
    expect(_button, findsNothing);
  });

  testWidgets('a remembered recipe opens in the new language when the app changed language', (tester) async {
    _italianR2(repo);
    SharedPreferences.setMockInitialValues({
      'translated_recipes': ['r2'],
    });
    await pumpNotebook(tester, location: '/recipe/r2', locale: const Locale('fr'));
    expect(calls, hasLength(1));
    expect(calls.single.language, 'fr');
    expect(calls.single.sourceHint, 'it');
  });

  testWidgets('a translated imported line scales like the original, its cup dropped', (tester) async {
    _italianR2(repo);
    answer = () async => _translated(ingredients: ['120 g (1 cup) flour', '200 g dried chickpeas']);
    await pumpNotebook(tester, location: '/recipe/r2');
    await _tap(tester, _button);
    expect(find.text('120 g (1 cup) flour'), findsOneWidget);

    // r2 is for 4: four more people make 8.
    for (var i = 0; i < 4; i++) {
      await _tap(tester, find.byTooltip('More people'));
    }
    expect(find.text('240 g flour'), findsOneWidget);
    expect(find.text('400 g dried chickpeas'), findsOneWidget);
  });

  testWidgets('a recipe already in English says so, and the button goes', (tester) async {
    _italianR2(repo);
    answer = () async => {'status': 'same_language', 'source_language': 'en'};
    await pumpNotebook(tester, location: '/recipe/r2');
    await _tap(tester, _button);

    expect(find.text('This recipe is already in English.'), findsOneWidget);
    expect(_button, findsNothing);
    expect(find.text('200 g ceci secchi'), findsOneWidget);
    expect(await remembered(), isEmpty);
  });

  testWidgets('when translation fails, the recipe stays as it is and the button stays', (tester) async {
    _italianR2(repo);
    answer = () async => throw Exception('down');
    await pumpNotebook(tester, location: '/recipe/r2');
    await _tap(tester, _button);

    expect(tester.takeException(), isNull);
    expect(find.text("Translation isn't available right now. Try again later."), findsOneWidget);
    expect(find.text('200 g ceci secchi'), findsOneWidget);
    expect(_button, findsOneWidget);
    expect(await remembered(), isEmpty);
  });

  testWidgets('a remembered recipe that cannot be translated opens as written, with the button and no note',
      (tester) async {
    _italianR2(repo);
    SharedPreferences.setMockInitialValues({
      'translated_recipes': ['r2'],
    });
    answer = () async => throw Exception('down');
    await pumpNotebook(tester, location: '/recipe/r2');

    expect(calls, hasLength(1));
    expect(tester.takeException(), isNull);
    expect(find.text("Translation isn't available right now. Try again later."), findsNothing);
    expect(find.text('200 g ceci secchi'), findsOneWidget);
    expect(_button, findsOneWidget);

    // A tap that fails still says so.
    await _tap(tester, _button);
    expect(calls, hasLength(2));
    expect(find.text("Translation isn't available right now. Try again later."), findsOneWidget);
  });

  testWidgets('two quick taps ask for one translation', (tester) async {
    _italianR2(repo);
    final pending = Completer<Map<String, dynamic>>();
    answer = () => pending.future;
    await pumpNotebook(tester, location: '/recipe/r2');

    await tester.ensureVisible(_button);
    await tester.tap(_button);
    await tester.tap(_button, warnIfMissed: false);
    await tester.pump();
    pending.complete(_translated());
    await tester.pumpAndSettle();
    expect(calls, hasLength(1));
    expect(find.text('200 g dried chickpeas'), findsOneWidget);
  });

  testWidgets('a reload with the same text (the heart tapped) keeps the translation, with no new call',
      (tester) async {
    _italianR2(repo);
    await pumpNotebook(tester, location: '/recipe/r2');
    await _tap(tester, _button);
    expect(calls, hasLength(1));

    await _tap(tester, find.byTooltip('Favorite'));
    expect(find.byIcon(Icons.favorite), findsOneWidget, reason: 'the reload happened');
    expect(find.text('200 g dried chickpeas'), findsOneWidget);
    expect(find.textContaining('Translated from Italian'), findsOneWidget);
    expect(calls, hasLength(1));
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('phone, text at ${scale}x: the translated line fits', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      _italianR2(repo);
      await pumpNotebook(tester, size: const Size(390, 844), location: '/recipe/r2');
      expect(tester.takeException(), isNull);
      await _tap(tester, _button);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Translated from Italian'), findsOneWidget);
      expect(find.text('show the original'), findsOneWidget);
    });
  }

  testWidgets('once translated, the "translated from" line is said to screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    _italianR2(repo);
    await pumpNotebook(tester, location: '/recipe/r2');
    await _tap(tester, _button);
    final line = find.textContaining('Translated from Italian');
    expect(line, findsOneWidget);
    expect(tester.getSemantics(line), isSemantics(isLiveRegion: true, label: 'Translated from Italian · '));
    handle.dispose();
  });

  group('copying and making it my way use what is on the page', () {
    late List<String> copied;
    setUp(() => copied = []);

    void mockClipboard(WidgetTester tester) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    }

    Finder field(String text) =>
        find.byWidgetPredicate((w) => w is TextField && (w.controller?.text.contains(text) ?? false));

    testWidgets('Copy recipe copies the translation, with the original title', (tester) async {
      _italianR2(repo);
      mockClipboard(tester);
      await pumpNotebook(tester, location: '/recipe/r2');
      await _tap(tester, _button);
      await _tap(tester, find.widgetWithText(TextButton, 'Copy recipe'));

      expect(copied, hasLength(1));
      expect(copied.single, contains('dried chickpeas'));
      expect(copied.single, contains('Pasta e ceci della nonna'));
      expect(copied.single, isNot(contains('ceci secchi')));
    });

    testWidgets('Make it my way starts from the translation, title kept', (tester) async {
      _italianR2(repo);
      final router = await pumpNotebook(tester, location: '/recipe/r2');
      await _tap(tester, _button);
      await _tap(tester, find.text('Make it my way'));
      // Marked in the address, for the web's back, forward and reload.
      expect(router.state.uri.toString(), '/new?from=r2&translated=1');
      expect(calls, hasLength(1), reason: 'the translation on the page is handed over');

      expect(field('200 g dried chickpeas'), findsOneWidget);
      expect(field('ceci secchi'), findsNothing);
      expect(field('Soak the chickpeas overnight.\n\nSimmer'), findsOneWidget);
      expect(field('Thick, with a ladle of the chickpea water.'), findsOneWidget);
      expect(field('Pasta e ceci della nonna'), findsOneWidget);
    });

    testWidgets('after "show the original", both use the original text', (tester) async {
      _italianR2(repo);
      mockClipboard(tester);
      await pumpNotebook(tester, location: '/recipe/r2');
      await _tap(tester, _button);
      await _tap(tester, find.text('show the original'));

      await _tap(tester, find.widgetWithText(TextButton, 'Copy recipe'));
      expect(copied.single, contains('ceci secchi'));
      expect(copied.single, isNot(contains('dried chickpeas')));

      await _tap(tester, find.text('Make it my way'));
      expect(field('200 g ceci secchi'), findsOneWidget);
      expect(field('dried chickpeas'), findsNothing);
    });

    // On the web, back, forward and reload bring the address back without
    // the translation handed over: the editor asks for it again.
    testWidgets('the editor opened at /new?from=r2&translated=1 alone fetches the translation', (tester) async {
      _italianR2(repo);
      await pumpNotebook(tester, location: '/new?from=r2&translated=1');
      expect(tester.takeException(), isNull);
      expect(calls, hasLength(1));
      expect(calls.single.recipeId, 'r2');
      expect(calls.single.language, 'en');
      expect(calls.single.sourceHint, 'it');
      expect(field('200 g dried chickpeas'), findsOneWidget);
      expect(field('ceci secchi'), findsNothing);
      expect(field('Pasta e ceci della nonna'), findsOneWidget);
    });

    testWidgets('/new?from=r2 without "translated" starts from the original, nothing asked', (tester) async {
      _italianR2(repo);
      await pumpNotebook(tester, location: '/new?from=r2');
      expect(calls, isEmpty);
      expect(field('200 g ceci secchi'), findsOneWidget);
      expect(field('dried chickpeas'), findsNothing);
    });

    testWidgets('/new?from=r2&translated=1 when translation fails: the original, quietly', (tester) async {
      _italianR2(repo);
      answer = () async => throw Exception('down');
      await pumpNotebook(tester, location: '/new?from=r2&translated=1');
      expect(tester.takeException(), isNull);
      expect(calls, hasLength(1));
      expect(field('200 g ceci secchi'), findsOneWidget);
      expect(find.text("Translation isn't available right now. Try again later."), findsNothing);
    });
  });
}
