import 'package:flutter/foundation.dart' show debugPrint;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

/// The word the database refused, when [error] is its word filter
/// (`raise ... using message = 'banned_word', detail = <word>`); else null.
String? bannedWordOf(Object error) {
  if (error is PostgrestException && error.message == 'banned_word') {
    final word = error.details?.toString().trim();
    return (word == null || word.isEmpty) ? '' : word;
  }
  return null;
}

/// Which daily limit ('recipes', 'comments', 'reports' or 'feedback') the database says
/// was reached, or null when [error] isn't about a limit.
String? dailyLimitOf(Object error) {
  if (error is PostgrestException && error.message == 'daily_limit') {
    return error.details?.toString().trim();
  }
  return null;
}

/// True when the database says a moderation link's token is unknown, expired
/// (older than 30 days), missing or malformed (a link cut short by a mail
/// client: the database answers bad_token, or 22P02 for a non-uuid).
bool isBadToken(Object error) =>
    error is PostgrestException && (error.message == 'bad_token' || error.code == '22P02');

/// What the moderator sees behind a report email's link.
class ModerationReport {
  const ModerationReport({
    required this.kind,
    required this.excerpt,
    required this.authorName,
    this.reason,
    this.note,
    this.hidden = false,
    this.resolved = false,
  });

  factory ModerationReport.fromJson(Map<String, dynamic> j) => ModerationReport(
        kind: j['kind'] as String? ?? '',
        excerpt: j['excerpt'] as String? ?? '',
        authorName: j['author_name'] as String? ?? '',
        reason: j['reason'] as String?,
        note: j['note'] as String?,
        hidden: j['hidden'] as bool? ?? false,
        resolved: j['resolved'] as bool? ?? false,
      );

  /// 'recipe', 'comment' or 'profile'.
  final String kind;
  final String excerpt;
  final String authorName;

  /// 'offensive', 'spam', 'illegal' or 'other'; null when not given.
  final String? reason;
  final String? note;
  final bool hidden;
  final bool resolved;
}

/// What can be reported.
enum ReportKind { recipe, comment, profile }

/// All database access goes through here. Access control lives in the
/// database (RLS), so this class never has to filter for permissions.
class Repository {
  Repository(this._db);

  final SupabaseClient _db;

  /// The app-wide repository. Replaceable in tests (a fake backend).
  static Repository instance = Repository(Supabase.instance.client);

  String get myId => _db.auth.currentUser!.id;

  // Note: in the Dart client .order() sorts descending unless asked
  // otherwise, so every .order() here names its direction.

  List<Map<String, dynamic>> _rows(dynamic data) =>
      (data as List).cast<Map<String, dynamic>>();

  // ---------------------------------------------------------------- profiles

  Future<Profile> profile(String id) async {
    final row = await _db.from('profiles').select().eq('id', id).single();
    return Profile.fromMap(row);
  }

  /// Changes only the fields that are given. An empty [bio] clears it.
  Future<void> updateMyProfile({
    String? displayName,
    String? bio,
    String? avatarKey,
    String? avatarColor,
    String? preferredLocale,
    List<String>? tasteTags,
    bool? nameChosen,
  }) async {
    await _db.from('profiles').update({
      if (displayName != null) 'display_name': displayName,
      if (bio != null) 'bio': bio.isEmpty ? null : bio,
      if (avatarKey != null) 'avatar_key': avatarKey,
      if (avatarColor != null) 'avatar_color': avatarColor,
      if (preferredLocale != null) 'preferred_locale': preferredLocale,
      if (tasteTags != null) 'taste_tags': tasteTags,
      if (nameChosen != null) 'name_chosen': nameChosen,
    }).eq('id', myId);
  }

  // ----------------------------------------------------------------- recipes

  /// Recently added, or a search (title, description, ingredient) when
  /// [query] is given. [kind] ('savoury'/'sweet') filters; null = both.
  /// [tag] (a key from [RecipeTag.all]) keeps only the recipes that carry it.
  Future<List<RecipeCard>> recipes(
      {String? query, String? kind, String? tag, int page = 0}) async {
    final data = await _db.rpc('search_recipes', params: {
      'q': (query == null || query.trim().isEmpty) ? null : query.trim(),
      'kind': kind,
      if (tag != null) 'tag': tag,
      'page_size': 20,
      'page': page,
    });
    return _rows(data).map(RecipeCard.fromMap).toList();
  }

