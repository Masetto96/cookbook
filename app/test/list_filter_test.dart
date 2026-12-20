import 'package:cookbook/data/models.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/recipe_list.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/paper.dart' show RuledPaper, SectionHeading;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

final _filter = find.byKey(const ValueKey('list-filter'));
final _en = lookupAppLocalizations(const Locale('en'));
const _sizes = [('wide', Size(1440, 900)), ('phone', Size(390, 844))];

/// The filter line is big enough for a finger and named for screen readers;
/// the empty line under the field is part of it.
Future<void> _expectRoomyFilter(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await tester.ensureVisible(_filter); // below the fold on a phone profile
  await tester.pumpAndSettle();
  final box = tester.getRect(_filter);
  expect(box.height, greaterThanOrEqualTo(48));
  final field = find.descendant(of: _filter, matching: find.byType(EditableText));
  expect(tester.widget<EditableText>(field).focusNode.hasFocus, isFalse);
  await tester.tapAt(Offset(box.center.dx, box.bottom - 4));
  await tester.pump();
  expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.descendant(of: _filter, matching: find.byType(EditableText)), text);
  await tester.pumpAndSettle();
}

/// Marco (u4) and Nonna Lia (u3) have written 12 more loaves than the cookbook holds.
class _Prolific extends FakeRepository {
  /// How many loaves each of them has written on top of the cookbook's.
  int extra = 12;

  @override
  Future<List<RecipeCard>> recipesBy(String authorId) async => [
        ...await super.recipesBy(authorId),
        if (authorId == 'u4' || authorId == 'u3')
          for (var i = 0; i < extra; i++) FakeRepository.extraCard('x$authorId$i', 'Pane $i', authorId, RecipeKind.savoury),
      ];
}

