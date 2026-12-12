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

  test('the four word lists share no word', () {
    final codes = languageWords.keys.toList();
    for (var i = 0; i < codes.length; i++) {
      for (var j = i + 1; j < codes.length; j++) {
        expect(
          languageWords[codes[i]]!.intersection(languageWords[codes[j]]!),
          isEmpty,
          reason: '${codes[i]} and ${codes[j]}',
        );
      }
    }
  });

  test('"pour", a French word as much as an English one, counts for neither', () {
    expect(languageWords.values.where((words) => words.contains('pour')), isEmpty);
  });

  test('the Italian recipes of the seed data are Italian', () {
    expect(
      detectRecipeLanguage('''
La salsa della nonna: pochi ingredienti, tanta pazienza.
320 g spaghetti
400 g pomodori pelati
1 spicchio d'aglio
basilico, olio, sale q.b.
Soffriggi l'aglio nell'olio, poi aggiungi i pelati schiacciati.
Cuoci a fuoco basso per 20 minuti, sala.
Scola la pasta al dente, saltala nel sugo con il basilico.'''),
      'it',
    );
    expect(
      detectRecipeLanguage('''
Soffice, con le mele a fettine sopra.
3 mele
200 g farina
150 g zucchero
3 uova
1 bustina di lievito
Monta uova e zucchero, aggiungi farina e lievito.
Versa nello stampo, copri con le mele a fettine.
Inforna a 180 °C per 40 minuti.'''),
      'it',
    );
  });

  test('Spanish is not mistaken for Italian', () {
    expect(
      detectRecipeLanguage('''
500 g de patatas
pan rallado
aceite de oliva
Corta las patatas y ponlas en una fuente.
Cubre con el pan rallado y mételas al horno.
Cuece a fuego lento durante una hora, y añade el aceite hasta el final.'''),
      'es',
    );
  });

  test('French with "en" is French', () {
    expect(
      detectRecipeLanguage('''
3 carottes
2 oignons
1 cuillère de beurre
Épluche les légumes et coupe-les en dés.
Fais revenir les oignons dans le beurre, puis ajoute les carottes en morceaux.
Laisse cuire avec de l'eau jusqu'à ce que tout soit tendre.'''),
      'fr',
    );
  });

  test('Italian with "a" and "in" is Italian', () {
    expect(
      detectRecipeLanguage('''
2 patate
1 cipolla
olio, sale q.b.
Taglia le patate a cubetti e la cipolla a fette.
Metti tutto in una teglia e inforna in forno a 200 °C.
Lascia cuocere per 40 minuti, poi servi.'''),
      'it',
    );
  });

  test('the text for detection is description, ingredients and steps, not the title', () async {
    final r = await FakeRepository().recipe('r1');
    final text = recipeTextForDetection(r);
    expect(text, contains('6 tuorli'));
    expect(text, contains('Beat the yolks'));
    expect(text, isNot(contains(r.card.title)));
    expect(text, startsWith(r.card.description!));
  });
}
