import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'recipe_list.dart';
import 'session.dart';
import 'tag_names.dart';
import 'theme.dart';
import 'widgets/cook_avatar.dart';
import 'widgets/dialogs.dart';
import 'widgets/hug_icon.dart';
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

/// The "Friends" tab. On a spread, the people I follow on the left
/// page (each opens their page), and their latest recipes on the right, all
/// of them or only the savoury or sweet ones. On a phone, the first three of
/// them (drawing and name) above that list, then "See all" when there are
/// more. "Find people" is on the title line; following
/// nobody, a note under it also says where to find people. Past three
/// friends, a field under the title finds them by name (all the matches,
/// on a phone too).
class FriendsRecipesScreen extends StatefulWidget {
  const FriendsRecipesScreen({super.key});

  @override
  State<FriendsRecipesScreen> createState() => _FriendsRecipesScreenState();
}

class _FriendsRecipesScreenState extends State<FriendsRecipesScreen> {
  final _recipes = RecipePager(following: true);

  /// The people I follow; empty until known (or when they can't be loaded).
  List<PersonResult> _friends = const [];

  /// Whether I follow anyone; null until known.
  bool? _hasFriends;

  /// What I typed to find a friend by name.
  final _filter = TextEditingController();

  @override
  void initState() {
    super.initState();
    _recipes.addListener(_changed);
    recipesChanged.addListener(_reload);
    followsChanged.addListener(_reload);
    _loadFriends();
    scheduleMicrotask(_recipes.loadMore);
  }

