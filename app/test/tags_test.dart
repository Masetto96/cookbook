import 'package:cookbook/data/models.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/tag_names.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_repository.dart';

const _card = <String, dynamic>{
  'id': 'r',
  'author_id': 'u',
  'author_username': 'u',
  'author_display_name': 'U',
  'title': 'T',
};

void main() {
  test('a recipe keeps the tags the app knows', () {
    final card = RecipeCard.fromMap({..._card, 'tags': ['vegetarian', 'from-the-future', 'crowd', 'spicy']});
    expect(card.tags, ['vegetarian', 'spicy']);
    expect(RecipeCard.fromMap(_card).tags, isEmpty);
  });

  test('a profile keeps the tastes the app knows', () {
    final p = Profile.fromMap({
      'id': 'u',
      'username': 'u',
      'display_name': 'U',
      'taste_tags': ['vegetarian', 'crowd', 'from-the-future'],
    });
    expect(p.tasteTags, ['vegetarian', 'crowd']);
    expect(Profile.fromMap({'id': 'u', 'username': 'u', 'display_name': 'U'}).tasteTags, isEmpty);
  });

  test('every recipe tag is also a taste; three tastes are for profiles only', () {
    expect(TasteTag.all.take(RecipeTag.all.length), RecipeTag.all);
    expect(TasteTag.all.length - RecipeTag.all.length, 3);
  });

  test('a suggested cook: the person, the recipes with my tags, the shared tastes', () {
    final s = CookSuggestion.fromMap({
      'id': 'u4',
      'username': 'marco',
      'display_name': 'Marco',
      'recipe_count': 3,
      'matches': [
        {'tag': 'vegetarian', 'n': 2},
        {'tag': 'from-the-future', 'n': 9},
        {'tag': 'spicy', 'n': 1},
      ],
      'shared_tags': ['baking', 'from-the-future'],
    });
    expect(s.person.displayName, 'Marco');
    expect(s.person.recipeCount, 3);
    expect(s.matches, [('vegetarian', 2), ('spicy', 1)]);
    expect(s.sharedTags, ['baking']);

    final none = CookSuggestion.fromMap({'id': 'u', 'username': 'u', 'display_name': 'U'});
    expect(none.matches, isEmpty);
    expect(none.sharedTags, isEmpty);
  });

  test('every tag has a name in the four languages, for a recipe and for a person', () {
    for (final code in ['en', 'it', 'es', 'fr']) {
      final l = lookupAppLocalizations(Locale(code));
      final recipeNames = {for (final t in RecipeTag.all) recipeTagName(l, t)};
      final tasteNames = {for (final t in TasteTag.all) tasteTagName(l, t)};
      expect(recipeNames.length, RecipeTag.all.length, reason: '$code: recipe names are distinct');
      expect(tasteNames.length, TasteTag.all.length, reason: '$code: taste names are distinct');
      expect([...recipeNames, ...tasteNames].every((n) => n.trim().isNotEmpty), isTrue, reason: code);
      // A key is never shown as it is stored.
      expect(recipeNames.contains('gluten_free') || tasteNames.contains('sweet_tooth'), isFalse, reason: code);
    }
  });

  test('the fake cookbook filters by tag', () async {
    final found = await FakeRepository().recipes(tag: 'vegetarian');
    expect(found.map((c) => c.id), ['r2', 'r9']);
  });

  test('the fake cookbook suggests cooks by my tastes, never the ones I follow', () async {
    final repo = FakeRepository()..myTastes = ['vegetarian', 'baking'];
    final cooks = await repo.suggestCooks();
    // Marco (u4): r9 is vegetarian and baking; bread and baking are his taste too. Nonna Lia
    // (u3, r2 vegetarian) and Giulia are followed. Anna has recipes, no match.
    expect(cooks.map((c) => c.person.id), ['u4', 'u5']);
    expect(cooks.first.matches, [('vegetarian', 1), ('baking', 1)]);
    expect(cooks.first.sharedTags, ['baking']);
    expect(cooks.last.matches, isEmpty);
  });
}
