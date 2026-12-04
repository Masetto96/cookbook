// Plain data classes mapped from Supabase rows.

DateTime? _date(dynamic v) => v == null ? null : DateTime.parse(v as String);
int? _int(dynamic v) => v == null ? null : (v as num).toInt();

class Profile {
  final String id;
  final String username;
  final String displayName;
  final String? bio;
  final String? avatarPath;
  final String preferredLocale;

  const Profile({
    required this.id,
    required this.username,
    required this.displayName,
    this.bio,
    this.avatarPath,
    this.preferredLocale = 'it',
  });

  factory Profile.fromMap(Map<String, dynamic> m) => Profile(
        id: m['id'] as String,
        username: m['username'] as String,
        displayName: m['display_name'] as String,
        bio: m['bio'] as String?,
        avatarPath: m['avatar_path'] as String?,
        preferredLocale: (m['preferred_locale'] as String?) ?? 'it',
      );
}

/// Values of recipes.kind.
abstract final class RecipeKind {
  static const savoury = 'savoury';
  static const sweet = 'sweet';
}

/// A row of the `recipe_cards` view: recipe header + author + counts.
class RecipeCard {
  final String id;
  final String authorId;
  final String authorUsername;
  final String authorDisplayName;
  final String? authorAvatarPath;
  final String? parentRecipeId;
  final String? forkNote;
  final String title;
  final String? description;

  /// 'savoury' or 'sweet' (see [RecipeKind]).
  final String kind;
  final int servings;
  final String? coverPhotoPath;
  final bool isPublished;
  final DateTime? publishedAt;
  final int cookedCount;
  final int commentCount;
  final int forkCount;

  const RecipeCard({
    required this.id,
    required this.authorId,
    required this.authorUsername,
    required this.authorDisplayName,
    this.authorAvatarPath,
    this.parentRecipeId,
    this.forkNote,
    required this.title,
    this.description,
    required this.kind,
    required this.servings,
    this.coverPhotoPath,
    required this.isPublished,
    this.publishedAt,
    required this.cookedCount,
    required this.commentCount,
    required this.forkCount,
  });

  factory RecipeCard.fromMap(Map<String, dynamic> m) => RecipeCard(
        id: m['id'] as String,
        authorId: m['author_id'] as String,
        authorUsername: m['author_username'] as String,
        authorDisplayName: m['author_display_name'] as String,
        authorAvatarPath: m['author_avatar_path'] as String?,
        parentRecipeId: m['parent_recipe_id'] as String?,
        forkNote: m['fork_note'] as String?,
        title: m['title'] as String,
        description: m['description'] as String?,
        kind: (m['kind'] as String?) ?? RecipeKind.savoury,
        servings: _int(m['servings']) ?? 4,
        coverPhotoPath: m['cover_photo_path'] as String?,
        isPublished: m['status'] == 'published',
        publishedAt: _date(m['published_at']),
        cookedCount: _int(m['cooked_count']) ?? 0,
        commentCount: _int(m['comment_count']) ?? 0,
        forkCount: _int(m['fork_count']) ?? 0,
      );
}

/// One free-text ingredient line, e.g. "200 g farina" or "sale q.b.".
class Ingredient {
  final String line;

  const Ingredient(this.line);

  factory Ingredient.fromMap(Map<String, dynamic> m) => Ingredient(m['line'] as String);

  Map<String, dynamic> toJson() => {'line': line};
}

/// One paragraph of the method.
class RecipeStep {
  final String body;

  const RecipeStep(this.body);

  factory RecipeStep.fromMap(Map<String, dynamic> m) => RecipeStep(m['body'] as String);

  Map<String, dynamic> toJson() => {'body': body};
}

class RecipeDetail {
  final RecipeCard card;
  final List<Ingredient> ingredients;
  final List<RecipeStep> steps;
  final RecipeCard? parent; // null if not a fork, or parent no longer visible
  final List<RecipeCard> forks;
  final bool isFavorite;
  final bool cookedByMe;

  const RecipeDetail({
    required this.card,
    required this.ingredients,
    required this.steps,
    this.parent,
    required this.forks,
    required this.isFavorite,
    required this.cookedByMe,
  });
}

class Comment {
  final String id;
  final String authorId;
  final String authorDisplayName;
  final String body;
  final DateTime createdAt;

  const Comment({
    required this.id,
    required this.authorId,
    required this.authorDisplayName,
    required this.body,
    required this.createdAt,
  });

  factory Comment.fromMap(Map<String, dynamic> m) => Comment(
        id: m['id'] as String,
        authorId: m['author_id'] as String,
        authorDisplayName:
            ((m['profiles'] as Map<String, dynamic>?)?['display_name'] as String?) ?? '?',
        body: m['body'] as String,
        createdAt: DateTime.parse(m['created_at'] as String),
      );
}

/// A row of the `search_people` RPC.
class PersonResult {
  final String id;
  final String username;
  final String displayName;
  final String? avatarPath;
  final int recipeCount;

  const PersonResult({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarPath,
    required this.recipeCount,
  });

  factory PersonResult.fromMap(Map<String, dynamic> m) => PersonResult(
        id: m['id'] as String,
        username: m['username'] as String,
        displayName: m['display_name'] as String,
        avatarPath: m['avatar_path'] as String?,
        recipeCount: _int(m['recipe_count']) ?? 0,
      );
}
