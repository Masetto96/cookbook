import 'package:cookbook/data/models.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/recipe_list.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/paper.dart' show SectionHeading;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

final _filter = find.byKey(const ValueKey('list-filter'));
final _en = lookupAppLocalizations(const Locale('en'));
const _sizes = [('wide', Size(1440, 900)), ('phone', Size(390, 844))];

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.descendant(of: _filter, matching: find.byType(EditableText)), text);
  await tester.pumpAndSettle();
}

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

  late FakeRepository repo;
  setUp(() {
    repo = FakeRepository();
    Repository.instance = repo;
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
  });

  group('Favorites', () {
    void favouriteAll() => repo.favorites.addAll(FakeRepository.cards.map((c) => c.id));

    for (final (name, size) in _sizes) {
      testWidgets('$name: a few favourites, no filter line', (tester) async {
        await pumpNotebook(tester, size: size, location: '/favorites');
        expect(find.text('Pizza del venerdì'), findsOneWidget);
        expect(_filter, findsNothing);
      });

      testWidgets('$name: 14 favourites, typing narrows the list', (tester) async {
        favouriteAll();
        await pumpNotebook(tester, size: size, location: '/favorites');
        expect(_filter, findsOneWidget);
        await _type(tester, 'tiramisu');
        expect(find.text('Tiramisù della zia Carla'), findsOneWidget);
        expect(find.text('Tiramisù classico'), findsOneWidget);
        expect(find.text('Pizza del venerdì'), findsNothing);
      });
    }

    testWidgets('nothing matches: one note pointing to Search', (tester) async {
      favouriteAll();
      await pumpNotebook(tester, location: '/favorites');
      await _type(tester, 'zzz');
      expect(find.text(_en.noFilterResults), findsOneWidget);
      expect(find.widgetWithText(SectionHeading, _en.kindSavoury), findsNothing);
      expect(find.widgetWithText(SectionHeading, _en.kindSweet), findsNothing);
    });

    testWidgets('phone: nothing matches says so', (tester) async {
      favouriteAll();
      await pumpNotebook(tester, size: const Size(390, 844), location: '/favorites');
      await _type(tester, 'zzz');
      expect(find.text(_en.noFilterResults), findsOneWidget);
    });

    testWidgets('wide: only sweet matches: Savoury shows a dash', (tester) async {
      favouriteAll();
      await pumpNotebook(tester, location: '/favorites');
      await _type(tester, 'tiramisu');
      expect(find.widgetWithText(SectionHeading, _en.kindSavoury), findsOneWidget);
      expect(find.text('–'), findsOneWidget);
      final middle = tester.view.physicalSize.width / 2;
      expect(tester.getTopLeft(find.text('Tiramisù classico')).dx, greaterThan(middle));
    });

    testWidgets('wide: with the filter line, Savoury and Sweet stay level', (tester) async {
      favouriteAll();
      await pumpNotebook(tester, location: '/favorites');
      double top(String heading) => tester.getTopLeft(find.widgetWithText(SectionHeading, heading)).dy;
      expect(top(_en.kindSweet), top(_en.kindSavoury));
    });

    testWidgets('the filter survives a reload', (tester) async {
      favouriteAll();
      await pumpNotebook(tester, location: '/favorites');
      await _type(tester, 'tiramisu');
      notifyRecipesChanged();
      await tester.pumpAndSettle();
      expect(find.text('Tiramisù classico'), findsOneWidget);
      expect(find.text('Pizza del venerdì'), findsNothing);
    });

    testWidgets('dropping to 12 hides the field and clears the filter', (tester) async {
      favouriteAll();
      await pumpNotebook(tester, location: '/favorites');
      await _type(tester, 'tiramisu');
      repo.favorites.removeAll(['r4', 'r6']);
      notifyRecipesChanged();
      await tester.pumpAndSettle();
      expect(_filter, findsNothing);
      expect(find.text('Pizza del venerdì'), findsOneWidget);
      expect(find.text('Tiramisù classico'), findsOneWidget);
    });
  });
}