  @override
  void dispose() {
    recipesChanged.removeListener(_reload);
    followsChanged.removeListener(_reload);
    _recipes.dispose();
    _filter.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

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

  void _reload() {
    _loadFriends();
    _recipes.reset();
  }

  Future<void> _refresh() => Future.wait([_loadFriends(), _recipes.reset()]);

  /// The All / Savoury / Sweet switch, then the recipes of that kind.
  List<Widget> get _recipeList {
    final l = AppLocalizations.of(context);
    if (_hasFriends == false) return const [];
    final kind = _recipes.kind;
    return [
      KindChoice(
        kind: kind,
        onChanged: (k) {
          _recipes.kind = k;
          _recipes.reset();
        },
      ),
      const Gap(),
      ...recipeLines(
        context,
        _recipes.items,
        emptyText: switch (kind) {
          RecipeKind.savoury => l.noFriendRecipesSavoury,
          RecipeKind.sweet => l.noFriendRecipesSweet,
          _ => l.noFriendRecipes,
        },
        loading: _recipes.loading || _hasFriends == null,
        error: _recipes.error,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final noFriends = [PencilNote(l.recipesNoFriends), const _FindPeopleButton()];

    if (!NotebookLayout.isWide(context)) {
      return NotebookPages(
        left: const SizedBox(),
        right: const SizedBox(),
        phone: PageScroll(
          onNearEnd: _recipes.loadMore,
          onRefresh: _refresh,
          children: [
            PageTitle(l.tabFriends, trailing: const _FindPeopleLink()),
            ..._filterField(l),
            if (_hasFriends == false)
              ...noFriends
            else if (_hasFriends == null)
              const LoadingLine()
            else
              _friendsBlock(() => [
                    ..._found(l, first: _phoneFriends),
                    // Its second line is the gap before the recipes.
                    if (_canFilter && !_filtering) _SeeAllFriends(count: _friends.length) else const Gap(),
                  ]),
            ..._recipeList,
          ],
        ),
      );
    }

    return NotebookPages(
      left: PageScroll(
        onRefresh: _refresh,
        children: [
          PageTitle(l.tabFriends, trailing: const _FindPeopleLink()),
          ..._filterField(l),
          if (_hasFriends == false)
            ...noFriends
          else if (_hasFriends == null)
            const LoadingLine()
          else
            _friendsBlock(() => _found(l)),
        ],
      ),
      right: PageScroll(
        onNearEnd: _recipes.loadMore,
        // Level with the first friend: under the title (3 lines), and the
        // field to find them (2 more) when there is one.
        children: [Gap(_hasFriends == true && _canFilter ? 5 : 3), ..._recipeList],
      ),
    );
  }
}

/// On a phone, how many of the people I follow Friends lists above their
/// recipes; the rest are behind "See all".
const _phoneFriends = 3;

/// "See all 5 people ›" in pencil, under the first friends on a phone: opens
/// the list of everyone I follow (and everyone else).
class _SeeAllFriends extends StatelessWidget {
  const _SeeAllFriends({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final words = l.friendsSeeAll(count);
    // Two lines tall, to be easy to tap: the words on the first line, in
    // line with the names above (past the 36 px drawing and its 10 px gap).
    return PaperTap(
      onTap: () => context.push('/people'),
      semanticLabel: words,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Rules.pitch * 2),
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 46),
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: OnRules(
              child: ExcludeSemantics(
                child: Text('$words ›', maxLines: 1, overflow: TextOverflow.ellipsis, style: n.small),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Find people ›" in pencil, on the Friends title line: opens the list of
/// everyone in the cookbook, to follow them. Where the line is too short for
/// the words (a small phone, large text), the drawing and "›" alone.
class _FindPeopleLink extends StatelessWidget {
  const _FindPeopleLink();

  // TextButton.icon's own padding either side, and between drawing and words.
  static const double _padding = 12 + 16, _drawing = 22, _between = 8;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final words = '${l.findPeople} ›';
    final painter = TextPainter(
      text: TextSpan(text: words, style: n.small),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final wordsWidth = painter.width;
    painter.dispose();
    return LayoutBuilder(builder: (context, box) {
      final roomy = box.maxWidth >= _padding + _drawing + _between + wordsWidth;
      final link = TextButton.icon(
        onPressed: () => context.push('/people'),
        style: TextButton.styleFrom(
          foregroundColor: n.pencil,
          textStyle: n.small,
          padding: roomy ? null : const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: roomy ? null : const Size(48, 48),
        ),
        icon: HugIcon(hugging: false, size: _drawing, color: n.pencil),
        label: Text(roomy ? words : '›', semanticsLabel: l.findPeople),
      );
      return roomy ? link : Tooltip(message: l.findPeople, excludeFromSemantics: true, child: link);
    });
  }
}

/// Following nobody: the big button under the note, to the list of everyone
/// in the cookbook.
class _FindPeopleButton extends StatelessWidget {
  const _FindPeopleButton();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => context.push('/people'),
        icon: const HugIcon(hugging: false, size: 28),
        label: Text(l.findPeople),
      ),
    );
  }
}

/// Opened from the Friends tab. Cooks I might like (left page): the people I
/// don't follow yet, those who cook the way I say I like first, each with
/// the reason. Then everyone in the cookbook (right page; below on a phone),
/// each with a follow button.
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key});

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  List<PersonResult>? _people;
  Object? _error;

  /// Not reloaded when I follow someone: a suggestion stays where it is,
  /// hugging, instead of jumping away under my finger.
  List<CookSuggestion>? _suggestions;
  Object? _suggestError;

  @override
  void initState() {
    super.initState();
    followsChanged.addListener(_loadPeople);
    recipesChanged.addListener(_load);
    myProfile.addListener(_loadSuggestions); // my tastes may have changed
    _load();
  }

  @override
  void dispose() {
    followsChanged.removeListener(_loadPeople);
    recipesChanged.removeListener(_load);
    myProfile.removeListener(_loadSuggestions);
    super.dispose();
  }

  Future<void> _load() => Future.wait([_loadPeople(), _loadSuggestions()]);

  Future<void> _loadPeople() async {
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

  Future<void> _loadSuggestions() async {
    try {
      final suggestions = await Repository.instance.suggestCooks();
      if (mounted) {
        setState(() {
          _suggestions = suggestions;
          _suggestError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _suggestError = e);
    }
  }

  Widget _followButton(PersonResult p, bool following) => FollowButton(
        following: following,
        name: p.displayName,
        compact: true,
        onChanged: (follow) async {
          try {
            await setFollowing(p.id, follow);
          } catch (e) {
            if (mounted) showError(context, e);
            rethrow;
          }
        },
      );

  /// Why someone is suggested: their recipes with my tags (the two most
  /// common), else the tastes we share, else nothing.
  String? _reason(AppLocalizations l, CookSuggestion s) {
    if (s.matches.isNotEmpty) {
      return l.suggestMatches(
          [for (final (tag, n) in s.matches.take(2)) '$n ${recipeTagName(l, tag).toLowerCase()}'].join(', '));
    }
    if (s.sharedTags.isNotEmpty) {
      return l.suggestShared([for (final t in s.sharedTags) tasteTagName(l, t)].join(', '));
    }
    return null;
  }

  List<Widget> _suggested(AppLocalizations l) {
    final n = context.notebook;
    final suggestions = _suggestions;
    if (suggestions == null) return [_suggestError != null ? PencilNote(l.genericError) : const LoadingLine()];
    if (suggestions.isEmpty) return [PencilNote(l.suggestNobody)];
    // Whether I follow them now, as the list of everyone knows it.
    final following = {
      for (final p in _people ?? const <PersonResult>[])
        if (p.following) p.id
    };
    return [
      for (final s in suggestions)
        Column(
          key: ValueKey('suggest-${s.person.id}'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PersonRow(person: s.person, trailing: _followButton(s.person, following.contains(s.person.id))),
            if (_reason(l, s) case final reason?)
              Padding(
                // Under the name, past the drawing.
                padding: const EdgeInsets.only(left: 46),
                child: Lines(reason, style: n.small, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
          ],
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final people = _people;

    final suggested = [
      PageTitle(l.cooksYouMightLike),
      ValueListenableBuilder(
        valueListenable: myProfile,
        builder: (context, me, _) {
          if (me == null || me.tasteTags.isNotEmpty) return const SizedBox();
          return PaperTap(
            onTap: () => context.push('/me'),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: Rules.lines(2)),
              child: PencilNote('${l.suggestNoTastes} ›'),
            ),
          );
        },
      ),
      ..._suggested(l),
    ];
    final everyone = [
      SectionHeading(l.everyone),
      if (people == null)
        _error != null ? PencilNote(l.genericError) : const LoadingLine()
      else if (people.isEmpty)
        PencilNote(l.friendsNobodyElse)
      else
        for (final p in people) PersonRow(key: ValueKey(p.id), person: p, trailing: _followButton(p, p.following)),
    ];

    return NotebookPages(
      left: PageScroll(onRefresh: _load, children: suggested),
      right: PageScroll(children: [const Gap(3), ...everyone]),
      phone: PageScroll(onRefresh: _load, children: [...suggested, const Gap(), ...everyone]),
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

/// The "Favorites" tab. On a spread, savoury on the left, sweet on the right.
class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  List<RecipeCard>? _favorites;
  Object? _error;
  final _filter = TextEditingController();

  @override
  void initState() {
    super.initState();
    recipesChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    recipesChanged.removeListener(_load);
    _filter.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final favorites = await Repository.instance.favoriteRecipes();
      if (!mounted) return;
      setState(() => _favorites = favorites);
      // A short list has no filter line: nothing may stay hidden behind it.
      if (favorites.length < kFilterFrom) _filter.clear();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final all = _favorites ?? const <RecipeCard>[];
    final loading = _favorites == null && _error == null;
    final shown = filterRecipes(all, _filter.text);
    final nothingFound = all.isNotEmpty && shown.isEmpty;
    final filtering = all.length >= kFilterFrom;
    final title = [
      PageTitle(l.tabSaved),
      if (filtering)
        ListFilter(key: const ValueKey('list-filter'), controller: _filter, onChanged: (_) => setState(() {})),
    ];

    List<Widget> list(Iterable<RecipeCard> recipes, String empty) =>
        recipeLines(context, recipes.toList(), emptyText: empty, loading: loading, error: _error, onReturn: _load);

    if (!NotebookLayout.isWide(context)) {
      return NotebookPages(
        left: const SizedBox(),
        right: const SizedBox(),
        phone: PageScroll(
          onRefresh: _load,
          children: [...title, ...list(shown, nothingFound ? l.noFilterResults : l.noFavorites)],
        ),
      );
    }

    final savoury = shown.where((r) => r.kind != RecipeKind.sweet);
    final sweet = shown.where((r) => r.kind == RecipeKind.sweet);
    return NotebookPages(
      left: PageScroll(children: [
        ...title,
        if (all.isEmpty && !loading)
          PencilNote(l.noFavorites)
        else if (nothingFound)
          PencilNote(l.noFilterResults)
        else ...[
          SectionHeading(l.kindSavoury),
          ...list(savoury, '–'),
        ],
      ]),
      right: PageScroll(children: [
        // Level with the left page, whose filter takes two more lines.
        Gap(filtering ? 5 : 3),
        if ((all.isNotEmpty || loading) && !nothingFound) ...[
          SectionHeading(l.kindSweet),
          ...list(sweet, '–'),
        ],
      ]),
    );
  }
}
