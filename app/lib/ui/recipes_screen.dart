import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'recipe_list.dart';
import 'session.dart';
import 'widgets/paper.dart';

/// The order of the friends' recipes on the Recipes tab: [RecipeSort.forYou]
/// until the person chooses another; that choice is remembered on this device.
/// Read once at the start, so the tab opens in the right order at once.
class RecipeSortController extends ValueNotifier<String> {
  RecipeSortController() : super(RecipeSort.forYou);

  /// Where the chosen order is remembered.
  static const prefsKey = 'recipes_sort';

  /// Reads the remembered choice, if any.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      value = prefs.getString(prefsKey) == RecipeSort.newest ? RecipeSort.newest : RecipeSort.forYou;
    } catch (e) {
      debugPrint('Could not read the order of recipes: $e');
    }
  }

  /// Switches to [sort] and remembers it.
  Future<void> choose(String sort) async {
    value = sort;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, sort);
    } catch (e) {
      debugPrint('Could not remember the order of recipes: $e');
    }
  }
}

/// The app-wide order of the friends' recipes.
final recipesSort = RecipeSortController();

/// The "Recipes" tab: my favorites (savoury or sweet) and what my friends
/// cook (the recipes that suit me first, or the newest). On a spread,
/// favorites on the left and friends on the right; on a phone, one of the
/// two at a time, opening on the friends'.
class RecipesScreen extends StatefulWidget {
  const RecipesScreen({super.key});

