import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'profile_screen.dart';
import 'recipe_list.dart';
import 'widgets/dialogs.dart';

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
      appBar: AppBar(title: Text([l.tabRecent, l.tabSaved, l.tabMe][_tab])),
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.restaurant_menu), label: l.tabRecent),
          NavigationDestination(icon: const Icon(Icons.bookmark_border), label: l.tabSaved),
          NavigationDestination(icon: const Icon(Icons.person_outline), label: l.tabMe),
        ],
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
    _page = 0;
    _hasMore = true;
    _recipes = [];
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final query = _search.text;
      final batch = await Repository.instance.recipes(query: query, page: _page);
      if (!mounted || query != _search.text) return; // a newer search started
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

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: SearchBar(
            controller: _search,
            hintText: l.searchHint,
            leading: const Icon(Icons.search),
            onChanged: _onSearchChanged,
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _reload,
            child: _error != null && _recipes.isEmpty
                ? ListView(children: [
                    Padding(padding: const EdgeInsets.all(32), child: Text(l.genericError)),
                  ])
                : (_recipes.isEmpty && _loading)
                    ? const Center(child: CircularProgressIndicator())
                    : RecipeGrid(
                        recipes: _recipes,
                        controller: _scroll,
                        emptyText: _search.text.isEmpty ? l.noRecipesYet : l.noSearchResults,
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
  late Future<(List<RecipeCard>, List<Collection>)> _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    setState(() {
      _data = (Repository.instance.favoriteRecipes(), Repository.instance.collections()).wait;
    });
  }

  Future<void> _newCollection() async {
    final name = await askForText(context, AppLocalizations.of(context).newCollection);
    if (name == null || name.isEmpty) return;
    await Repository.instance.createCollection(name);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(tabs: [Tab(text: l.favorites), Tab(text: l.collections)]),
          Expanded(
            child: FutureBuilder(
              future: _data,
              builder: (context, snap) {
                if (snap.hasError) return Center(child: Text(l.genericError));
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final (favorites, collections) = snap.data!;
                return TabBarView(children: [
                  RecipeGrid(recipes: favorites, emptyText: l.noFavorites, onReturn: _load),
                  ListView(
                    children: [
                      for (final c in collections)
                        ListTile(
                          leading: const Icon(Icons.folder_outlined),
                          title: Text(c.name),
                          onTap: () async {
                            await context.push(
                                '/collection/${c.id}?name=${Uri.encodeQueryComponent(c.name)}');
                            _load();
                          },
                        ),
                      ListTile(
                        leading: const Icon(Icons.add),
                        title: Text(l.newCollection),
                        onTap: _newCollection,
                      ),
                    ],
                  ),
                ]);
              },
            ),
          ),
        ],
      ),
    );
  }
}
