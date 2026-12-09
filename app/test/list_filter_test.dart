import 'package:cookbook/data/models.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/recipe_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/fake_repository.dart';

RecipeCard _c(String title, [String? description]) =>
    FakeRepository.extraCard('x', title, 'u1', RecipeKind.savoury, description: description);

void main() {
  group('matchesFilter', () {
    test('blank query matches everything', () {
      expect(matchesFilter(_c('Torta di mele'), ''), isTrue);
      expect(matchesFilter(_c('Torta di mele'), '   '), isTrue);
    });

    test('ignores case and accents, both ways', () {
      expect(matchesFilter(_c('Tiramisù classico'), 'TIRAMISU'), isTrue);
      expect(matchesFilter(_c('Pizza del venerdì'), 'venerdi'), isTrue);
      expect(matchesFilter(_c('Pizza del venerdi'), 'venerdì'), isTrue);
    });

    test('every word must appear, in any order, in title or description', () {
      expect(matchesFilter(_c('Pasta e ceci', 'Thick, with the chickpea water.'), 'chickpea pasta'), isTrue);
      expect(matchesFilter(_c('Pasta e ceci'), 'pasta pizza'), isFalse);
    });

    test('the fold', () => expect(foldForFilter('ÀÉÎÕÜ Çñ'), 'aeiou cn'));
  });

  test('the new strings exist in all four languages', () {
    for (final code in ['en', 'it', 'es', 'fr']) {
      final l = lookupAppLocalizations(Locale(code));
      expect(l.filterHint, isNotEmpty, reason: code);
      expect(l.noFilterResults, isNotEmpty, reason: code);
    }
  });
}
