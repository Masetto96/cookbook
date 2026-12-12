import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/format.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a recipe time in hours and minutes, in each language', () {
    final en = lookupAppLocalizations(const Locale('en'));
    expect(formatDuration(en, 1), '1 min');
    expect(formatDuration(en, 45), '45 min');
    expect(formatDuration(en, 60), '1 h');
    expect(formatDuration(en, 90), '1 h 30 min');
    expect(formatDuration(en, 125), '2 h 5 min');
    expect(formatDuration(en, 10080), '168 h');
    for (final lang in ['it', 'es', 'fr']) {
      expect(formatDuration(lookupAppLocalizations(Locale(lang)), 90), '1 h 30 min', reason: lang);
    }
  });

  // Shorthand: scale [line] from [from] servings to [to] servings.
  String s(String line, int from, int to) => scaleIngredientLine(line, from, to);

  group('lines without a leading number are untouched', () {
    test('no number at all', () {
      expect(s('sale q.b.', 4, 2), 'sale q.b.');
      expect(s('Pepe nero', 4, 6), 'Pepe nero');
      expect(s('', 4, 2), '');
      expect(s('   ', 4, 2), '   ');
    });

    test('number not at the start', () {
      expect(s('uova 3', 4, 2), 'uova 3');
      expect(s('farina 00, 200 g', 4, 2), 'farina 00, 200 g');
      expect(s('q.b. 1/2 limone', 4, 2), 'q.b. 1/2 limone');
    });

    test('broken fraction is left alone', () {
      expect(s('1/0 tsp', 4, 2), '1/0 tsp');
    });
  });

  group('guards and identity', () {
    test('same servings returns the line byte-for-byte', () {
      expect(s('1,50 l di brodo', 4, 4), '1,50 l di brodo');
      expect(s('200 g farina', 4, 4), '200 g farina');
      expect(s('  2-3 spicchi', 2, 2), '  2-3 spicchi');
    });

    test('non-positive servings return the line unchanged', () {
      expect(s('200 g farina', 0, 2), '200 g farina');
      expect(s('200 g farina', 4, 0), '200 g farina');
      expect(s('200 g farina', -1, 2), '200 g farina');
      expect(s('200 g farina', 4, -3), '200 g farina');
    });
  });

  group('integers', () {
    test('halving and doubling', () {
      expect(s('200 g farina', 4, 2), '100 g farina');
      expect(s('200 g farina', 4, 8), '400 g farina');
      expect(s('2 uova', 4, 2), '1 uova');
      expect(s('3', 4, 2), '1½');
    });

    test('small results become unicode fractions', () {
      expect(s('3 uova', 4, 2), '1½ uova');
      expect(s('1 uovo', 4, 2), '½ uovo');
      expect(s('3 uova', 4, 6), '4½ uova');
      expect(s('1 limone', 3, 1), '⅓ limone');
      expect(s('1 tazza', 3, 2), '⅔ tazza');
    });

    test('leading whitespace is allowed and kept', () {
      expect(s('  2 uova', 4, 2), '  1 uova');
      expect(s('\t200 g', 4, 6), '\t300 g');
    });

    test('glued units', () {
      expect(s('200g farina', 4, 2), '100g farina');
      expect(s('1kg patate', 4, 6), '1½kg patate');
      expect(s('500ml latte', 4, 6), '750ml latte');
    });

    test('only the leading number is scaled', () {
      expect(s('2 scatole da 400 g di pomodori', 4, 2), '1 scatole da 400 g di pomodori');
      expect(s('2 cans (400 g each)', 4, 6), '3 cans (400 g each)');
    });
  });

  group('decimals keep the separator', () {
    test('comma', () {
      expect(s('1,5 l di brodo', 4, 2), '0,8 l di brodo');
      expect(s('1,5 l di brodo', 4, 6), '2,3 l di brodo');
      expect(s('0,5 kg', 1, 3), '1,5 kg');
      expect(s('1,5 kg', 3, 2), '1 kg');
    });

    test('dot', () {
      expect(s('1.5 kg', 4, 2), '0.8 kg');
      expect(s('0.5 l', 1, 3), '1.5 l');
      expect(s('2.5 kg', 1, 4), '10 kg');
      expect(s('1.5kg', 4, 8), '3kg');
    });
  });

  group('ASCII fractions stay ASCII', () {
    test('simple fractions', () {
      expect(s('1/2 cucchiaino di sale', 4, 2), '1/4 cucchiaino di sale');
      expect(s('1/2 cucchiaino di sale', 4, 6), '3/4 cucchiaino di sale');
      expect(s('1/3 cup', 1, 2), '2/3 cup');
      expect(s('2/3 cup', 2, 3), '1 cup');
      expect(s('1/2 tsp', 1, 2), '1 tsp');
    });

    test('mixed numbers', () {
      expect(s('1 1/2 cup flour', 4, 2), '3/4 cup flour');
      expect(s('1 1/2 cup flour', 4, 6), '2 1/4 cup flour');
      expect(s('1 1/2 cup flour', 1, 2), '3 cup flour');
      expect(s('2 1/4 cups', 1, 2), '4 1/2 cups');
    });

    test('glued fraction', () {
      expect(s('1/2tsp salt', 1, 3), '1 1/2tsp salt');
    });

    test('falls back to one decimal when no common fraction is close', () {
      expect(s('1 1/2 tsp', 4, 3), '1.1 tsp');
    });
  });

  group('unicode fractions', () {
    test('alone', () {
      expect(s('½ limone', 4, 2), '¼ limone');
      expect(s('½ limone', 4, 6), '¾ limone');
      expect(s('¼ cup', 1, 2), '½ cup');
      expect(s('¾ cup', 1, 2), '1½ cup');
      expect(s('⅓ tazza', 2, 4), '⅔ tazza');
      expect(s('⅔ cup', 2, 3), '1 cup');
    });

    test('mixed with a whole number', () {
      expect(s('1½ cups', 4, 2), '¾ cups');
      expect(s('2¼ cups', 1, 2), '4½ cups');
      expect(s('1 ½ cucchiai', 1, 2), '3 cucchiai');
    });

    test('falls back to one decimal when no common fraction is close', () {
      expect(s('⅓ tazza', 4, 2), '0.2 tazza');
    });
  });

  group('ranges scale both ends', () {
    test('hyphen', () {
      expect(s("2-3 spicchi d'aglio", 4, 2), "1-1½ spicchi d'aglio");
      expect(s("2-3 spicchi d'aglio", 4, 6), "3-4½ spicchi d'aglio");
      expect(s('100-150 g', 2, 4), '200-300 g');
    });

    test('en dash', () {
      expect(s('2–4 tbsp olive oil', 4, 2), '1–2 tbsp olive oil');
      expect(s('2–3 cucchiai', 4, 6), '3–4½ cucchiai');
    });

    test('spaces around the dash are kept', () {
      expect(s('2 - 3 spicchi', 4, 2), '1 - 1½ spicchi');
    });

    test('fraction and decimal ranges', () {
      expect(s('1/2-1 tsp', 1, 2), '1-2 tsp');
      expect(s('1,5-2 l', 2, 1), '0,8-1 l');
    });
  });

  group('rounding rules', () {
    test('50 and above: nearest 5', () {
      expect(s('104 g', 2, 1), '50 g'); // 52
      expect(s('105 g', 2, 1), '55 g'); // 52.5
      expect(s('35 g burro', 4, 6), '55 g burro'); // 52.5
      expect(s('200 g', 3, 4), '265 g'); // 266.67
      expect(s('125 g', 4, 6), '190 g'); // 187.5
    });

    test('10 and above: whole numbers', () {
      expect(s('99 g', 2, 1), '50 g'); // 49.5
      expect(s('25 g', 2, 1), '13 g'); // 12.5
      expect(s('7 g lievito', 4, 6), '11 g lievito'); // 10.5
      expect(s('15 g', 4, 6), '23 g'); // 22.5
      expect(s('12,5 g', 4, 6), '19 g'); // 18.75
    });

    test('below 10: common fractions or one decimal', () {
      expect(s('13 g', 4, 3), '9¾ g'); // 9.75
      expect(s('5 g', 4, 3), '3¾ g'); // 3.75
      expect(s('1 pizzico', 6, 5), '0.8 pizzico'); // 0.833
      expect(s('1,2 kg', 2, 1), '0,6 kg');
    });

    test('never rounds down to zero', () {
      expect(s('1 pizzico', 10, 1), '0.1 pizzico');
      expect(s('1 g', 20, 1), '0.1 g');
      expect(s('1,0 g', 20, 1), '0,1 g');
      expect(s('1/4 tsp', 8, 1), '0.1 tsp');
      expect(s('1 noce di burro', 100, 1), '0.1 noce di burro');
    });
  });

  group('odd ratio 4 -> 3', () {
    test('typical lines', () {
      expect(s('1 cucchiaio di olio', 4, 3), '¾ cucchiaio di olio');
      expect(s('2 uova', 4, 3), '1½ uova');
      expect(s('100 g zucchero', 4, 3), '75 g zucchero');
      expect(s('320 g spaghetti', 4, 3), '240 g spaghetti');
      expect(s('1/2 tsp', 4, 3), '1/3 tsp'); // 0.375 -> nearest common fraction
      expect(s('1,5 l', 4, 3), '1,1 l'); // 1.125
    });
  });

  group('a bracketed original after the amount', () {
    test('is hidden when scaling', () {
      expect(s('120 g (1 cup) flour', 4, 8), '240 g flour');
      expect(s('250 ml (1 cup) milk', 2, 1), '125 ml milk');
    });
    test('stays at the recipe\'s own servings', () {
      expect(s('120 g (1 cup) flour', 4, 4), '120 g (1 cup) flour');
    });
    test('brackets without an amount, or later in the line, are kept', () {
      expect(s('2 eggs (large)', 4, 8), '4 eggs (large)');
      expect(s('200 g ceci (secchi)', 4, 8), '400 g ceci (secchi)');
    });
  });
}
