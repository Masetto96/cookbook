import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'profile_screen.dart';
import 'recipe_list.dart';
import 'theme.dart';
import 'widgets/paper.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  // Bumped after creating a recipe so the tabs reload.
  int _generation = 0;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tabs = [
      _RecentTab(key: ValueKey('recent$_generation')),
      _SavedTab(key: ValueKey('saved$_generation')),
      ProfileView(key: ValueKey('me$_generation'), userId: Repository.instance.myId),
    ];

    return Scaffold(
      appBar: AppBar(
        titleSpacing: pageInsets(context).left, // in line with the page column
        // The first tab is the cookbook itself: its name, in handwriting.
        title: _tab == 0
            ? Text(l.appTitle, style: PaperType.appName.copyWith(fontSize: 30))
            : Text([l.tabRecent, l.tabSaved, l.tabMe][_tab]),
      ),
      body: IndexedStack(index: _tab, children: tabs),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final created = await context.push<String>('/new');
          if (created != null && context.mounted) {
            setState(() => _generation++);
            context.push('/recipe/$created');
          }
        },
        icon: const Icon(Icons.add),
        label: Text(l.newRecipe),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Paper.hairline))),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.menu_book_outlined),
              selectedIcon: const Icon(Icons.menu_book),
              label: l.tabRecent,
            ),
            NavigationDestination(
              icon: const Icon(Icons.bookmark_border),
              selectedIcon: const Icon(Icons.bookmark),
              label: l.tabSaved,
            ),
            NavigationDestination(
              icon: const Icon(Icons.person_outline),
              selectedIcon: const Icon(Icons.person),
              label: l.tabMe,
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ Recent

class _RecentTab extends StatefulWidget {
  const _RecentTab({super.key});

  @override
  State<_RecentTab> createState() => _RecentTabState();
}

class _RecentTabState extends State<_RecentTab> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  String? _kind; // null = all; filters recipes only, not people
  List<PersonResult> _people = [];
  List<RecipeCard> _recipes = [];
  int _page = 0;
  bool _loading = false;
  bool _hasMore = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadMore();
    });
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    _people = [];
    await Future.wait([_reloadRecipes(), _loadPeople()]);
  }

  Future<void> _reloadRecipes() async {
    _page = 0;
    _hasMore = true;
    _recipes = [];
    await _loadMore();
  }

  void _onKindChanged(String? kind) {
    setState(() => _kind = kind);
    _loading = false; // let the new search through
    _reloadRecipes();
  }

  /// People only show up while searching; the first page of recipes comes with them.
  Future<void> _loadPeople() async {
    final query = _search.text;
    if (query.trim().isEmpty) return;
    try {
      final people = await Repository.instance.people(query);
      if (!mounted || query != _search.text) return; // a newer search started
      setState(() => _people = people);
    } catch (e) {
      // Recipes still show; a failed people search just shows no people.
      debugPrint('People search failed: $e');
    }
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = _search.text;
      final kind = _kind;
      final batch = await Repository.instance.recipes(query: query, kind: kind, page: _page);
      if (!mounted || query != _search.text || kind != _kind) return; // a newer search started
      setState(() {
        _recipes = [..._recipes, ...batch];
        _page++;
        _hasMore = batch.length == 20;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _loading = false; // let the new search through
      _reload();
    });
  }

  /// People found by the search, written like entries in an address book:
  /// name, a dotted leader, how many recipes; the username underneath.
  List<Widget> _peopleSlivers(AppLocalizations l) {
    if (_search.text.trim().isEmpty || _people.isEmpty) return const [];
    final text = Theme.of(context).textTheme;
    Widget heading(String label, {double top = 20}) => SliverPadding(
          padding: pageInsets(context, top: top, bottom: 2),
          sliver: SliverToBoxAdapter(child: SectionHeading(label)),
        );
    return [
      heading(l.searchPeople),
      SliverPadding(
        padding: pageInsets(context),
        sliver: SliverList.separated(
          itemCount: _people.length,
          separatorBuilder: (_, __) => const Divider(),
          itemBuilder: (context, i) {
            final p = _people[i];
            return PaperTap(
              onTap: () => context.push('/user/${p.id}'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DottedLeaderRow(
                      leading: Text(
                        p.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: PaperType.literata(text.bodyLarge, weight: FontWeight.w600),
                      ),
                      trailing: Text(l.recipeCount(p.recipeCount), style: text.bodySmall),
                    ),
                    Text('@${p.username}', style: text.bodySmall),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      if (_recipes.isNotEmpty) heading(l.searchRecipes, top: 28),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: pageInsets(context, top: 8),
          child: TextField(
            controller: _search,
            onChanged: _onSearchChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: l.searchHint,
              prefixIcon: const Icon(Icons.search, size: 22),
              prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 44),
            ),
          ),
        ),
        Padding(
          padding: pageInsets(context, top: 4, bottom: 4),
          child: Transform.translate(
            // Align the first word with the column's edge.
            offset: const Offset(-8, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: WordChoice<String>(
                options: [
                  ('', l.filterAll),
                  (RecipeKind.savoury, l.filterSavoury),
                  (RecipeKind.sweet, l.filterSweet),
                ],
                selected: _kind ?? '',
                onSelected: (v) => _onKindChanged(v.isEmpty ? null : v),
              ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _reload,
            child: _error != null && _recipes.isEmpty
                ? ListView(padding: pageInsets(context, top: 40), children: [Text(l.genericError)])
                : (_recipes.isEmpty && _loading)
                    ? const Center(child: CircularProgressIndicator())
                    : RecipeList(
                        recipes: _recipes,
                        bottomPadding: 96, // clear the "new recipe" button
                        controller: _scroll,
                        headerSlivers: _peopleSlivers(l),
                        emptyText: (_search.text.isEmpty && _kind == null)
                            ? l.noRecipesYet
                            : l.noSearchResults,
                        onReturn: _reload,
                      ),
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------- Saved

class _SavedTab extends StatefulWidget {
  const _SavedTab({super.key});

  @override
  State<_SavedTab> createState() => _SavedTabState();
}

class _SavedTabState extends State<_SavedTab> {
  late Future<List<RecipeCard>> _favorites;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    setState(() {
      _favorites = Repository.instance.favoriteRecipes();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return FutureBuilder(
      future: _favorites,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text(l.genericError));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        return RecipeList(
          recipes: snap.data!,
          emptyText: l.noFavorites,
          onReturn: _load,
          bottomPadding: 96,
        );
      },
    );
  }
}
