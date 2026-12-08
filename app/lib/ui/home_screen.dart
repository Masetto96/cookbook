import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'recipe_list.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets/cook_avatar.dart';
import 'widgets/dialogs.dart';
import 'widgets/hug_icon.dart';
import 'widgets/paper.dart';

/// "All  Savoury  Sweet": which recipes to show (null = all).
class KindChoice extends StatelessWidget {
  const KindChoice({super.key, required this.kind, required this.onChanged});

  final String? kind;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return WordChoice<String>(
      options: [
        ('', l.filterAll),
        (RecipeKind.savoury, l.filterSavoury),
        (RecipeKind.sweet, l.filterSweet),
      ],
      selected: kind ?? '',
      onSelected: (v) => onChanged(v.isEmpty ? null : v),
    );
  }
}

/// The "Recipes" tab: the latest recipes of the people I follow. On a
/// spread, savoury ones on the left page and sweet ones on the right, like
/// the two halves of a family cookbook; on a phone one list with the
/// All / Savoury / Sweet switch. Following nobody, it says where to find people.
class RecipesScreen extends StatefulWidget {
  const RecipesScreen({super.key});

  @override
  State<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends State<RecipesScreen> {
  final _savoury = RecipePager(kind: RecipeKind.savoury, following: true);
  final _sweet = RecipePager(kind: RecipeKind.sweet, following: true);
  final _all = RecipePager(following: true);

  /// Whether I follow anyone; null until known.
  bool? _hasFriends;

  List<RecipePager> get _pagers => [_savoury, _sweet, _all];

  @override
  void initState() {
    super.initState();
    for (final p in _pagers) {
      p.addListener(_changed);
    }
    recipesChanged.addListener(_reload);
    followsChanged.addListener(_reload);
    _loadFriends();
  }

  @override
  void dispose() {
    recipesChanged.removeListener(_reload);
    followsChanged.removeListener(_reload);
    for (final p in _pagers) {
      p.dispose();
    }
    super.dispose();
  }

  void _changed() => setState(() {});

  Future<void> _loadFriends() async {
    try {
      final people = await Repository.instance.listPeople();
      if (mounted) setState(() => _hasFriends = people.any((p) => p.following));
    } catch (e) {
      // The lists show their own error; assume friends so they are shown.
      if (mounted) setState(() => _hasFriends = true);
    }
  }

  void _reload() {
    _loadFriends();
    for (final p in _pagers) {
      if (p.started) p.reset();
    }
  }

  Future<void> _refresh() async {
    await Future.wait([_loadFriends(), for (final p in _pagers) if (p.started) p.reset()]);
  }

  /// Starts loading what this layout shows, the first time it is shown.
  void _ensure(List<RecipePager> pagers) {
    for (final p in pagers) {
      if (!p.started) {
        p.started = true;
        scheduleMicrotask(p.loadMore);
      }
    }
  }

  List<Widget> _list(RecipePager p, String empty) => _hasFriends == false
      ? const []
      : recipeLines(context, p.items, emptyText: empty, loading: p.loading || _hasFriends == null, error: p.error);

  /// Following nobody: where to find people.
  List<Widget> get _noFriends {
    final l = AppLocalizations.of(context);
    if (_hasFriends != false) return const [];
    return [
      PencilNote(l.recipesNoFriends),
      Align(
        alignment: Alignment.centerLeft,
        child: Transform.translate(
          offset: const Offset(-10, 0),
          child: TextButton.icon(
            onPressed: () => context.go('/friends'),
            icon: const HugIcon(hugging: false, size: 28),
            label: Text(l.tabFriends),
          ),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final wide = NotebookLayout.isWide(context);
    _ensure(wide ? [_savoury, _sweet] : [_all]);

    if (!wide) {
      final kind = _all.kind;
      return NotebookPages(
        left: const SizedBox(),
        right: const SizedBox(),
        phone: PageScroll(
          onNearEnd: _all.loadMore,
          onRefresh: _refresh,
          children: [
            PageTitle(l.tabRecent),
            if (_hasFriends == false)
              ..._noFriends
            else ...[
              KindChoice(
                kind: kind,
                onChanged: (k) {
                  _all.kind = k;
                  _all.reset();
                },
              ),
              const Gap(),
              ..._list(
                _all,
                switch (kind) {
                  RecipeKind.savoury => l.noFriendRecipesSavoury,
                  RecipeKind.sweet => l.noFriendRecipesSweet,
                  _ => l.noFriendRecipes,
                },
              ),
            ],
          ],
        ),
      );
    }

    return NotebookPages(
      left: PageScroll(
        onNearEnd: _savoury.loadMore,
        children: [
          PageTitle(l.tabRecent),
          if (_hasFriends == false)
            ..._noFriends
          else ...[
            SectionHeading(l.kindSavoury),
            ..._list(_savoury, l.noFriendRecipesSavoury),
          ],
        ],
      ),
      right: PageScroll(
        onNearEnd: _sweet.loadMore,
        children: [
          const Gap(3),
          if (_hasFriends != false) ...[
            SectionHeading(l.kindSweet),
            ..._list(_sweet, l.noFriendRecipesSweet),
          ],
        ],
      ),
    );
  }
}

/// The "Friends" tab: the people I follow (left page), and everyone else in
/// the cookbook to follow (right page; below on a phone).
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  List<PersonResult>? _people;
  Object? _error;

  @override
  void initState() {
    super.initState();
    followsChanged.addListener(_load);
    recipesChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    followsChanged.removeListener(_load);
    recipesChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final people = await Repository.instance.listPeople();
      if (mounted) {
        setState(() {
          _people = people;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final people = _people;

    List<Widget> rows(Iterable<PersonResult> list, String empty) {
      if (people == null) return [_error != null ? PencilNote(l.genericError) : const LoadingLine()];
      if (list.isEmpty) return [PencilNote(empty)];
      return [
        for (final p in list)
          PersonRow(
            key: ValueKey(p.id),
            person: p,
            trailing: FollowButton(
              following: p.following,
              name: p.displayName,
              compact: true,
              onChanged: (follow) async {
                try {
                  await setFollowing(p.id, follow);
                } catch (e) {
                  if (context.mounted) showError(context, e);
                  rethrow;
                }
              },
            ),
          ),
      ];
    }

    final friends = [
      PageTitle(l.tabFriends),
      ...rows(people?.where((p) => p.following) ?? const [], l.friendsNone),
    ];
    final others = [
      SectionHeading(l.friendsOthers),
      ...rows(people?.where((p) => !p.following) ?? const [], l.friendsNobodyElse),
    ];

    return NotebookPages(
      left: PageScroll(onRefresh: _load, children: friends),
      right: PageScroll(children: [const Gap(3), ...others]),
      phone: PageScroll(onRefresh: _load, children: [...friends, const Gap(), ...others]),
    );
  }
}

/// The "Search" tab: people and recipes (by title, description or ingredient).
/// On a spread: the search and the people on the left, recipes on the right.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _search = TextEditingController();
  final _recipes = RecipePager();
  Timer? _debounce;
  List<PersonResult> _people = [];

  /// Nothing typed: the latest recipes from everyone, no people.
  bool get _idle => _search.text.trim().isEmpty;

  @override
  void initState() {
    super.initState();
    _recipes.addListener(_changed);
    recipesChanged.addListener(_reload);
    scheduleMicrotask(_recipes.loadMore);
  }

  @override
  void dispose() {
    recipesChanged.removeListener(_reload);
    _recipes.dispose();
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  Future<void> _reload() async {
    final query = _search.text;
    _recipes.query = query.trim().isEmpty ? null : query;
    if (query.trim().isEmpty) {
      setState(() => _people = []);
      await _recipes.reset();
      return;
    }
    await Future.wait([_recipes.reset(), _loadPeople(query)]);
  }

  Future<void> _loadPeople(String query) async {
    try {
      final people = await Repository.instance.people(query);
      if (!mounted || query != _search.text) return; // a newer search started
      setState(() => _people = people);
    } catch (e) {
      // Recipes still show; a failed people search just shows no people.
      debugPrint('People search failed: $e');
    }
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _reload);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final wide = NotebookLayout.isWide(context);

    final search = [
      PageTitle(l.tabSearch),
      RuledField(
        controller: _search,
        hint: l.searchHint,
        autofocus: true,
        onChanged: _onSearchChanged,
        textInputAction: TextInputAction.search,
        textCapitalization: TextCapitalization.none,
        prefix: Icon(Icons.search, size: 20, color: n.pencil),
      ),
      const Gap(),
      KindChoice(
        kind: _recipes.kind,
        onChanged: (k) {
          _recipes.kind = k;
          _recipes.reset();
          setState(() {});
        },
      ),
    ];

    final people = [
      if (!_idle && _people.isNotEmpty) ...[
        const Gap(),
        SectionHeading(l.searchPeople),
        for (final p in _people) PersonRow(person: p),
      ],
    ];

    final recipes = [
      SectionHeading(_idle ? l.latestFromEveryone : l.searchRecipes),
      ...recipeLines(
        context,
        _recipes.items,
        emptyText: _idle ? l.noRecipesYet : l.noSearchResults,
        loading: _recipes.loading,
        error: _recipes.error,
      ),
    ];

    if (!wide) {
      return NotebookPages(
        left: const SizedBox(),
        right: const SizedBox(),
        phone: PageScroll(
          onNearEnd: _recipes.loadMore,
          children: [
            ...search,
            ...people,
            const Gap(),
            ...recipes,
          ],
        ),
      );
    }

    return NotebookPages(
      left: PageScroll(children: [...search, if (_idle) PencilNote(l.searchStart), ...people]),
      right: PageScroll(
        onNearEnd: _recipes.loadMore,
        children: [const Gap(3), ...recipes],
      ),
    );
  }
}

/// Someone found by the search, written like an entry in an address book:
/// their drawing, name, a dotted leader, how many recipes.
class PersonRow extends StatelessWidget {
  const PersonRow({super.key, required this.person, this.trailing});

  final PersonResult person;

  /// After the count (a follow button).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final p = person;
    return PaperTap(
      onTap: () => context.push('/user/${p.id}'),
      child: SizedBox(
        height: Rules.lines(2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: CookAvatar(avatarKey: p.avatarKey, colorKey: p.avatarColor, size: 36),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Baseline(
                baseline: Rules.pitch + Rules.baseline,
                baselineType: TextBaseline.alphabetic,
                child: DottedLeaderRow(
                  leading: Text(
                    p.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: n.bodyStrong,
                  ),
                  trailing: Text(
                    l.recipeCount(p.recipeCount),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: n.small,
                  ),
                ),
              ),
            ),
            if (trailing != null)
              Padding(padding: const EdgeInsets.only(left: 8, top: 10), child: trailing),
          ],
        ),
      ),
    );
  }
}

/// The "Favorites" tab. On a spread, savoury on the left, sweet on the right.
class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  List<RecipeCard>? _favorites;
  Object? _error;

  @override
  void initState() {
    super.initState();
    recipesChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    recipesChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final favorites = await Repository.instance.favoriteRecipes();
      if (mounted) setState(() => _favorites = favorites);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final all = _favorites ?? const <RecipeCard>[];
    final loading = _favorites == null && _error == null;

    List<Widget> list(Iterable<RecipeCard> recipes, String empty) =>
        recipeLines(context, recipes.toList(), emptyText: empty, loading: loading, error: _error, onReturn: _load);

    if (!NotebookLayout.isWide(context)) {
      return NotebookPages(
        left: const SizedBox(),
        right: const SizedBox(),
        phone: PageScroll(
          onRefresh: _load,
          children: [PageTitle(l.tabSaved), ...list(all, l.noFavorites)],
        ),
      );
    }

    final savoury = all.where((r) => r.kind != RecipeKind.sweet);
    final sweet = all.where((r) => r.kind == RecipeKind.sweet);
    return NotebookPages(
      left: PageScroll(children: [
        PageTitle(l.tabSaved),
        if (all.isEmpty && !loading)
          PencilNote(l.noFavorites)
        else ...[
          SectionHeading(l.kindSavoury),
          ...list(savoury, '–'),
        ],
      ]),
      right: PageScroll(children: [
        const Gap(3),
        if (all.isNotEmpty || loading) ...[
          SectionHeading(l.kindSweet),
          ...list(sweet, '–'),
        ],
      ]),
    );
  }
}
