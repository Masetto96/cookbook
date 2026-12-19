import 'dart:async';

import 'package:cookbook/data/models.dart';
import 'package:cookbook/data/repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A family cookbook in memory: the backend for widget tests and for the
/// screenshot preview. Nothing touches the network.
class FakeRepository extends Repository {
  FakeRepository() : super(SupabaseClient('http://localhost:1', 'fake-key', authOptions: const AuthClientOptions(autoRefreshToken: false)));

  final feedback = <String>[];
  final favorites = <String>{'r1', 'r3', 'r12'};
  final follows = <String>{'u2', 'u3'};

  static const me = Profile(
    id: 'u1',
    username: 'stefano',
    displayName: 'Stefano',
    bio: 'Risotto on Sundays, pizza on Fridays. From Bergamo.',
    avatarKey: 'lemon',
    avatarColor: 'saffron',
    preferredLocale: 'en',
  );

  static const cooks = [
    me,
    Profile(id: 'u2', username: 'giulia', displayName: 'Giulia Rossi', avatarKey: 'moka', avatarColor: 'plum'),
    Profile(id: 'u3', username: 'nonnalia', displayName: 'Nonna Lia', avatarKey: 'garlic', avatarColor: 'olive'),
    Profile(
        id: 'u4',
        username: 'marco',
        displayName: 'Marco Bianchi',
        avatarKey: 'whisk',
        avatarColor: 'basil',
        tasteTags: ['baking']),
    Profile(
        id: 'u5',
        username: 'anna',
        displayName: 'Anna',
        avatarKey: 'spoon',
        avatarColor: 'tomato',
        tasteTags: ['sweet_tooth']),
  ];

  /// A card outside the cookbook, for tests that need more recipes.
  static RecipeCard extraCard(String id, String title, String authorId, String kind, {String? description}) =>
      _card(id, title, authorId, kind, description: description);

  static RecipeCard _card(
    String id,
    String title,
    String authorId,
    String kind, {
    String? icon,
    String? iconColor,
    int servings = 4,
    int? totalMinutes,
    List<String> utensils = const [],
    List<String> tags = const [],
    String? description,
    String? parent,
    String? forkNote,
    int cookedCount = 0,
    String? sourceUrl,
  }) {
    final a = cooks.firstWhere((p) => p.id == authorId);
    return RecipeCard(
      id: id,
      authorId: a.id,
      authorUsername: a.username,
      authorDisplayName: a.displayName,
      authorAvatarKey: a.avatarKey,
      authorAvatarColor: a.avatarColor,
      title: title,
      kind: kind,
      servings: servings,
      totalMinutes: totalMinutes,
      icon: icon,
      iconColor: iconColor,
      utensils: utensils,
      tags: tags,
      description: description,
      parentRecipeId: parent,
      forkNote: forkNote,
      sourceUrl: sourceUrl,
      createdAt: DateTime(2026, 12, 4),
      cookedCount: cookedCount,
      commentCount: 0,
      forkCount: 0,
    );
  }

  static const _s = RecipeKind.savoury, _d = RecipeKind.sweet;

  static final cards = [
    _card('r1', 'Tiramisù della zia Carla', 'u2', _d,
        icon: 'cake',
        servings: 6,
        utensils: ['mixer', 'whisk', 'baking_tin'],
        description: 'Every Sunday at my aunt\'s. Make it the day before: it is better cold.',
        parent: 'r13',
        cookedCount: 3),
    _card('r2', 'Pasta e ceci della nonna', 'u3', _s,
        icon: 'soup',
        totalMinutes: 90,
        utensils: ['pot', 'stove', 'blender'],
        tags: ['vegetarian'],
        description: 'Thick, with a ladle of the chickpea water.'),
    _card('r3', 'Pizza del venerdì', 'u4', _s, icon: 'pizza', iconColor: 'tomato', utensils: ['oven', 'scale']),
    _card('r4', 'Biscotti al limone', 'u5', _d, icon: 'biscuits', servings: 20, utensils: ['oven', 'whisk']),
    _card('r5', 'Ragù del giovedì', 'u1', _s, servings: 6, utensils: ['pot', 'stove']),
    _card('r6', 'Crostata di albicocche', 'u3', _d,
        icon: 'tart',
        utensils: ['oven', 'rolling_pin'],
        sourceUrl: 'https://www.giallozafferano.it/ricetta/crostata'),
    _card('r7', 'Branzino al forno', 'u2', _s, icon: 'fish', servings: 2, utensils: ['oven', 'baking_tin'], tags: ['fish']),
    _card('r8', 'Insalata di farro e pomodorini', 'u5', _s, icon: 'salad'),
    _card('r9', 'Pane di casa', 'u4', _s, icon: 'bread', servings: 8, utensils: ['oven', 'scale', 'mixer'], tags: ['vegetarian', 'baking']),
    _card('r10', 'Polpette al sugo', 'u3', _s, icon: 'meat', utensils: ['pan']),
    _card('r11', 'Giardiniera', 'u2', _s, icon: 'jar', servings: 10, utensils: ['pot']),
    _card('r12', 'Torta di mele', 'u1', _d,
        iconColor: 'saffron',
        servings: 8, utensils: ['oven', 'baking_tin', 'whisk'], sourceUrl: 'https://blog.example.com/torta'),
    _card('r13', 'Tiramisù classico', 'u4', _d, icon: 'cake', servings: 6),
    _card('r14', 'Frittata di zucchine', 'u1', _s, icon: 'pasta', servings: 2),
  ];