PersonResult _p(String name, [String username = 'x']) =>
    PersonResult(id: name, username: username, displayName: name, recipeCount: 0);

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

    test('curly and straight apostrophes meet', () {
      expect(matchesFilter(_c("Pasta all'amatriciana"), 'all’amatriciana'), isTrue);
      expect(matchesFilter(_c('Pasta all’amatriciana'), "all'amatriciana"), isTrue);
    });

    test('punctuation between words is not part of them', () {
      expect(matchesFilter(_c('Pasta e ceci'), 'pasta, ceci'), isTrue);
      expect(matchesFilter(_c('Pasta e ceci'), 'ceci.'), isTrue);
      expect(matchesFilter(_c('Cacio e pepe'), 'cacio-e-pepe'), isTrue);
      expect(matchesFilter(_c("Pasta all'amatriciana"), "all'amatriciana"), isTrue);
      expect(matchesFilter(_c('Pasta alla amatriciana'), "all'amatriciana"), isFalse);
    });

    test('emoji and symbols are words too', () {
      expect(matchesFilter(_c('🎄 Panettone'), '🎄'), isTrue);
      expect(matchesFilter(_c('Torta di mele'), '🎄'), isFalse);
    });

    test('quotes around a word are not part of it', () {
      expect(matchesFilter(_c('Pasta e ceci'), "'pasta'"), isTrue);
      expect(matchesFilter(_c('Pasta e ceci'), '‘pasta’'), isTrue);
      expect(matchesFilter(_c("Pasta all'amatriciana"), "'all'amatriciana'"), isTrue);
    });

    test('filterRecipes keeps the matches, in order', () {
      final a = _c('Tiramisù classico'), b = _c('Pizza del venerdì'), c = _c('Tiramisù della zia');
      expect(filterRecipes([a, b, c], 'tiramisu'), [a, c]);
      expect(filterRecipes([a, b, c], ''), [a, b, c]);
    });

    test('French ligatures fold to two letters', () {
      expect(matchesFilter(_c('Bœuf bourguignon'), 'boeuf'), isTrue);
      expect(matchesFilter(_c('Ex æquo'), 'AEQUO'), isTrue);
    });
  });

  group('filterPeople', () {
    List<String> names(List<PersonResult> people) => [for (final p in people) p.displayName];

    test('a blank query keeps everyone, in order', () {
      final people = [_p('Giulia Rossi'), _p('Anna')];
      expect(names(filterPeople(people, '')), ['Giulia Rossi', 'Anna']);
      expect(names(filterPeople(people, '   ')), ['Giulia Rossi', 'Anna']);
    });

    test('ignores case and accents, both ways', () {
      expect(filterPeople([_p('Lúcia')], 'lucia'), hasLength(1));
      expect(filterPeople([_p('Lucia')], 'LÚ'), hasLength(1));
    });

    test('does not look at the username', () {
      expect(filterPeople([_p('Nonna Lia', 'nonnalia')], 'nonnalia'), isEmpty);
    });

    test('every word, in any order', () {
      expect(filterPeople([_p('Giulia Rossi')], 'rossi giulia'), hasLength(1));
      expect(filterPeople([_p('Giulia Rossi')], 'giulia marco'), isEmpty);
    });

    test('anywhere in the name', () {
      expect(names(filterPeople([_p('Giulia Rossi'), _p('Nonna Lia'), _p('Anna')], 'lia')),
          ['Giulia Rossi', 'Nonna Lia']);
    });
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

    // Friends' recipes can be on the right page too: look at the left page.
    Finder left(Finder f) => find.descendant(of: find.byType(RuledPaper).first, matching: f);

    /// The phone shows one list at a time: open the favorites.
    Future<void> openFavorites(WidgetTester tester, Size size) async {
      await pumpNotebook(tester, size: size, location: '/recipes');
      if (size.width < 900) {
        await tester.tap(find.text(_en.tabSaved));
        await tester.pumpAndSettle();
      }
    }

    Future<void> chooseSweet(WidgetTester tester) async {
      await tester.tap(find.text(_en.kindSweet));
      await tester.pumpAndSettle();
    }

    for (final (name, size) in _sizes) {
      testWidgets('$name: a few favourites, no filter line', (tester) async {
        await openFavorites(tester, size);
        expect(left(find.text('Pizza del venerdì')), findsOneWidget);
        expect(_filter, findsNothing);
      });

      testWidgets('$name: 14 favourites, typing narrows the list', (tester) async {
        favouriteAll();
        await openFavorites(tester, size);
        expect(_filter, findsOneWidget);
        await chooseSweet(tester);
        await _type(tester, 'tiramisu');
        expect(left(find.text('Tiramisù della zia Carla')), findsOneWidget);
        expect(left(find.text('Tiramisù classico')), findsOneWidget);
        expect(left(find.text('Torta di mele')), findsNothing);
      });

      testWidgets('$name: the filter line is easy to tap', (tester) async {
        favouriteAll();
        await openFavorites(tester, size);
        await _expectRoomyFilter(tester);
      });
    }

    testWidgets('nothing matches: one note pointing to Search', (tester) async {
      favouriteAll();
      await openFavorites(tester, const Size(1440, 900));
      await _type(tester, 'zzz');
      expect(left(find.text(_en.noFilterResults)), findsOneWidget);
    });

    testWidgets('phone: nothing matches says so', (tester) async {
      favouriteAll();
      await openFavorites(tester, const Size(390, 844));
      await _type(tester, 'zzz');
      expect(left(find.text(_en.noFilterResults)), findsOneWidget);
    });

    testWidgets('only sweet matches: Savoury says so, Sweet has them', (tester) async {
      favouriteAll();
      await openFavorites(tester, const Size(1440, 900));
      await _type(tester, 'tiramisu');
      expect(left(find.text(_en.noFilterResults)), findsOneWidget);
      await chooseSweet(tester);
      expect(left(find.text(_en.noFilterResults)), findsNothing);
      expect(left(find.text('Tiramisù classico')), findsOneWidget);
    });

    testWidgets('the filter survives a reload', (tester) async {
      favouriteAll();
      await openFavorites(tester, const Size(1440, 900));
      await chooseSweet(tester);
      await _type(tester, 'tiramisu');
      notifyRecipesChanged();
      await tester.pumpAndSettle();
      expect(left(find.text('Tiramisù classico')), findsOneWidget);
      expect(left(find.text('Torta di mele')), findsNothing);
    });

    testWidgets('exactly 13 favourites show the filter line', (tester) async {
      repo.favorites.addAll(['r2', 'r4', 'r5', 'r6', 'r7', 'r8', 'r9', 'r10', 'r11', 'r13']);
      expect(repo.favorites, hasLength(kFilterFrom));
      await openFavorites(tester, const Size(1440, 900));
      expect(_filter, findsOneWidget);
    });

    testWidgets('exactly 13 favourites keep the filter through a reload', (tester) async {
      repo.favorites.addAll(['r2', 'r4', 'r5', 'r6', 'r7', 'r8', 'r9', 'r10', 'r11', 'r13']);
      await openFavorites(tester, const Size(1440, 900));
      await _type(tester, 'tiramisu');
      notifyRecipesChanged();
      await tester.pumpAndSettle();
      expect(_filter, findsOneWidget);
      expect(left(find.text(_en.noFilterResults)), findsOneWidget);
    });

    testWidgets('dropping to 12 hides the field and clears the filter', (tester) async {
      favouriteAll();
      await openFavorites(tester, const Size(1440, 900));
      await _type(tester, 'tiramisu');
      repo.favorites.removeAll(['r4', 'r6']);
      notifyRecipesChanged();
      await tester.pumpAndSettle();
      expect(_filter, findsNothing);
      expect(left(find.text('Pizza del venerdì')), findsOneWidget);
    });
  });

  group('Someone\'s page', () {
    late _Prolific prolific;
    setUp(() => Repository.instance = prolific = _Prolific());

    for (final (name, size) in _sizes) {
      testWidgets('$name: a page with 15 recipes shows the filter under Recipes', (tester) async {
        await pumpNotebook(tester, size: size, location: '/user/u4');
        expect(_filter, findsOneWidget);
        final heading = find.widgetWithText(SectionHeading, _en.searchRecipes);
        expect(tester.getTopLeft(_filter).dy, greaterThan(tester.getTopLeft(heading).dy));
      });

      testWidgets('$name: the filter line is easy to tap', (tester) async {
        await pumpNotebook(tester, size: size, location: '/user/u4');
        await _expectRoomyFilter(tester);
      });
    }

    testWidgets('typing on someone\'s page narrows their recipes', (tester) async {
      await pumpNotebook(tester, location: '/user/u4');
      await _type(tester, 'pizza');
      expect(find.text('Pizza del venerdì'), findsOneWidget);
      expect(find.text('Pane 0'), findsNothing);
    });

    testWidgets('nothing matches on someone\'s page says so', (tester) async {
      await pumpNotebook(tester, location: '/user/u4');
      await _type(tester, 'zzz');
      expect(find.text(_en.noFilterResults), findsOneWidget);
    });

    testWidgets('a short page has no filter', (tester) async {
      await pumpNotebook(tester, location: '/user/u2');
      expect(find.text('Branzino al forno'), findsOneWidget);
      expect(_filter, findsNothing);
    });

    testWidgets('a page with exactly 13 recipes shows the filter and keeps it through a reload', (tester) async {
      prolific.extra = 10; // 3 of the cookbook's + 10 = 13
      await pumpNotebook(tester, location: '/user/u4');
      expect(_filter, findsOneWidget);
      await _type(tester, 'pane');
      notifyRecipesChanged();
      await tester.pumpAndSettle();
      expect(_filter, findsOneWidget);
      expect(find.text('Pizza del venerdì'), findsNothing);
    });

    testWidgets('a page dropping to 12 hides the field and clears the filter', (tester) async {
      await pumpNotebook(tester, location: '/user/u4');
      await _type(tester, 'pane');
      expect(find.text('Pizza del venerdì'), findsNothing);
      prolific.extra = 9; // 3 of the cookbook's + 9 = 12
      notifyRecipesChanged();
      await tester.pumpAndSettle();
      expect(_filter, findsNothing);
      expect(find.text('Pizza del venerdì'), findsOneWidget);
    });

    testWidgets('moving to another person clears the filter', (tester) async {
      final router = await pumpNotebook(tester, location: '/user/u4');
      await _type(tester, 'pizza');
      router.go('/user/u3');
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(find.descendant(of: _filter, matching: find.byType(EditableText))).controller.text, isEmpty);
      expect(find.text('Pane 0'), findsOneWidget);
    });
  });
}
