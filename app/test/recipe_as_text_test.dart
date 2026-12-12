import 'package:cookbook/data/models.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/recipe_as_text.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_repository.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  test('a recipe as a message: bold title and headings, dashes, numbered steps', () async {
    final recipe = await FakeRepository().recipe('r2');
    expect(recipeAsText(en, recipe, servings: 4), '''
*Pasta e ceci della nonna*
Recipe by Nonna Lia

Thick, with a ladle of the chickpea water.

For 4 people · 1 h 30 min

*Ingredients*
- 200 g ceci secchi
- 250 g ditalini
- 1 rametto di rosmarino
- 2 spicchi d'aglio
- olio, sale q.b.

*Utensils*
- Pot
- Stove
- Blender

*Method*
1. Soak the chickpeas overnight.

2. Simmer them with the rosemary until soft. Keep a ladle of the water.

3. Fry the garlic in oil, add half the chickpeas and crush them.

4. Cook the pasta in the chickpea water.''');
  });

  test('scaled to the people on the page', () async {
    final recipe = await FakeRepository().recipe('r2');
    final text = recipeAsText(en, recipe, servings: 8);
    expect(text, contains('For 8 people · 1 h 30 min'));
    expect(text, contains('- 400 g ceci secchi'));
    expect(text, contains('- 4 spicchi'));
    expect(text, contains('- olio, sale q.b.'));
  });

  test('scaled, the bracketed original amount is left out', () async {
    final r = await FakeRepository().recipe('r2');
    final recipe = RecipeDetail(
      card: r.card,
      ingredients: const [Ingredient('120 g (1 cup) flour')],
      steps: const [],
      forks: const [],
      isFavorite: false,
    );
    final servings = r.card.servings;
    expect(recipeAsText(en, recipe, servings: servings * 2), contains('- 240 g flour'));
    expect(recipeAsText(en, recipe, servings: servings), contains('- 120 g (1 cup) flour'));
  });

  test('the source as a whole link, what changed, nothing empty', () {
    const card = RecipeCard(
      id: 'x',
      authorId: 'u1',
      authorUsername: 'stef',
      authorDisplayName: 'Stefano',
      authorAvatarKey: 'spoon',
      authorAvatarColor: 'ink',
      title: 'Crostata',
      description: '  ',
      kind: RecipeKind.sweet,
      servings: 8,
      utensils: [],
      forkNote: 'Less sugar',
      sourceUrl: 'https://www.giallozafferano.it/ricetta/crostata',
      cookedCount: 0,
      commentCount: 0,
      forkCount: 0,
    );
    const recipe = RecipeDetail(card: card, ingredients: [], steps: [], forks: [], isFavorite: false);
    expect(recipeAsText(lookupAppLocalizations(const Locale('it')), recipe, servings: 8), '''
*Crostata*
Ricetta di Stefano

Per 8 persone

Cosa ho cambiato: Less sugar

Adattata da https://www.giallozafferano.it/ricetta/crostata''');
  });
}
