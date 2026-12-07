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

/// The "Recipes" tab: the latest recipes. On a spread, savoury ones on the
/// left page and sweet ones on the right, like the two halves of a family
/// cookbook; on a phone one list with the All / Savoury / Sweet switch.
class RecipesScreen extends StatefulWidget {
  const RecipesScreen({super.key});

  @override
  State<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends State<RecipesScreen> {
  final _savoury = RecipePager(kind: RecipeKind.savoury);
  final _sweet = RecipePager(kind: RecipeKind.sweet);
  final _all = RecipePager();

  List<RecipePager> get _pagers => [_savoury, _sweet, _all];

  @override
  void initState() {
    super.initState();
    for (final p in _pagers) {
      p.addListener(_changed);
    }
    recipesChanged.addListener(_reload);
  }

  @override
  void dispose() {
    recipesChanged.removeListener(_reload);
    for (final p in _pagers) {
      p.dispose();
    }
    super.dispose();
  }

  void _changed() => setState(() {});

  void _reload() {
    for (final p in _pagers) {
      if (p.started) p.reset();
    }
  }

  Future<void> _refresh() => Future.wait([for (final p in _pagers) if (p.started) p.reset()]);

  /// Starts loading what this layout shows, the first time it is shown.
  void _ensure(List<RecipePager> pagers) {
    for (final p in pagers) {
      if (!p.started) {
        p.started = true;
        scheduleMicrotask(p.loadMore);
      }
    }
  }

  List<Widget> _list(RecipePager p, String empty) =>
      recipeLines(context, p.items, emptyText: empty, loading: p.loading, error: p.error);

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
                RecipeKind.savoury => l.noSavouryYet,
                RecipeKind.sweet => l.noSweetYet,
                _ => l.noRecipesYet,
              },
            ),
          ],
        ),
      );
    }

    return NotebookPages(
      left: PageScroll(
        onNearEnd: _savoury.loadMore,
        children: [
          PageTitle(l.tabRecent),
          SectionHeading(l.kindSavoury),
          ..._list(_savoury, l.noSavouryYet),
        ],
      ),
      right: PageScroll(
        onNearEnd: _sweet.loadMore,
        children: [
          const Gap(3),
          SectionHeading(l.kindSweet),
          ..._list(_sweet, l.noSweetYet),
        ],
      ),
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

  /// Nothing is listed until something is typed.
  bool get _idle => _search.text.trim().isEmpty;

  @override
  void initState() {
    super.initState();
    _recipes.addListener(_changed);
    recipesChanged.addListener(_reload);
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
    if (query.trim().isEmpty) {
      setState(() => _people = []);
      return;
    }
    _recipes.query = query;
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
          if (!_idle) _recipes.reset();
          setState(() {});
        },
      ),
    ];

    final people = [
      if (!_idle && _people.isNotEmpty) ...[
        const Gap(),
        SectionHeading(l.searchPeople),
        for (final p in _people) _PersonRow(person: p),
      ],
    ];

    final recipes = _idle
        ? [if (wide) PencilNote(l.searchStart)]
        : [
            SectionHeading(l.searchRecipes),
            ...recipeLines(
              context,
              _recipes.items,
              emptyText: l.noSearchResults,
              loading: _recipes.loading,
              error: _recipes.error,
            ),
          ];

    if (!wide) {
      return NotebookPages(
        left: const SizedBox(),
        right: const SizedBox(),
        phone: PageScroll(
          onNearEnd: _idle ? null : _recipes.loadMore,
          children: [
            ...search,
            if (_idle) PencilNote(l.searchStart),
            ...people,
            if (!_idle) const Gap(),
            ...recipes,
          ],
        ),
      );
    }

    return NotebookPages(
      left: PageScroll(children: [...search, ...people]),
      right: PageScroll(
        onNearEnd: _idle ? null : _recipes.loadMore,
        children: [const Gap(3), ...recipes],
      ),
    );
  }
}

/// Someone found by the search, written like an entry in an address book:
/// their drawing, name, a dotted leader, how many recipes.
class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.person});

  final PersonResult person;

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
                  trailing: Text(l.recipeCount(p.recipeCount), style: n.small),
                ),
              ),
            ),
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
