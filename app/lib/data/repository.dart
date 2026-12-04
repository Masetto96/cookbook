import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'models.dart';

/// All database access goes through here. Access control lives in the
/// database (RLS), so this class never has to filter for permissions.
class Repository {
  Repository(this._db);

  final SupabaseClient _db;

  static final instance = Repository(Supabase.instance.client);

  String get myId => _db.auth.currentUser!.id;

  List<Map<String, dynamic>> _rows(dynamic data) =>
      (data as List).cast<Map<String, dynamic>>();

  // ---------------------------------------------------------------- profiles

  Future<Profile> profile(String id) async {
    final row = await _db.from('profiles').select().eq('id', id).single();
    return Profile.fromMap(row);
  }

  Future<void> updateMyProfile({
    String? displayName,
    String? bio,
    String? avatarPath,
    String? preferredLocale,
  }) async {
    await _db.from('profiles').update({
      if (displayName != null) 'display_name': displayName,
      if (bio != null) 'bio': bio,
      if (avatarPath != null) 'avatar_path': avatarPath,
      if (preferredLocale != null) 'preferred_locale': preferredLocale,
    }).eq('id', myId);
  }

  // ----------------------------------------------------------------- recipes

  /// Recently published, or a search when [query]/[tag] are given.
  Future<List<RecipeCard>> recipes({String? query, String? tag, int page = 0}) async {
    final data = await _db.rpc('search_recipes', params: {
      'q': (query == null || query.trim().isEmpty) ? null : query.trim(),
      'tag': tag,
      'page_size': 20,
      'page': page,
    });
    return _rows(data).map(RecipeCard.fromMap).toList();
  }

  /// Recipes by one author. For your own profile this includes drafts
  /// (RLS only returns other people's published recipes).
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
    final Future<List<Map<String, dynamic>>> ingredientsF =
        _db.from('recipe_ingredients').select().eq('recipe_id', id).order('position');
    final Future<List<Map<String, dynamic>>> stepsF =
        _db.from('recipe_steps').select().eq('recipe_id', id).order('position');
    final Future<List<Map<String, dynamic>>> forksF = _db
        .from('recipe_cards')
        .select()
        .eq('parent_recipe_id', id)
        .eq('status', 'published')
        .order('published_at', ascending: false);
    final Future<List<Map<String, dynamic>>> favF =
        _db.from('favorites').select('recipe_id').eq('recipe_id', id).eq('user_id', myId);
    final Future<List<Map<String, dynamic>>> cookedF =
        _db.from('cooked_it').select('recipe_id').eq('recipe_id', id).eq('user_id', myId);