  /// People whose display name or username contains [query] (max 10),
  /// with their number of recipes.
  Future<List<PersonResult>> people(String query) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    final data = await _db.rpc('search_people', params: {'q': q});
    return _rows(data).map(PersonResult.fromMap).toList();
  }

  /// The latest recipes of the people I follow.
  /// [kind] ('savoury'/'sweet') filters; null = both. [sort] is a
  /// [RecipeSort]; with one, when no one I follow has a recipe, everyone's
  /// come instead. Null is the old behaviour (friends only), and is not sent.
  Future<List<RecipeCard>> followingRecipes({String? kind, int page = 0, String? sort}) async {
    final data = await _db.rpc('following_recipes', params: {
      'kind': kind,
      'page_size': 20,
      'page': page,
      if (sort != null) 'sort': sort,
    });
    return _rows(data).map(RecipeCard.fromMap).toList();
  }

  /// Whether anyone I follow has a recipe.
  Future<bool> friendsHaveRecipes() async {
    final data = await _db.rpc('friends_have_recipes');
    if (data is! bool) throw StateError('friends_have_recipes answered $data');
    return data;
  }

  /// People I don't follow yet whom I might like (at most 10): those with
  /// the most recipes carrying my tags first, then those who share my tastes.
  Future<List<CookSuggestion>> suggestCooks() async {
    final data = await _db.rpc('suggest_cooks');
    return _rows(data).map(CookSuggestion.fromMap).toList();
  }

  /// Everyone in the cookbook but me, by name, with whether I follow them.
  Future<List<PersonResult>> listPeople() async {
    final data = await _db.rpc('list_people');
    return _rows(data).map(PersonResult.fromMap).toList();
  }

  /// Whether I have chosen a password (the server knows; the app cannot see it).
  Future<bool> hasPassword() async {
    final data = await _db.rpc('has_password');
    return data == true;
  }

  /// Whether I follow [userId] (I can only see whom I follow).
  Future<bool> isFollowing(String userId) async {
    final rows = await _db.from('follows').select('followee_id').eq('followee_id', userId);
    return _rows(rows).isNotEmpty;
  }

  Future<void> setFollowing(String userId, bool follow) async {
    if (follow) {
      await _db.from('follows').upsert({'follower_id': myId, 'followee_id': userId}, ignoreDuplicates: true);
    } else {
      await _db.from('follows').delete().eq('followee_id', userId).eq('follower_id', myId);
    }
  }

  /// Recipes by one author, last changed first.
  Future<List<RecipeCard>> recipesBy(String authorId) async {
    final data = await _db
        .from('recipe_cards')
        .select()
        .eq('author_id', authorId)
        .order('updated_at', ascending: false);
    return _rows(data).map(RecipeCard.fromMap).toList();
  }

  Future<RecipeDetail> recipe(String id) async {
    final Future<Map<String, dynamic>> cardF =
        _db.from('recipe_cards').select().eq('id', id).single();
    final Future<List<Map<String, dynamic>>> ingredientsF = _db
        .from('recipe_ingredients')
        .select()
        .eq('recipe_id', id)
        .order('position', ascending: true);
    final Future<List<Map<String, dynamic>>> stepsF = _db
        .from('recipe_steps')
        .select()
        .eq('recipe_id', id)
        .order('position', ascending: true);
    final Future<List<Map<String, dynamic>>> forksF = _db
        .from('recipe_cards')
        .select()
        .eq('parent_recipe_id', id)
        .order('created_at', ascending: false);
    final Future<List<Map<String, dynamic>>> favF = _db
        .from('favorites')
        .select('recipe_id')
        .eq('recipe_id', id)
        .eq('user_id', myId);

    final (cardRow, ingredientRows, stepRows, forkRows, favRows) =
        await (cardF, ingredientsF, stepsF, forksF, favF).wait;

    final card = RecipeCard.fromMap(cardRow);
    RecipeCard? parent;
    if (card.parentRecipeId != null) {
      final p = await _db
          .from('recipe_cards')
          .select()
          .eq('id', card.parentRecipeId!)
          .maybeSingle();
      if (p != null) parent = RecipeCard.fromMap(p);
    }

    return RecipeDetail(
      card: card,
      ingredients: ingredientRows.map(Ingredient.fromMap).toList(),
      steps: stepRows.map(RecipeStep.fromMap).toList(),
      parent: parent,
      forks: forkRows.map(RecipeCard.fromMap).toList(),
      isFavorite: favRows.isNotEmpty,
    );
  }

  /// Creates (id == null) or updates a recipe, then replaces its ingredients
  /// and steps in one transaction. Returns the recipe id. A new recipe made
  /// with "Make it my way" names its original in [parentRecipeId].
  /// [sourceUrl] credits where an imported recipe came from; on variations
  /// the database keeps the original's, whatever is sent. [tags] (keys from
  /// [RecipeTag.all]) are left as they are when null.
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
    final fields = {
      'title': title,
      'description': description,
      'kind': kind,
      'servings': servings,
      'total_minutes': totalMinutes,
      'utensils': utensils,
      if (tags != null) 'tags': tags,
      'icon': icon,
      'icon_color': iconColor,
      'fork_note': forkNote,
      'source_url': sourceUrl,
    };

    final String recipeId;
    if (id == null) {
      final row = await _db
          .from('recipes')
          .insert({...fields, 'parent_recipe_id': parentRecipeId})
          .select('id')
          .single();
      recipeId = row['id'] as String;
    } else {
      await _db.from('recipes').update(fields).eq('id', id);
      recipeId = id;
    }

    await _db.rpc('save_recipe_content', params: {
      'target_id': recipeId,
      'ingredients': ingredients.map((i) => i.toJson()).toList(),
      'steps': steps.map((s) => s.toJson()).toList(),
    });
    return recipeId;
  }

  /// Flags someone else's recipe, comment or profile for a look by the people
  /// who run the cookbook. Reporting the same thing again changes nothing
  /// (and is not an error).
  Future<void> report(ReportKind kind, String targetId, {required String reason, String? note}) async {
    try {
      await _db.from('reports').insert({'kind': kind.name, 'target_id': targetId, 'reason': reason, 'note': note});
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow; // unique_violation: already reported
    }
  }

  /// What the report behind [token] is about. Only reads.
  Future<ModerationReport> moderationReport(String token) async {
    final rows = await _db.rpc('moderation_report', params: {'t': token}) as List;
    if (rows.isEmpty) throw const PostgrestException(message: 'bad_token');
    return ModerationReport.fromJson(Map<String, dynamic>.from(rows.first as Map));
  }

  /// The moderator's decision: [action] is 'hide' (with a [reason]), 'keep'
  /// or 'unhide'.
  Future<void> moderate(String token, String action, {String? reason}) =>
      _db.rpc('moderate', params: {'t': token, 'action': action, 'hide_reason': reason});

  Future<void> deleteRecipe(String id) =>
      _db.from('recipes').delete().eq('id', id);

  // --------------------------------------------------------------- community

  Future<List<Comment>> comments(String recipeId) async {
    final data = await _db
        .from('comments')
        .select(
            'id, author_id, body, created_at, hidden_reason, profiles(display_name, avatar_key, avatar_color)')
        .eq('recipe_id', recipeId)
        .order('created_at', ascending: true);
    return _rows(data).map(Comment.fromMap).toList();
  }

  Future<void> addComment(String recipeId, String body) =>
      _db.from('comments').insert({'recipe_id': recipeId, 'body': body});

  Future<void> deleteComment(String id) =>
      _db.from('comments').delete().eq('id', id);

  /// Sends private feedback about the app (only the developer can read it).
  Future<void> sendFeedback(String body) =>
      _db.from('feedback').insert({'body': body.trim()});

  /// Deletes my account and everything of mine, for good, then signs out.
  /// The session may already be gone with the account; that is not an error.
  Future<void> deleteMyAccount() async {
    await _db.rpc('delete_my_account');
    try {
      await _db.auth.signOut();
    } catch (e) {
      debugPrint('Signing out after deleting the account: $e');
    }
  }

  // --------------------------------------------------------------- favorites

  Future<void> setFavorite(String recipeId, bool favorite) async {
    if (favorite) {
      await _db.from('favorites').upsert(
          {'recipe_id': recipeId, 'user_id': myId},
          ignoreDuplicates: true);
    } else {
      await _db
          .from('favorites')
          .delete()
          .eq('recipe_id', recipeId)
          .eq('user_id', myId);
    }
  }

  Future<List<RecipeCard>> favoriteRecipes() async {
    final favs = await _db
        .from('favorites')
        .select('recipe_id')
        .eq('user_id', myId)
        .order('created_at', ascending: false);
    final ids = _rows(favs).map((r) => r['recipe_id'] as String).toList();
    return _cardsInOrder(ids);
  }

  Future<List<RecipeCard>> _cardsInOrder(List<String> ids) async {
    if (ids.isEmpty) return [];
    final data = await _db.from('recipe_cards').select().inFilter('id', ids);
    final byId = {
      for (final c in _rows(data).map(RecipeCard.fromMap)) c.id: c,
    };
    // A recipe can disappear (its author deleted it); skip those.
    return [
      for (final id in ids)
        if (byId[id] != null) byId[id]!
    ];
  }
}