  @override
  State<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends State<RecipesScreen> {
  List<RecipeCard>? _favorites;
  Object? _error;
  final _filter = TextEditingController();

  /// Which favorites are shown: [RecipeKind.savoury] or [RecipeKind.sweet].
  String _kind = RecipeKind.savoury;

  /// On a phone: whether the favorites are shown instead of the friends'.
  bool _phoneFavorites = false;

  final _recipes = RecipePager(following: true, sort: recipesSort.value);

  /// Whether anyone I follow has written a recipe; null until known.
  bool? _friendsHave;

  @override
  void initState() {
    super.initState();
    _recipes.addListener(_changed);
    recipesChanged.addListener(_loadFavorites);
    recipesChanged.addListener(_reloadFriends);
    followsChanged.addListener(_reloadFriends);
    _tastes = myProfile.value?.tasteTags ?? const [];
    myProfile.addListener(_profileChanged);
    _loadFavorites();
    _loadFriendsHave();
    _recipes.loadMore();
  }

  @override
  void dispose() {
    recipesChanged.removeListener(_loadFavorites);
    recipesChanged.removeListener(_reloadFriends);
    followsChanged.removeListener(_reloadFriends);
    myProfile.removeListener(_profileChanged);
    _recipes.dispose();
    _filter.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  /// My taste tags as last seen: only a change of them reorders For you.
  late List<String> _tastes;

  void _profileChanged() {
    final tastes = myProfile.value?.tasteTags ?? const <String>[];
    if (listEquals(tastes, _tastes)) return;
    _tastes = tastes;
    if (_recipes.sort == RecipeSort.forYou) _reloadFriends();
  }

  Future<void> _chooseSort(String sort) async {
    _recipes.sort = sort;
    unawaited(_recipes.reset());
    await recipesSort.choose(sort);
  }

  Future<void> _loadFavorites() async {
    try {
      final favorites = await Repository.instance.favoriteRecipes();
      if (!mounted) return;
      setState(() {
        _favorites = favorites;
        _error = null;
      });
      // A short list has no filter line: nothing may stay hidden behind it.
      if (favorites.length < kFilterFrom) _filter.clear();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Counts the asks, so that only the latest answer is kept.
  int _haveAsked = 0;

  Future<void> _loadFriendsHave() async {
    final asked = ++_haveAsked;
    try {
      final have = await Repository.instance.friendsHaveRecipes();
      if (mounted && asked == _haveAsked) setState(() => _friendsHave = have);
    } catch (e) {
      // Keep what was known (nothing yet: no claim, so no note).
      debugPrint('Could not tell whether friends have recipes: $e');
    }
  }

  /// The friends' list again, from the top (follows, tastes or recipes changed).
  Future<void> _reloadFriends() async {
    unawaited(_loadFriendsHave());
    await _recipes.reset();
  }

  Future<void> _refresh() => Future.wait([_loadFavorites(), _reloadFriends()]);

  // ------------------------------------------------------------ favorites

  /// The Savoury / Sweet switch, the filter line (many favorites), then the
  /// favorites of the chosen kind.
  List<Widget> _favoritesList(AppLocalizations l) {
    final all = _favorites ?? const <RecipeCard>[];
    final loading = _favorites == null && _error == null;
    final ofKind = all.where((r) => (r.kind == RecipeKind.sweet) == (_kind == RecipeKind.sweet)).toList();
    final shown = filterRecipes(ofKind, _filter.text);
    final nothingFound = ofKind.isNotEmpty && shown.isEmpty;
    return [
      WordChoice<String>(
        options: [(RecipeKind.savoury, l.kindSavoury), (RecipeKind.sweet, l.kindSweet)],
        selected: _kind,
        onSelected: (k) => setState(() => _kind = k),
      ),
      const Gap(),
      if (_filtering)
        ListFilter(key: const ValueKey('list-filter'), controller: _filter, onChanged: (_) => setState(() {})),
      ...recipeLines(
        context,
        shown,
        emptyText: nothingFound
            ? l.noFilterResults
            : all.isEmpty
                ? l.noFavorites
                : _kind == RecipeKind.sweet
                    ? l.noFavoritesSweet
                    : l.noFavoritesSavoury,
        loading: loading,
        error: _error,
        onReturn: _loadFavorites,
      ),
    ];
  }

  /// The name filter counts both kinds of favorites, not the chosen one.
  bool get _filtering => (_favorites?.length ?? 0) >= kFilterFrom;

  // -------------------------------------------------------------- friends

  /// The For you / Newest switch, the note when it is everyone's recipes,
  /// then the recipes.
  List<Widget> _friendsList(AppLocalizations l) {
    final nobodyElse = _friendsHave == false;
    return [
      WordChoice<String>(
        options: [(RecipeSort.forYou, l.sortForYou), (RecipeSort.newest, l.sortNewest)],
        selected: _recipes.sort,
        onSelected: _chooseSort,
      ),
      const Gap(),
      if (nobodyElse && _recipes.items.isNotEmpty) const _EveryoneNote(),
      ...recipeLines(
        context,
        _recipes.items,
        emptyText: nobodyElse ? l.nobodyElseCooks : l.noFriendRecipes,
        loading: _recipes.loading || !_recipes.started,
        error: _recipes.error,
        onReturn: _loadFavorites, // a favorite may have been added there
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);

    if (!NotebookLayout.isWide(context)) {
      return NotebookPages(
        left: const SizedBox(),
        right: const SizedBox(),
        phone: PageScroll(
          onNearEnd: _phoneFavorites ? null : _recipes.loadMore,
          onRefresh: _refresh,
          children: [
            PageTitle(l.tabRecipes),
            WordChoice<bool>(
              options: [(true, l.tabSaved), (false, l.fromFriends)],
              selected: _phoneFavorites,
              onSelected: (v) => setState(() => _phoneFavorites = v),
            ),
            const Gap(),
            ..._phoneFavorites ? _favoritesList(l) : _friendsList(l),
          ],
        ),
      );
    }

    return NotebookPages(
      left: PageScroll(
        onRefresh: _loadFavorites,
        children: [
          PageTitle(l.tabRecipes),
          SectionHeading(l.tabSaved),
          ..._favoritesList(l),
        ],
      ),
      right: PageScroll(
        onNearEnd: _recipes.loadMore,
        onRefresh: _reloadFriends,
        children: [
          // Level with the left page, whose title takes three lines.
          const Gap(3),
          SectionHeading(l.fromFriends),
          ..._friendsList(l),
        ],
      ),
    );
  }
}

/// "You don't follow anyone with recipes yet, so here's what everyone is
/// cooking." in pencil; tap to go and find people to follow.
class _EveryoneNote extends StatelessWidget {
  const _EveryoneNote();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PaperTap(
      onTap: () => context.go('/friends'),
      semanticLabel: l.fromEveryoneNote,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Rules.pitch * 2),
        child: ExcludeSemantics(child: PencilNote(l.fromEveryoneNote)),
      ),
    );
  }
}
