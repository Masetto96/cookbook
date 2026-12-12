import 'package:cookbook/data/models.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/recipe_list.dart' show ListFilter, RecipeRow;
import 'package:cookbook/ui/recipes_screen.dart' show RecipesScreen, recipesSort;
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/paper.dart' show RuledPaper, SectionHeading;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show isSelected, pumpNotebook, tab;

const _phone = Size(390, 844);
final _en = lookupAppLocalizations(const Locale('en'));
final _note = find.text(_en.fromEveryoneNote);

/// Marks nothing here as written by anyone but me.
class _AloneRepository extends FakeRepository {
  @override
  Future<List<RecipeCard>> followingRecipes({String? kind, int page = 0, String? sort}) async {
    askedSorts.add(sort);
    return [];
  }

  @override
  Future<bool> friendsHaveRecipes() async => false;
}

/// Whether [word] is the chosen one of its row of words.
bool _chosen(WidgetTester tester, String word) {
  final choice = find.ancestor(
    of: find.text(word),
    matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.inMutuallyExclusiveGroup == true),
  );
  return tester.widget<Semantics>(choice.first).properties.selected == true;
}

/// Favorites that cannot be loaded at first, then only savoury ones.
class _FlakyRepository extends FakeRepository {
  bool failing = true;

  @override
  Future<List<RecipeCard>> favoriteRecipes() async {
    if (failing) throw StateError('offline');
    return [for (final c in await super.favoriteRecipes()) if (c.kind == RecipeKind.savoury) c];
  }
}

/// The titles of the recipes on the right page, top to bottom.
List<String> _friendTitles(WidgetTester tester) {
  final middle = tester.view.physicalSize.width / 2 - 100; // the right page starts a little left of it
  final rows = find.byType(RecipeRow);
  return [
    for (var i = 0; i < rows.evaluate().length; i++)
      if (tester.getTopLeft(rows.at(i)).dx > middle) tester.widget<RecipeRow>(rows.at(i)).recipe.title
  ];
}