  static const _ingredients = {
    'r1': [
      '6 tuorli',
      '150 g zucchero',
      '500 g mascarpone',
      '300 g savoiardi',
      '1 tazza grande di caffè della moka, freddo',
      'cacao amaro q.b.',
    ],
    'r2': ['200 g ceci secchi', '250 g ditalini', '1 rametto di rosmarino', "2 spicchi d'aglio", 'olio, sale q.b.'],
  };

  static const _steps = {
    'r1': [
      'Beat the yolks with the sugar until pale and fluffy, about five minutes.',
      'Fold in the mascarpone a spoonful at a time, slowly, so the cream stays light.',
      'Dip the savoiardi quickly in the coffee and lay them in the tin. Cover with cream, then another layer.',
      'Leave it in the fridge overnight. Dust with cocoa just before serving.',
    ],
    'r2': [
      'Soak the chickpeas overnight.',
      'Simmer them with the rosemary until soft. Keep a ladle of the water.',
      'Fry the garlic in oil, add half the chickpeas and crush them.',
      'Cook the pasta in the chickpea water.',
    ],
  };

  @override
  String get myId => me.id;

  /// My tastes (the rest of my page is [me]).
  List<String> myTastes = const [];

  /// When set, my profile arrives only once this completes (it is loading).
  Completer<void>? holdMyProfile;

  /// When true, my profile can't be loaded.
  bool failMyProfile = false;

  /// My name, if not [me]'s.
  String? myDisplayName;

  @override
  Future<Profile> profile(String id) async {
    final p = cooks.firstWhere((p) => p.id == id);
    if (id != myId) return p;
    await holdMyProfile?.future;
    if (failMyProfile) throw Exception('offline');
    return Profile(
      id: p.id,
      username: p.username,
      displayName: myDisplayName ?? p.displayName,
      bio: p.bio,
      avatarKey: p.avatarKey,
      avatarColor: p.avatarColor,
      preferredLocale: p.preferredLocale,
      tasteTags: myTastes,
    );
  }

  @override
  Future<void> updateMyProfile({
    String? displayName,
    String? bio,
    String? avatarKey,
    String? avatarColor,
    String? preferredLocale,
    List<String>? tasteTags,
    bool? nameChosen,
  }) async {
    if (updateError != null) throw updateError!;
    if (displayName != null) nameUpdates.add((displayName, nameChosen));
    if (tasteTags != null) myTastes = tasteTags;
    if (avatarKey != null || avatarColor != null) savedAvatar = (avatarKey, avatarColor);
  }

  /// Each name saved with [updateMyProfile], with the nameChosen sent along.
  final nameUpdates = <(String, bool?)>[];

  /// When set, [updateMyProfile] throws it.
  Object? updateError;

  /// The drawing and ink last saved on my page, if any.
  (String?, String?)? savedAvatar;

  /// The tag each call to [recipes] asked for, in order.
  final askedTags = <String?>[];

  @override
  Future<List<RecipeCard>> recipes({String? query, String? kind, String? tag, int page = 0}) async {
    askedTags.add(tag);
    if (page > 0) return [];
    final q = query?.trim().toLowerCase() ?? '';
    return [
      for (final c in cards)
        if ((kind == null || c.kind == kind) &&
            (tag == null || c.tags.contains(tag)) &&
            (q.isEmpty || c.title.toLowerCase().contains(q)))
          c
    ];
  }