    final (cardRow, ingredientRows, stepRows, forkRows, favRows, cookedRows) =
        await (cardF, ingredientsF, stepsF, forksF, favF, cookedF).wait;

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
      cookedByMe: cookedRows.isNotEmpty,
    );
  }

  /// Creates (id == null) or updates a recipe, then replaces its ingredients
  /// and steps in one transaction. Returns the recipe id.
  Future<String> saveRecipe({
    String? id,
    required String title,
    String? description,
    required String language,
    required int servings,
    int? prepMinutes,
    int? cookMinutes,
    required List<String> tags,
    String? coverPhotoPath,
    required bool publish,
    String? forkNote,
    required List<Ingredient> ingredients,
    required List<RecipeStep> steps,
  }) async {
    final fields = {
      'title': title,
      'description': description,
      'language': language,
      'servings': servings,
      'prep_minutes': prepMinutes,
      'cook_minutes': cookMinutes,
      'tags': tags,
      'cover_photo_path': coverPhotoPath,
      'status': publish ? 'published' : 'draft',
      'fork_note': forkNote,
    };

    final String recipeId;
    if (id == null) {
      final row = await _db.from('recipes').insert(fields).select('id').single();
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

  Future<void> deleteRecipe(String id) =>
      _db.from('recipes').delete().eq('id', id);

  /// Copies a visible recipe into a new draft of mine; returns the new id.
  Future<String> forkRecipe(String sourceId) async {
    final id = await _db.rpc('fork_recipe', params: {'source_id': sourceId});
    return id as String;
  }

  // --------------------------------------------------------------- community

  Future<List<Comment>> comments(String recipeId) async {
    final data = await _db
        .from('comments')
        .select('id, author_id, body, created_at, profiles(display_name)')
        .eq('recipe_id', recipeId)
        .order('created_at');
    return _rows(data).map(Comment.fromMap).toList();
  }

  Future<void> addComment(String recipeId, String body) =>
      _db.from('comments').insert({'recipe_id': recipeId, 'body': body});

  Future<void> deleteComment(String id) =>
      _db.from('comments').delete().eq('id', id);

  Future<void> setCooked(String recipeId, bool cooked) async {
    if (cooked) {
      await _db.from('cooked_it').upsert({'recipe_id': recipeId, 'user_id': myId}, ignoreDuplicates: true);
    } else {
      await _db.from('cooked_it').delete().eq('recipe_id', recipeId).eq('user_id', myId);
    }
  }

  // ---------------------------------------------------- favorites/collections

  Future<void> setFavorite(String recipeId, bool favorite) async {
    if (favorite) {
      await _db.from('favorites').upsert({'recipe_id': recipeId, 'user_id': myId}, ignoreDuplicates: true);
    } else {
      await _db.from('favorites').delete().eq('recipe_id', recipeId).eq('user_id', myId);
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

  Future<List<Collection>> collections() async {
    final data = await _db.from('collections').select().order('name');
    return _rows(data).map(Collection.fromMap).toList();
  }

  Future<Collection> createCollection(String name) async {
    final row = await _db.from('collections').insert({'name': name}).select().single();
    return Collection.fromMap(row);
  }

  Future<void> renameCollection(String id, String name) =>
      _db.from('collections').update({'name': name}).eq('id', id);

  Future<void> deleteCollection(String id) =>
      _db.from('collections').delete().eq('id', id);

  Future<void> addToCollection(String collectionId, String recipeId) => _db
      .from('collection_items')
      .upsert({'collection_id': collectionId, 'recipe_id': recipeId}, ignoreDuplicates: true);

  Future<void> removeFromCollection(String collectionId, String recipeId) => _db
      .from('collection_items')
      .delete()
      .eq('collection_id', collectionId)
      .eq('recipe_id', recipeId);

  Future<List<RecipeCard>> collectionRecipes(String collectionId) async {
    final items = await _db
        .from('collection_items')
        .select('recipe_id')
        .eq('collection_id', collectionId)
        .order('added_at', ascending: false);
    final ids = _rows(items).map((r) => r['recipe_id'] as String).toList();
    return _cardsInOrder(ids);
  }

  Future<List<RecipeCard>> _cardsInOrder(List<String> ids) async {
    if (ids.isEmpty) return [];
    final data = await _db.from('recipe_cards').select().inFilter('id', ids);
    final byId = {
      for (final c in _rows(data).map(RecipeCard.fromMap)) c.id: c,
    };
    // A recipe can disappear (author unpublished it); skip those.
    return [for (final id in ids) if (byId[id] != null) byId[id]!];
  }

  // ------------------------------------------------------------------ photos

  /// Uploads into `<my id>/<folder>/...` (the only place I'm allowed to write).
  Future<String> uploadPhoto(Uint8List bytes, {required String folder, required String extension}) async {
    final ext = extension.toLowerCase().replaceAll('.', '');
    final contentType = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    final path = '$myId/$folder/${DateTime.now().millisecondsSinceEpoch}.${ext.isEmpty ? 'jpg' : ext}';
    await _db.storage.from(AppConfig.photosBucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );
    return path;
  }

  final _signedUrls = <String, (String, DateTime)>{};

  /// The bucket is private, so photos are shown through short-lived signed URLs.
  Future<String> photoUrl(String path) async {
    final cached = _signedUrls[path];
    if (cached != null && cached.$2.isAfter(DateTime.now())) return cached.$1;
    final url = await _db.storage.from(AppConfig.photosBucket).createSignedUrl(path, 3600);
    _signedUrls[path] = (url, DateTime.now().add(const Duration(minutes: 55)));
    return url;
  }
}
