import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'cook_suggestions.dart';
import 'recipe_list.dart';
import 'session.dart';
import 'tag_names.dart';
import 'theme.dart';
import 'widgets/cook_avatar.dart';
import 'widgets/paper.dart';
import 'widgets/skeleton.dart';
import 'widgets/tag_words.dart';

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

/// The "My recipes" tab: everything I've written. A line at the top opens my
/// own page (my drawing, a few words, the language, signing out). On a
/// spread, savoury on the left page and sweet on the right; on a phone one
/// list with the All / Savoury / Sweet switch.
class MyRecipesScreen extends StatefulWidget {
  const MyRecipesScreen({super.key});

  @override
  State<MyRecipesScreen> createState() => _MyRecipesScreenState();
}

class _MyRecipesScreenState extends State<MyRecipesScreen> {
  List<RecipeCard>? _recipes;
  Object? _error;

  /// The phone's All / Savoury / Sweet switch (null = all).
  String? _kind;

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
      final repo = Repository.instance;
      final recipes = await repo.recipesBy(repo.myId);
      if (mounted) {
        setState(() {
          _recipes = recipes;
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
    final all = _recipes ?? const <RecipeCard>[];
    final loading = _recipes == null && _error == null;
    final none = all.isEmpty && !loading && _error == null;

    List<Widget> list(Iterable<RecipeCard> recipes, String empty, {bool showKind = false}) => recipeLines(
          context,
          recipes.toList(),
          emptyText: empty,
          loading: loading,
          error: _error,
          showAuthor: false,
          // Under a "Savoury" / "Sweet" heading, or the switch picks one kind.
          showKind: showKind,
          onReturn: _load,
        );

    final top = [
      // While my profile loads, a faint skeleton of my drawing and name.
      ListenableBuilder(
        listenable: Listenable.merge([myProfile, myProfileFailed]),
        builder: (context, _) {
          final me = myProfile.value;
          final loading = myProfileLoading;
          final ink = context.notebook.pageTitle.color ?? context.notebook.ink;
          return PageTitle(
            myRecipesTitle(me, l.tabMine),
            skeleton: loading,
            leading: loading
                ? SkeletonDot(size: 40, color: ink)
                : me == null
                    ? null
                    : CookAvatar(avatarKey: me.avatarKey, colorKey: me.avatarColor, size: 40),
          );
        },
      ),
      const _MyPageLine(),
      const Gap(),
    ];

    if (!NotebookLayout.isWide(context)) {
      final shown = _kind == null ? all : all.where((r) => (r.kind == RecipeKind.sweet) == (_kind == RecipeKind.sweet));
      return NotebookPages(
        left: const SizedBox(),
        right: const SizedBox(),
        phone: PageScroll(
          onRefresh: _load,
          children: [
            ...top,
            if (none)
              PencilNote(l.noOwnRecipes)
            else ...[
              KindChoice(kind: _kind, onChanged: (k) => setState(() => _kind = k)),
              const Gap(),
              // "All" mixes both kinds, so each recipe still says which.
              ...list(shown, l.noRecipes, showKind: _kind == null),
            ],
          ],
        ),
      );
    }

    final savoury = all.where((r) => r.kind != RecipeKind.sweet);
    final sweet = all.where((r) => r.kind == RecipeKind.sweet);
    return NotebookPages(
      left: PageScroll(onRefresh: _load, children: [
        ...top,
        if (none)
          PencilNote(l.noOwnRecipes)
        else ...[
          SectionHeading(l.kindSavoury),
          ...list(savoury, '–'),
        ],
      ]),
      right: PageScroll(children: [
        // Level with the savoury heading: title (3 lines), my line (2), gap (1).
        const Gap(6),
        if (!none) ...[
          SectionHeading(l.kindSweet),
          ...list(sweet, '–'),
        ],
      ]),
    );
  }
}

/// A cog, then "Your page and settings": opens my own page. The page
/// heading above already gives my drawing and name. Two lines tall, so it
/// is big enough to tap and the pages stay level.
class _MyPageLine extends StatelessWidget {
  const _MyPageLine();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Rules.pitch * 2),
      child: ValueListenableBuilder(
        valueListenable: myProfile,
        builder: (context, me, _) {
          if (me == null) return const SizedBox(height: Rules.pitch * 2);
          return PaperTap(
            onTap: () => context.push('/me'),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The cog, in ink, and the words stand on the second rule.
                Padding(
                  padding: const EdgeInsets.only(top: Rules.pitch + Rules.rule - 21),
                  child: Icon(Icons.settings_outlined, size: 22, color: n.ink),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: Rules.pitch),
                    child: OnRules(
                      child: Text(
                        '${l.myPage} ›',
                        semanticsLabel: l.myPage,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: n.small,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The "Friends" tab: the people I follow (each opens their page), and
/// "Cooks you might like" with "Everyone ›" after them. On a spread, my
/// friends on the left page and the suggestions on the right; on a phone,
/// the first three friends (drawing and name), "See all" when there are
/// more, then the suggestions. Following nobody, a note says so. Past three
/// friends, a field under the title finds them by name (all the matches,
/// on a phone too).
class FriendsRecipesScreen extends StatefulWidget {
  const FriendsRecipesScreen({super.key});

  @override
  State<FriendsRecipesScreen> createState() => _FriendsRecipesScreenState();
}

class _FriendsRecipesScreenState extends State<FriendsRecipesScreen> {
  /// The people I follow; empty until known (or when they can't be loaded).
  List<PersonResult> _friends = const [];

  /// Whether I follow anyone; null until known.
  bool? _hasFriends;

  /// What I typed to find a friend by name.
  final _filter = TextEditingController();

  /// To reload the suggestions along with the friends.
  final _suggestions = GlobalKey<CookSuggestionsState>();

  @override
  void initState() {
    super.initState();
    followsChanged.addListener(_loadFriends);
    _loadFriends();
  }

  @override
  void dispose() {
    followsChanged.removeListener(_loadFriends);
    _filter.dispose();
    super.dispose();
  }

  /// Past three friends: the field to find them by name.
  bool get _canFilter => _friends.length > _phoneFriends;

  /// Whether I'm looking for someone (spaces alone are not a search).
  bool get _filtering => _canFilter && _filter.text.trim().isNotEmpty;

  /// The field under the title, when there are friends enough to search.
  List<Widget> _filterField(AppLocalizations l) => [
        if (_hasFriends == true && _canFilter)
          // Only the friends under it follow what I type (see [_friendsBlock]).
          ListFilter(key: const ValueKey('friends-filter'), controller: _filter, hint: l.friendsFilterHint),
      ];

  /// [children] redrawn as I type, and nothing else on the page.
  Widget _friendsBlock(List<Widget> Function() children) => ValueListenableBuilder(
        valueListenable: _filter,
        builder: (context, _, __) =>
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children()),
      );

  /// The friends I'm looking for, or a note that nobody matches.
  List<Widget> _found(AppLocalizations l, {int? first}) {
    if (!_filtering) {
      return [
        for (final p in first == null ? _friends : _friends.take(first))
          PersonRow(key: ValueKey('friend-${p.id}'), person: p),
      ];
    }
    final found = filterPeople(_friends, _filter.text);
    if (found.isEmpty) return [PencilNote(l.friendsNoMatch(_filter.text.trim()))];
    return [for (final p in found) PersonRow(key: ValueKey('friend-${p.id}'), person: p)];
  }

  Future<void> _loadFriends() async {
    try {
      final people = await Repository.instance.listPeople();
      final friends = people.where((p) => p.following).toList();
      if (mounted) {
        setState(() {
          _friends = friends;
          _hasFriends = friends.isNotEmpty;
          // No field: nobody may stay hidden behind what I typed.
          if (!_canFilter) _filter.clear();
        });
      }
    } catch (e) {
      // The list shows its own error; assume friends so it is shown.
      if (mounted) setState(() => _hasFriends = true);
    }
  }

  /// Pull to refresh: the friends and the suggestions.
  Future<void> _refresh() => Future.wait([_loadFriends(), _suggestions.currentState?.reload() ?? Future.value()]);

  /// Nobody followed yet: where the friends would be.
  Widget _nobodyYet(AppLocalizations l) => PencilNote(l.friendsNobodyYet);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);

    if (!NotebookLayout.isWide(context)) {
      return NotebookPages(
        left: const SizedBox(),
        right: const SizedBox(),
        phone: PageScroll(
          onRefresh: _refresh,
          children: [
            PageTitle(l.tabFriends),
            ..._filterField(l),
            if (_hasFriends == false)
              _nobodyYet(l)
            else if (_hasFriends == null)
              const LoadingLine()
            else
              _friendsBlock(() => [
                    ..._found(l, first: _phoneFriends),
                    // Its second line is the gap before the suggestions.
                    if (_canFilter && !_filtering)
                      PeopleLink(words: l.friendsSeeAll(_friends.length))
                    else
                      const Gap(),
                  ]),
            CookSuggestions(key: _suggestions),
          ],
        ),
      );
    }

    return NotebookPages(
      left: PageScroll(
        onRefresh: _refresh,
        children: [
          PageTitle(l.tabFriends),
          ..._filterField(l),
          if (_hasFriends == false)
            _nobodyYet(l)
          else if (_hasFriends == null)
            const LoadingLine()
          else
            _friendsBlock(() => _found(l)),
        ],
      ),
      // Its title level with Friends'.
      right: PageScroll(onRefresh: _refresh, children: [CookSuggestions(key: _suggestions)]),
    );
  }
}

/// On a phone, how many of the people I follow Friends lists; the rest are
/// behind "See all".
const _phoneFriends = 3;

/// Opened from "Everyone ›" on the Friends tab: everyone in the cookbook,
/// alphabetical, each with a follow button.
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key});

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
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
    final everyone = [
      PageTitle(l.everyone),
      if (people == null)
        _error != null ? PencilNote(l.genericError) : const LoadingLine()
      else if (people.isEmpty)
        PencilNote(l.friendsNobodyElse)
      else
        for (final p in people)
          PersonRow(key: ValueKey(p.id), person: p, trailing: PersonFollowButton(person: p, following: p.following)),
    ];
    return NotebookPages(
      left: PageScroll(onRefresh: _load, children: everyone),
      right: const SizedBox(),
      phone: PageScroll(onRefresh: _load, children: everyone),
    );
  }
}

/// The "Search" tab: people and recipes (by title, description or ingredient;
/// recipes also by kind and by tag).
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
      // One tag at a time; tapping the chosen one shows everything again.
      WordToggles(
        options: [for (final t in RecipeTag.all) (t, recipeTagName(l, t))],
        selected: {if (_recipes.tag case final t?) t},
        onToggle: (t) {
          _recipes.tag = _recipes.tag == t ? null : t;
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
        emptyText: _idle && _recipes.tag == null ? l.noRecipesYet : l.noSearchResults,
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
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Rules.pitch * 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: CookAvatar(avatarKey: p.avatarKey, colorKey: p.avatarColor, size: 36),
            ),
            const SizedBox(width: 10),
            // The name on the second line; with larger text, on as many whole
            // lines as it needs.
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: Rules.pitch),
                child: OnRules(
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
            ),
            if (trailing != null)
              Padding(padding: const EdgeInsets.only(left: 8, top: 10), child: trailing),
          ],
        ),
      ),
    );
  }
}