  /// As the database does: the people I don't follow who have recipes, the
  /// most recipes with my tags first, then the most shared tastes.
  @override
  Future<List<CookSuggestion>> suggestCooks() async {
    final all = [
      for (final p in await listPeople())
        if (!p.following && p.recipeCount > 0)
          CookSuggestion(
            person: p,
            matches: [
              for (final t in myTastes)
                if (cards.any((c) => c.authorId == p.id && c.tags.contains(t)))
                  (t, cards.where((c) => c.authorId == p.id && c.tags.contains(t)).length),
            ]..sort((a, b) => b.$2.compareTo(a.$2)),
            sharedTags: [
              for (final t in cooks.firstWhere((c) => c.id == p.id).tasteTags)
                if (myTastes.contains(t)) t,
            ],
          ),
    ];
    int total(CookSuggestion s) => s.matches.fold(0, (n, m) => n + m.$2);
    all.sort((a, b) {
      final byRecipes = total(b).compareTo(total(a));
      return byRecipes != 0 ? byRecipes : b.sharedTags.length.compareTo(a.sharedTags.length);
    });
    return all.take(10).toList();
  }

  @override
  Future<List<PersonResult>> people(String query) async {
    final q = query.trim().toLowerCase();
    return [
      for (final p in cooks)
        if (p.displayName.toLowerCase().contains(q) || p.username.contains(q))
          PersonResult(
            id: p.id,
            username: p.username,
            displayName: p.displayName,
            avatarKey: p.avatarKey,
            avatarColor: p.avatarColor,
            recipeCount: cards.where((c) => c.authorId == p.id).length,
          ),
    ];
  }

  @override
  Future<List<RecipeCard>> recipesBy(String authorId) async =>
      [for (final c in cards) if (c.authorId == authorId) c];

  @override
  Future<RecipeDetail> recipe(String id) async {
    final card = _find(id);
    final content = _savedContent[id];
    return RecipeDetail(
      card: card,
      ingredients: content?.ingredients ?? [for (final l in _ingredients[id] ?? _ingredients['r2']!) Ingredient(l)],
      steps: content?.steps ?? [for (final s in _steps[id] ?? _steps['r2']!) RecipeStep(s)],
      parent: card.parentRecipeId == null ? null : _find(card.parentRecipeId!),
      forks: [
        for (final c in cards)
          if (c.parentRecipeId == id) c
      ],
      isFavorite: favorites.contains(id),
    );
  }

  @override
  Future<List<Comment>> comments(String recipeId) async => recipeId != 'r1'
      ? []
      : [
          Comment(
            id: 'c1',
            authorId: 'u3',
            authorDisplayName: 'Nonna Lia',
            authorAvatarKey: 'garlic',
            authorAvatarColor: 'olive',
            body: 'Brava! I add a drop of Marsala to the coffee.',
            createdAt: DateTime(2026, 12, 1),
          ),
          Comment(
            id: 'c2',
            authorId: 'u1',
            authorDisplayName: 'Stefano',
            authorAvatarKey: 'lemon',
            authorAvatarColor: 'saffron',
            body: 'Made it for Christmas, gone in ten minutes.',
            createdAt: DateTime(2026, 12, 3),
          ),
        ];

  @override
  Future<String> saveRecipe({
    String? id,
    required String title,
    String? description,
    required String kind,
    required int servings,
    int? totalMinutes,
    String? icon,
    String? iconColor,
    String? parentRecipeId,
    String? forkNote,
    required List<Ingredient> ingredients,
    required List<RecipeStep> steps,
    List<String> utensils = const [],
    List<String>? tags,
    String? sourceUrl,
  }) async {
    final savedId = id ?? 'new${saved.length + 1}';
    saved.add(_card(savedId, title, me.id, kind,
        icon: icon,
        iconColor: iconColor,
        servings: servings,
        totalMinutes: totalMinutes,
        utensils: utensils,
        tags: tags ?? (id == null ? const [] : _find(id).tags),
        description: description,
        parent: id == null ? parentRecipeId : _find(id).parentRecipeId,
        forkNote: forkNote,
        sourceUrl: sourceUrl));
    _savedContent[savedId] = (ingredients: ingredients, steps: steps);
    _rewritten.remove(savedId);
    return savedId;
  }

  /// What [saveRecipe] was given, newest last (an edit adds the new state).
  final saved = <RecipeCard>[];
  final _savedContent = <String, ({List<Ingredient> ingredients, List<RecipeStep> steps})>{};

