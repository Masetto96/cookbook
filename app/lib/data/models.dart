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
  final String language;
  final int servings;
  final int? prepMinutes;
  final int? cookMinutes;
  final int totalMinutes;
  final List<String> tags;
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
    required this.language,
    required this.servings,
    this.prepMinutes,
    this.cookMinutes,
    required this.totalMinutes,
    required this.tags,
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
        language: m['language'] as String,
        servings: _int(m['servings']) ?? 4,
        prepMinutes: _int(m['prep_minutes']),
        cookMinutes: _int(m['cook_minutes']),
        totalMinutes: _int(m['total_minutes']) ?? 0,
        tags: ((m['tags'] as List?) ?? const []).cast<String>(),
        coverPhotoPath: m['cover_photo_path'] as String?,
        isPublished: m['status'] == 'published',
        publishedAt: _date(m['published_at']),
        cookedCount: _int(m['cooked_count']) ?? 0,
        commentCount: _int(m['comment_count']) ?? 0,
        forkCount: _int(m['fork_count']) ?? 0,
      );
}

class Ingredient {
  String? section;
  double? quantity; // null = to taste
  String? unit;
  String name;
  String? note;

  Ingredient({this.section, this.quantity, this.unit, required this.name, this.note});

  factory Ingredient.fromMap(Map<String, dynamic> m) => Ingredient(
        section: m['section'] as String?,
        quantity: (m['quantity'] as num?)?.toDouble(),
        unit: m['unit'] as String?,
        name: m['name'] as String,
        note: m['note'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'section': section,
        'quantity': quantity,
        'unit': unit,
        'name': name,
        'note': note,
      };
}

class RecipeStep {
  String? section;
  String body;

  RecipeStep({this.section, required this.body});

  factory RecipeStep.fromMap(Map<String, dynamic> m) =>
      RecipeStep(section: m['section'] as String?, body: m['body'] as String);

  Map<String, dynamic> toJson() => {'section': section, 'body': body};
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

class Collection {
  final String id;
  final String name;

  const Collection({required this.id, required this.name});

  factory Collection.fromMap(Map<String, dynamic> m) =>
      Collection(id: m['id'] as String, name: m['name'] as String);
}
