import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cookbook/data/models.dart';
import 'package:cookbook/data/recipe_translation.dart';
import 'package:cookbook/l10n/app_localizations.dart';

const _translated = {
  'status': 'translated',
  'source_language': 'it',
  'description': 'A dessert',
  'fork_note': null,
  'ingredients': ['6 egg yolks', '150 g sugar'],
  'steps': ['Whisk.', 'Chill.'],
  'cached': false,
};

RecipeDetail _recipe() => const RecipeDetail(
      card: RecipeCard(
        id: 'r1',
        authorId: 'a',
        authorUsername: 'nonna',
        authorDisplayName: 'Nonna',
        forkNote: 'meno zucchero',
        title: 'Tiramisù',
        description: 'Un dolce',
        kind: 'sweet',
        servings: 6,
        tags: ['dessert'],
        cookedCount: 1,
        commentCount: 2,
        forkCount: 3,
      ),
      ingredients: [Ingredient('6 tuorli')],
      steps: [RecipeStep('Sbatti.')],
      forks: [],
      isFavorite: true,
    );

void main() {
  late TranslateRecipeClient original;
  setUp(() {
    original = translateRecipeClient;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => translateRecipeClient = original);

  test('a translated answer becomes Translated', () async {
    translateRecipeClient = ({required recipeId, required language, sourceHint}) async => _translated;
    final r = await translateRecipe('r1', 'en');
    expect(r, isA<Translated>());
    final t = (r as Translated).translation;
    expect(t.sourceLanguage, 'it');
    expect(t.description, 'A dessert');
    expect(t.forkNote, isNull);
    expect(t.ingredients, ['6 egg yolks', '150 g sugar']);
    expect(t.steps, ['Whisk.', 'Chill.']);
  });

  test('a same_language answer becomes SameLanguage', () async {
    translateRecipeClient =
        ({required recipeId, required language, sourceHint}) async => {'status': 'same_language', 'source_language': 'it'};
    final r = await translateRecipe('r1', 'it');
    expect(r, isA<SameLanguage>());
    expect((r as SameLanguage).language, 'it');
  });

  test('failures and malformed answers are TranslationUnavailable', () async {
    translateRecipeClient = ({required recipeId, required language, sourceHint}) async => throw StateError('x');
    expect(translateRecipe('r1', 'en'), throwsA(isA<TranslationUnavailable>()));
    translateRecipeClient = ({required recipeId, required language, sourceHint}) async => {};
    expect(translateRecipe('r1', 'en'), throwsA(isA<TranslationUnavailable>()));
    translateRecipeClient =
        ({required recipeId, required language, sourceHint}) async => {..._translated, 'steps': 'nope'};
    expect(translateRecipe('r1', 'en'), throwsA(isA<TranslationUnavailable>()));
  });

  test('the client receives the arguments as passed', () async {
    String? id, lang, hint;
    translateRecipeClient = ({required recipeId, required language, sourceHint}) async {
      id = recipeId;
      lang = language;
      hint = sourceHint;
      return _translated;
    };
    await translateRecipe('r9', 'fr', sourceHint: 'it');
    expect([id, lang, hint], ['r9', 'fr', 'it']);
  });

  test('applyTranslation replaces the texts and keeps the rest', () {
    final out = applyTranslation(
      _recipe(),
      const RecipeTranslation(
          sourceLanguage: 'it', description: 'A dessert', forkNote: 'less sugar', ingredients: ['6 egg yolks'], steps: ['Whisk.']),
    );
    expect(out.card.title, 'Tiramisù');
    expect(out.card.authorDisplayName, 'Nonna');
    expect(out.card.tags, ['dessert']);
    expect(out.card.servings, 6);
    expect(out.card.description, 'A dessert');
    expect(out.card.forkNote, 'less sugar');
    expect(out.ingredients.map((i) => i.line), ['6 egg yolks']);
    expect(out.steps.map((s) => s.body), ['Whisk.']);
    expect(out.isFavorite, isTrue);
  });

  test('remembering a translation', () async {
    expect(await isRememberedTranslated('r2'), isFalse);
    await rememberTranslated('r2', true);
    expect(await isRememberedTranslated('r2'), isTrue);
    await rememberTranslated('r2', false);
    expect(await isRememberedTranslated('r2'), isFalse);
  });

  test('translatedFrom is in the reader\'s language', () {
    expect(lookupAppLocalizations(const Locale('it')).translatedFrom('en'), "Tradotta dall'inglese");
  });
}