  /// Gives a recipe other texts (description, ingredients, steps), leaving
  /// the rest of it (title, cook, tags) as it is.
  void rewriteTexts(String id,
      {String? description, required List<String> ingredients, required List<String> steps}) {
    _rewritten[id] = _find(id).withTexts(description: description, forkNote: _find(id).forkNote);
    _savedContent[id] = (
      ingredients: [for (final l in ingredients) Ingredient(l)],
      steps: [for (final s in steps) RecipeStep(s)],
    );
  }

  final _rewritten = <String, RecipeCard>{};

  RecipeCard _find(String id) => _rewritten[id] ?? [...saved.reversed, ...cards].firstWhere((c) => c.id == id);

  @override
  Future<void> report(ReportKind kind, String targetId, {required String reason, String? note}) async =>
      reports.add((kind: kind, targetId: targetId, reason: reason, note: note));

  /// What [moderationReport] answers; set [moderationError] to make it throw.
  ModerationReport moderationAnswer = const ModerationReport(kind: 'recipe', excerpt: 'Soup', authorName: 'Ann');
  Object? moderationError;
  final moderationReads = <String>[];

  /// What [moderate] was given, in order.
  final moderations = <({String token, String action, String? reason})>[];

  @override
  Future<ModerationReport> moderationReport(String token) async {
    moderationReads.add(token);
    if (moderationError != null) throw moderationError!;
    return moderationAnswer;
  }

  @override
  Future<void> moderate(String token, String action, {String? reason}) async {
    moderations.add((token: token, action: action, reason: reason));
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }

  /// What [report] was given, in order.
  final reports = <({ReportKind kind, String targetId, String reason, String? note})>[];

  @override
  Future<void> deleteRecipe(String id) async {}

  @override
  Future<void> addComment(String recipeId, String body) async {}

  @override
  Future<void> deleteComment(String id) async {}

  @override
  Future<void> sendFeedback(String body) async => feedback.add(body.trim());

  /// How many times my account was deleted, and what to do then (a test signs
  /// out here, as the real repository does).
  int accountsDeleted = 0;
  void Function()? onAccountDeleted;

  @override
  Future<void> deleteMyAccount() async {
    accountsDeleted++;
    onAccountDeleted?.call();
  }

  @override
  Future<void> setFavorite(String recipeId, bool favorite) async =>
      favorite ? favorites.add(recipeId) : favorites.remove(recipeId);

  @override
  Future<List<RecipeCard>> favoriteRecipes() async => [for (final c in cards) if (favorites.contains(c.id)) c];

  /// What [followingRecipes] was asked for as `sort`, call by call.
  final askedSorts = <String?>[];

  @override
  Future<List<RecipeCard>> followingRecipes({String? kind, int page = 0, String? sort}) async {
    askedSorts.add(sort);
    if (sort == null) {
      return [
        for (final c in await recipes(kind: kind, page: page))
          if (follows.contains(c.authorId)) c
      ];
    }
    final friends = _friendsHaveRecipes;
    final found = [
      for (final c in cards)
        if ((kind == null || c.kind == kind) && (friends ? follows.contains(c.authorId) : c.authorId != myId)) c
    ];
    if (sort == RecipeSort.forYou) {
      int score(RecipeCard c) => c.tags.where(myTastes.contains).length;
      // List.sort is not stable: rank by score, then by place in the list.
      final place = {for (final (i, c) in found.indexed) c.id: i};
      found.sort((a, b) {
        final byScore = score(b).compareTo(score(a));
        return byScore != 0 ? byScore : place[a.id]!.compareTo(place[b.id]!);
      });
    }
    // 20 a page, like the database.
    return found.skip(page * 20).take(20).toList();
  }

  bool get _friendsHaveRecipes => cards.any((c) => follows.contains(c.authorId));

  @override
  Future<bool> friendsHaveRecipes() async => _friendsHaveRecipes;

  @override
  Future<List<PersonResult>> listPeople() async => [
        for (final p in cooks)
          if (p.id != myId)
            PersonResult(
              id: p.id,
              username: p.username,
              displayName: p.displayName,
              avatarKey: p.avatarKey,
              avatarColor: p.avatarColor,
              recipeCount: cards.where((c) => c.authorId == p.id).length,
              following: follows.contains(p.id),
            ),
      ];

  @override
  Future<bool> isFollowing(String userId) async => follows.contains(userId);

  @override
  Future<bool> hasPassword() async => false;

  @override
  Future<void> setFollowing(String userId, bool follow) async =>
      follow ? follows.add(userId) : follows.remove(userId);
}
