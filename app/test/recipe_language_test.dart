import 'package:flutter_test/flutter_test.dart';

import 'package:cookbook/data/recipe_language.dart';

import 'helpers/fake_repository.dart';

void main() {
  // Ingredient lines of the fake repository's Italian recipes r1 and r2.
  // (Its step text is English placeholder text, so it is left out here.)
  const r1 = '''
6 tuorli
150 g zucchero
500 g mascarpone
300 g savoiardi
1 tazza grande di caffè della moka, freddo
cacao amaro q.b.''';
  const r2 = '''
200 g ceci secchi
250 g ditalini
1 rametto di rosmarino
2 spicchi d'aglio
olio, sale q.b.''';

  test('Italian recipes are Italian', () {
    expect(detectRecipeLanguage(r1), 'it');
    expect(detectRecipeLanguage(r2), 'it');
    expect(
      detectRecipeLanguage('$r1\nSbatti i tuorli con lo zucchero fino a ottenere una crema chiara.\n'
          'Unisci il mascarpone, un cucchiaio alla volta.\nLascia in frigorifero per una notte.'),
      'it',
    );
  });

  test('an English recipe is English', () {
    expect(
      detectRecipeLanguage('''
2 cups of flour
100 g butter, softened
1 pinch of salt
Heat the oven to 180 degrees and grease a tin.
Mix the flour with the butter until it looks like crumbs, then add the water.
Bake for about 25 minutes, until golden.'''),
      'en',
    );
  });

  test('a Spanish recipe is Spanish', () {
    expect(
      detectRecipeLanguage('''
4 huevos
200 g de azúcar
1 pizca de sal
Bate los huevos con el azúcar hasta que esté cremoso.
Añade la harina y mezcla bien.
Hornea durante 30 minutos y deja enfriar en la nevera.'''),
      'es',
    );
  });

  test('a French recipe is French', () {
    expect(
      detectRecipeLanguage('''
4 œufs
200 g de sucre
1 pincée de sel
Bats les œufs avec le sucre jusqu'à ce que le mélange blanchisse.
Ajoute la farine et mélange bien.
Fais cuire au four pendant 30 minutes, puis laisse refroidir.'''),
      'fr',
    );
  });

  test('too little text is not guessed', () {
    expect(detectRecipeLanguage('2 eggs'), isNull);
    expect(detectRecipeLanguage(''), isNull);
  });

  test('a recipe half English, half Italian is not guessed', () {
    expect(
      detectRecipeLanguage('''
Beat the eggs with the sugar until pale, then add the flour and stir.
Pour it into the tin and bake for about 25 minutes.
Sbatti le uova con lo zucchero fino a ottenere una crema.
Aggiungi la farina e mescola, poi versa nella teglia per 25 minuti.'''),
      isNull,
    );
  });

  test('the text for detection is description, ingredients and steps, not the title', () async {
    final r = await FakeRepository().recipe('r1');
    final text = recipeTextForDetection(r);
    expect(text, contains('6 tuorli'));
    expect(text, contains('Beat the yolks'));
    expect(text, isNot(contains(r.card.title)));
    final d = r.card.description;
    if (d != null) {
      expect(text, startsWith(d));
    }
  });
}