void main() {
  late FakeRepository repo;
  setUp(() {
    repo = FakeRepository(); // follows Giulia (u2) and Nonna Lia (u3)
    Repository.instance = repo;
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
    recipesSort.value = RecipeSort.forYou;
  });

  testWidgets('wide: Favorites opens on Savoury, Sweet shows only sweet', (tester) async {
    await pumpNotebook(tester, location: '/recipes');
    // Giulia's tiramisu is on the right page too: look at the left page.
    Finder left(String title) => find.descendant(of: find.byType(RuledPaper).first, matching: find.text(title));
    expect(left('Pizza del venerdì'), findsOneWidget);
    expect(left('Tiramisù della zia Carla'), findsNothing);
    await tester.tap(find.text('Sweet'));
    await tester.pumpAndSettle();
    expect(left('Pizza del venerdì'), findsNothing);
    expect(left('Tiramisù della zia Carla'), findsOneWidget);
  });

  testWidgets('wide: From friends opens on For you', (tester) async {
    await pumpNotebook(tester, location: '/recipes');
    expect(repo.askedSorts.first, 'for_you');
    expect(_chosen(tester, 'For you'), isTrue);
    await tester.tap(find.text('Newest'));
    await tester.pumpAndSettle();
    expect(repo.askedSorts.last, 'newest');
    expect(_chosen(tester, 'Newest'), isTrue);
  });

  testWidgets('phone: opens on From friends; Favorites shows Savoury / Sweet', (tester) async {
    await pumpNotebook(tester, size: _phone, location: '/recipes');
    expect(find.text('For you'), findsOneWidget);
    expect(find.text('Savoury'), findsNothing);
    await tester.tap(find.text('Favorites'));
    await tester.pumpAndSettle();
    expect(find.text('Savoury'), findsOneWidget);
    expect(find.text('For you'), findsNothing);
  });

  testWidgets('the order is remembered', (tester) async {
    await pumpNotebook(tester, location: '/recipes');
    await tester.tap(find.text('Newest'));
    await tester.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getString('recipes_sort'), 'newest');

    await tester.pumpWidget(const SizedBox());
    recipesSort.value = RecipeSort.forYou; // as after a restart
    await recipesSort.load();
    final again = FakeRepository();
    Repository.instance = again;
    await pumpNotebook(tester, location: '/recipes');
    expect(again.askedSorts.first, 'newest');
    expect(again.askedSorts, everyElement('newest'));
  });

  testWidgets('a remembered Newest is asked for from the very first call', (tester) async {
    SharedPreferences.setMockInitialValues({'recipes_sort': 'newest'});
    await recipesSort.load();
    await pumpNotebook(tester, location: '/recipes');
    expect(repo.askedSorts.first, 'newest');
    expect(_chosen(tester, 'Newest'), isTrue);
  });

  testWidgets('switching order starts the list again', (tester) async {
    repo.myTastes = ['fish'];
    await pumpNotebook(tester, location: '/recipes');
    final forYou = _friendTitles(tester);
    expect(forYou.first, 'Branzino al forno');
    await tester.tap(find.text('Newest'));
    await tester.pumpAndSettle();
    final newest = [for (final c in await repo.followingRecipes(sort: 'newest')) c.title];
    expect(newest, isNot(forYou));
    expect(_friendTitles(tester), newest);
  });

  testWidgets('following nobody: everyone\'s recipes, with the note', (tester) async {
    repo.follows.clear();
    final router = await pumpNotebook(tester, location: '/recipes');
    expect(_note, findsOneWidget);
    expect(_friendTitles(tester), isNotEmpty);
    expect(_friendTitles(tester), isNot(contains('Ragù del giovedì'))); // mine
    await tester.tap(_note);
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/friends');
  });

  testWidgets('a follow from elsewhere takes the note away', (tester) async {
    repo.follows.clear();
    await pumpNotebook(tester, location: '/recipes');
    expect(_note, findsOneWidget);
    repo.follows.add('u2');
    followsChanged.value++;
    await tester.pumpAndSettle();
    expect(_note, findsNothing);
    expect(_friendTitles(tester).toSet(), {'Tiramisù della zia Carla', 'Branzino al forno', 'Giardiniera'});
  });

  testWidgets('favoriting a friend\'s recipe puts it in Favorites on coming back', (tester) async {
    final router = await pumpNotebook(tester, location: '/recipes');
    expect(repo.favorites, isNot(contains('r7')));
    await tester.tap(find.text('Branzino al forno'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Favorite'));
    await tester.pumpAndSettle();
    expect(repo.favorites, contains('r7'));
    router.pop();
    await tester.pumpAndSettle();
    final middle = tester.view.physicalSize.width / 2 - 100;
    final onLeft = find.byWidgetPredicate((w) => w is RecipeRow && w.recipe.id == 'r7');
    expect([for (var i = 0; i < onLeft.evaluate().length; i++) tester.getTopLeft(onLeft.at(i)).dx < middle], contains(true));
  });

  testWidgets('a new name does not restart the list; new tastes do', (tester) async {
    await pumpNotebook(tester, location: '/recipes');
    myProfile.value = await repo.profile('u1');
    await tester.pumpAndSettle();
    final asked = repo.askedSorts.length;
    myProfile.value = const Profile(id: 'u1', username: 'stefano', displayName: 'Stefano S.');
    await tester.pumpAndSettle();
    expect(repo.askedSorts, hasLength(asked));
    repo.myTastes = ['fish'];
    myProfile.value = await repo.profile('u1');
    await tester.pumpAndSettle();
    expect(repo.askedSorts.length, greaterThan(asked));
  });

  testWidgets('new tastes reorder For you', (tester) async {
    await pumpNotebook(tester, location: '/recipes');
    expect(_friendTitles(tester).first, isNot('Branzino al forno'));
    repo.myTastes = ['fish'];
    myProfile.value = await repo.profile('u1');
    await tester.pumpAndSettle();
    expect(_friendTitles(tester).first, 'Branzino al forno');
  });

  testWidgets('nobody else has recipes: the note', (tester) async {
    Repository.instance = _AloneRepository();
    await pumpNotebook(tester, location: '/recipes');
    expect(find.text(_en.nobodyElseCooks), findsOneWidget);
    expect(_note, findsNothing);
  });

  testWidgets('the name filter counts both kinds, narrows the chosen one', (tester) async {
    repo.favorites.addAll(['r2', 'r4', 'r5', 'r6', 'r7', 'r8', 'r9', 'r10', 'r11', 'r13']);
    await pumpNotebook(tester, location: '/recipes');
    final filter = find.byKey(const ValueKey('list-filter'));
    expect(filter, findsOneWidget);
    // Savoury is chosen; the title typed is a sweet one.
    await tester.enterText(find.descendant(of: filter, matching: find.byType(EditableText)), 'tiramisu');
    await tester.pumpAndSettle();
    expect(find.text(_en.noFilterResults), findsOneWidget);
    await tester.tap(find.text('Sweet'));
    await tester.pumpAndSettle();
    expect(find.text('Tiramisù classico'), findsWidgets);
    expect(find.byType(ListFilter), findsOneWidget);
  });

  testWidgets('an old /favorites link opens Recipes', (tester) async {
    final router = await pumpNotebook(tester, location: '/favorites');
    expect(find.byType(RecipesScreen), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/recipes');
    expect(isSelected(tester, tab('Recipes')), isTrue);
  });

  testWidgets('wide: the two headings are level, with and without the filter line', (tester) async {
    double top(String heading) => tester.getTopLeft(find.widgetWithText(SectionHeading, heading)).dy;
    await pumpNotebook(tester, location: '/recipes');
    expect(top('Favorites'), top('From friends'));
    expect(find.byKey(const ValueKey('list-filter')), findsNothing);

    repo.favorites.addAll(['r2', 'r4', 'r5', 'r6', 'r7', 'r8', 'r9', 'r10', 'r11', 'r13']);
    notifyRecipesChanged();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('list-filter')), findsOneWidget);
    expect(top('Favorites'), top('From friends'));
  });

  testWidgets('a favorites list that failed once, then loads, shows the empty note', (tester) async {
    final flaky = _FlakyRepository();
    Repository.instance = flaky;
    await pumpNotebook(tester, location: '/recipes');
    expect(find.text(_en.genericError), findsWidgets);
    flaky.failing = false;
    notifyRecipesChanged();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sweet'));
    await tester.pumpAndSettle();
    expect(find.text(_en.noFavoritesSweet), findsOneWidget);
    expect(find.text(_en.genericError), findsNothing);
  });

  test('the words are in all four languages', () {
    const words = {
      'en': ['Recipes', 'From friends', 'For you', 'Newest'],
      'it': ['Ricette', 'Dalle amicizie', 'Per te', 'Più recenti'],
      'es': ['Recetas', 'De tus amistades', 'Para ti', 'Más recientes'],
      'fr': ['Recettes', 'De tes proches', 'Pour toi', 'Les plus récentes'],
    };
    final en = lookupAppLocalizations(const Locale('en'));
    for (final MapEntry(key: code, value: w) in words.entries) {
      final l = lookupAppLocalizations(Locale(code));
      expect([l.tabRecipes, l.fromFriends, l.sortForYou, l.sortNewest], w, reason: code);
      final own = {
        'fromEveryoneNote': (l.fromEveryoneNote, en.fromEveryoneNote),
        'noFavoritesSavoury': (l.noFavoritesSavoury, en.noFavoritesSavoury),
        'noFavoritesSweet': (l.noFavoritesSweet, en.noFavoritesSweet),
        'nobodyElseCooks': (l.nobodyElseCooks, en.nobodyElseCooks),
      };
      for (final MapEntry(key: key, value: (mine, english)) in own.entries) {
        expect(mine.trim(), isNotEmpty, reason: '$code $key');
        if (code != 'en') expect(mine, isNot(english), reason: '$code $key');
      }
    }
  });
}
