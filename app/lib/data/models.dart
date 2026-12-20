// Plain data classes mapped from Supabase rows.

import 'recipe_draft.dart' show webLink;

int? _int(dynamic v) => v == null ? null : (v as num).toInt();

/// The entries of [list] that are in [all] (a newer app may store others).
List<String> _known(dynamic list, List<String> all) => [
      for (final t in (list as List?) ?? const [])
        if (all.contains(t)) t as String,
    ];

/// The reasons a moderator can give for hiding something.
const hiddenReasons = ['offensive', 'spam', 'illegal', 'other'];

/// [v] (a `hidden_reason` column) as one of [hiddenReasons]: null if not hidden,
/// 'other' for a reason this app doesn't know.
String? hiddenReasonOf(Object? v) => v == null ? null : (hiddenReasons.contains(v) ? v as String : 'other');

class Profile {
  final String id;
  final String username;
  final String displayName;
  final String? bio;

  /// Which drawing the person picked ('spoon', 'whisk', ...), and its ink colour.
  final String avatarKey;
  final String avatarColor;
  final String preferredLocale;

  /// How they like to cook: keys from [TasteTag.all], in that order.
  final List<String> tasteTags;

  /// Whether the person picked their name (false: still the placeholder).
  final bool nameChosen;

  /// Why the moderator hid the profile (see [hiddenReasons]); null if not hidden.
  final String? hiddenReason;

  const Profile({
    required this.id,
    required this.username,
    required this.displayName,
    this.bio,
    this.avatarKey = 'spoon',
    this.avatarColor = 'ink',
    this.preferredLocale = 'it',
    this.tasteTags = const [],
    this.nameChosen = true,
    this.hiddenReason,
  });

  factory Profile.fromMap(Map<String, dynamic> m) => Profile(
        id: m['id'] as String,
        username: m['username'] as String,
        displayName: m['display_name'] as String,
        bio: m['bio'] as String?,
        avatarKey: (m['avatar_key'] as String?) ?? 'spoon',
        avatarColor: (m['avatar_color'] as String?) ?? 'ink',
        preferredLocale: (m['preferred_locale'] as String?) ?? 'it',
        tasteTags: _known(m['taste_tags'], TasteTag.all),
        nameChosen: m['name_chosen'] as bool? ?? true,
        hiddenReason: hiddenReasonOf(m['hidden_reason']),
      );
}

/// The longest a recipe can take, in minutes: a week (recipes.total_minutes).
const maxTotalMinutes = 7 * 24 * 60;

/// [value] rounded to whole minutes if it is a recipe time (1 minute to a
/// week), else null.
int? validTotalMinutes(Object? value) {
  if (value is! num || !value.isFinite) return null;
  final m = value.round();
  return m >= 1 && m <= maxTotalMinutes ? m : null;
}

/// Values of recipes.kind.
abstract final class RecipeKind {
  static const savoury = 'savoury';
  static const sweet = 'sweet';
}

/// Values of the `sort` of following_recipes: the order of the Recipes tab.
abstract final class RecipeSort {
  static const forYou = 'for_you';
  static const newest = 'newest';
}

/// Values of recipes.tags: what kind of dish it is. A fixed set (checked by
/// the database); their names are in `tag_names.dart`.
abstract final class RecipeTag {
  static const all = [
    'vegetarian',
    'vegan',
    'gluten_free',
    'fish',
    'meat',
    'pasta',
    'soups',
    'snacks',
    'spicy',
    'comfort',
    'quick',
    'slow',
    'one_pot',
    'baking',
    'budget',
    'leftovers',
  ];
}

/// Values of profiles.taste_tags: how someone likes to cook. Every recipe
/// tag, worded for a person, then a few that only make sense for a person.
abstract final class TasteTag {
  static const all = [...RecipeTag.all, 'sweet_tooth', 'crowd', 'learning'];
}

/// Values of recipes.icon: drawn dish icons in `assets/recipe_icons/<key>.svg`.
/// A recipe without one shows [RecipeIcons.fallback] for its kind.
abstract final class RecipeIcons {
  static const all = [
    'pot', 'pasta', 'soup', 'bread', 'pizza', 'fish', //
    'meat', 'salad', 'cake', 'biscuits', 'tart', 'jar', //
    'rice', 'legumes', 'ovendish', 'greens', 'burger', 'saucepan',
  ];

  static String fallback(String kind) => kind == RecipeKind.sweet ? 'cake' : 'pot';
}

/// Values of recipes.icon_color: the avatar inks (checked by the database).
/// A recipe without one is drawn in [RecipeIconColors.ink], the notebook's.
abstract final class RecipeIconColors {
  static const ink = 'ink';
  static const all = [
    ink, 'tomato', 'basil', 'saffron', 'plum', 'olive', //
    'berry', 'paprika', 'cocoa', 'sea', 'blueberry', 'lavender',
  ];
}

/// Values of recipes.utensils: a fixed set (checked by the database).
abstract final class Utensil {
  static const all = [
    'oven',
    'stove',
    'pot',
    'pan',
    'baking_tin',
    'mixer',
    'blender',
    'whisk',
    'rolling_pin',
    'scale',
  ];
}

/// A row of the `recipe_cards` view: recipe header + author + counts.
class RecipeCard {
  final String id;
  final String authorId;
  final String authorUsername;
  final String authorDisplayName;
  final String authorAvatarKey;
  final String authorAvatarColor;
  final String? parentRecipeId;
  final String? forkNote;
  final String title;
  final String? description;

  /// 'savoury' or 'sweet' (see [RecipeKind]).
  final String kind;
  final int servings;

  /// How long it takes, preparation and cooking together, in minutes
  /// (1 to [maxTotalMinutes]); null when the author didn't say.
  final int? totalMinutes;

  /// The chosen drawing, or null to use the kind's default. Usually a key of
  /// [RecipeIcons.all], but it may be one this app doesn't know (saved by a
  /// newer one), kept so a save doesn't erase it: draw [iconKey] instead.
  final String? icon;

  /// The ink its drawing is in, never [RecipeIconColors.ink]; null for the
  /// notebook's ink. Like [icon], it may be a key this app doesn't know:
  /// it is drawn in ink.
  final String? iconColor;

  /// Keys from [Utensil.all], in the author's order.
  final List<String> utensils;

  /// Keys from [RecipeTag.all], in that order.
  final List<String> tags;
  final int cookedCount;
  final int commentCount;
  final int forkCount;

  /// Where the recipe was adapted from (imported from a link), or null.
  final String? sourceUrl;

  /// When the recipe was first written (edits don't move it).
  final DateTime? createdAt;

  /// Why the moderator hid it (only its author gets to see it); null if not hidden.
  final String? hiddenReason;

  /// The source's site, e.g. "giallozafferano.it" (without "www.").
  String? get sourceHost {
    final host = sourceUrl == null ? null : Uri.tryParse(sourceUrl!)?.host;
    if (host == null || host.isEmpty) return null;
    return host.startsWith('www.') ? host.substring(4) : host;
  }

  const RecipeCard({
    required this.id,
    required this.authorId,
    required this.authorUsername,
    required this.authorDisplayName,
    this.authorAvatarKey = 'spoon',
    this.authorAvatarColor = 'ink',
    this.parentRecipeId,
    this.forkNote,
    required this.title,
    this.description,
    required this.kind,
    required this.servings,
    this.totalMinutes,
    this.icon,
    this.iconColor,
    this.utensils = const [],
    this.tags = const [],
    required this.cookedCount,
    required this.commentCount,
    required this.forkCount,
    this.sourceUrl,
    this.createdAt,
    this.hiddenReason,
  });

  factory RecipeCard.fromMap(Map<String, dynamic> m) => RecipeCard(
        id: m['id'] as String,
        authorId: m['author_id'] as String,
        authorUsername: m['author_username'] as String,
        authorDisplayName: m['author_display_name'] as String,
        authorAvatarKey: (m['author_avatar_key'] as String?) ?? 'spoon',
        authorAvatarColor: (m['author_avatar_color'] as String?) ?? 'ink',
        parentRecipeId: m['parent_recipe_id'] as String?,
        forkNote: m['fork_note'] as String?,
        title: m['title'] as String,
        description: m['description'] as String?,
        kind: (m['kind'] as String?) ?? RecipeKind.savoury,
        servings: _int(m['servings']) ?? 4,
        totalMinutes: validTotalMinutes(m['total_minutes']),
        // Kept even when this app doesn't know them (a newer one saved them):
        // they are drawn as the pot, in ink, and an edit here doesn't erase them.
        icon: _key(m['icon']),
        iconColor: m['icon_color'] == RecipeIconColors.ink ? null : _key(m['icon_color']),
        utensils: [
          for (final u in (m['utensils'] as List?) ?? const [])
            if (Utensil.all.contains(u)) u as String,
        ],
        tags: _known(m['tags'], RecipeTag.all),
        cookedCount: _int(m['cooked_count']) ?? 0,
        commentCount: _int(m['comment_count']) ?? 0,
        forkCount: _int(m['fork_count']) ?? 0,
        sourceUrl: webLink(m['source_url']),
        createdAt: DateTime.tryParse((m['created_at'] as String?) ?? ''),
        hiddenReason: hiddenReasonOf(m['hidden_reason']),
      );

  /// A copy with only the description and the fork note changed (a translation).
  RecipeCard withTexts({required String? description, required String? forkNote}) => RecipeCard(
        id: id,
        authorId: authorId,
        authorUsername: authorUsername,
        authorDisplayName: authorDisplayName,
        authorAvatarKey: authorAvatarKey,
        authorAvatarColor: authorAvatarColor,
        parentRecipeId: parentRecipeId,
        forkNote: forkNote,
        title: title,
        description: description,
        kind: kind,
        servings: servings,
        totalMinutes: totalMinutes,
        icon: icon,
        iconColor: iconColor,
        utensils: utensils,
        tags: tags,
        cookedCount: cookedCount,
        commentCount: commentCount,
        forkCount: forkCount,
        sourceUrl: sourceUrl,
        createdAt: createdAt,
        hiddenReason: hiddenReason,
      );

  /// A copy with [hiddenReason] set (or cleared).
  RecipeCard withHiddenReason(String? reason) => RecipeCard(
        id: id,
        authorId: authorId,
        authorUsername: authorUsername,
        authorDisplayName: authorDisplayName,
        authorAvatarKey: authorAvatarKey,
        authorAvatarColor: authorAvatarColor,
        parentRecipeId: parentRecipeId,
        forkNote: forkNote,
        title: title,
        description: description,
        kind: kind,
        servings: servings,
        totalMinutes: totalMinutes,
        icon: icon,
        iconColor: iconColor,
        utensils: utensils,
        tags: tags,
        cookedCount: cookedCount,
        commentCount: commentCount,
        forkCount: forkCount,
        sourceUrl: sourceUrl,
        createdAt: createdAt,
        hiddenReason: hiddenReasonOf(reason),
      );

  /// The icon to draw: the chosen one, or the default for the kind.
  /// The drawing to show: [icon], or the kind's default when there is none
  /// or this app doesn't know it.
  String get iconKey => RecipeIcons.all.contains(icon) ? icon! : RecipeIcons.fallback(kind);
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

  const RecipeDetail({
    required this.card,
    required this.ingredients,
    required this.steps,
    this.parent,
    required this.forks,
    required this.isFavorite,
  });
}

class Comment {
  final String id;
  final String authorId;
  final String authorDisplayName;
  final String authorAvatarKey;
  final String authorAvatarColor;
  final String body;
  final DateTime createdAt;

  /// Why the moderator hid it (only its author gets to see it); null if not hidden.
  final String? hiddenReason;

  const Comment({
    required this.id,
    required this.authorId,
    required this.authorDisplayName,
    this.authorAvatarKey = 'spoon',
    this.authorAvatarColor = 'ink',
    required this.body,
    required this.createdAt,
    this.hiddenReason,
  });

  Comment withHiddenReason(String? reason) => Comment(
        id: id,
        authorId: authorId,
        authorDisplayName: authorDisplayName,
        authorAvatarKey: authorAvatarKey,
        authorAvatarColor: authorAvatarColor,
        body: body,
        createdAt: createdAt,
        hiddenReason: hiddenReasonOf(reason),
      );

  factory Comment.fromMap(Map<String, dynamic> m) {
    final author = m['profiles'] as Map<String, dynamic>?;
    return Comment(
      id: m['id'] as String,
      authorId: m['author_id'] as String,
      authorDisplayName: (author?['display_name'] as String?) ?? '?',
      authorAvatarKey: (author?['avatar_key'] as String?) ?? 'spoon',
      authorAvatarColor: (author?['avatar_color'] as String?) ?? 'ink',
      body: m['body'] as String,
      createdAt: DateTime.parse(m['created_at'] as String),
      hiddenReason: hiddenReasonOf(m['hidden_reason']),
    );
  }
}

/// A row of the `search_people` RPC.
class PersonResult {
  final String id;
  final String username;
  final String displayName;
  final String avatarKey;
  final String avatarColor;
  final int recipeCount;

  /// Whether I follow them (only known from [Repository.listPeople]).
  final bool following;

  const PersonResult({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarKey = 'spoon',
    this.avatarColor = 'ink',
    required this.recipeCount,
    this.following = false,
  });

  factory PersonResult.fromMap(Map<String, dynamic> m) => PersonResult(
        id: m['id'] as String,
        username: m['username'] as String,
        displayName: m['display_name'] as String,
        avatarKey: (m['avatar_key'] as String?) ?? 'spoon',
        avatarColor: (m['avatar_color'] as String?) ?? 'ink',
        recipeCount: _int(m['recipe_count']) ?? 0,
        following: (m['following'] as bool?) ?? false,
      );
}

/// A row of the `suggest_cooks` RPC: someone I might like to follow, and why.
class CookSuggestion {
  final PersonResult person;

  /// For each of my tags, how many of their recipes carry it; most first.
  final List<(String tag, int count)> matches;

  /// Their tastes that are also mine.
  final List<String> sharedTags;

  const CookSuggestion({required this.person, this.matches = const [], this.sharedTags = const []});

  factory CookSuggestion.fromMap(Map<String, dynamic> m) => CookSuggestion(
        person: PersonResult.fromMap(m),
        matches: [
          for (final e in (m['matches'] as List?) ?? const [])
            if (e is Map && RecipeTag.all.contains(e['tag'])) (e['tag'] as String, _int(e['n']) ?? 0),
        ],
        sharedTags: _known(m['shared_tags'], TasteTag.all),
      );
}

/// [v] when it is a key (a non-empty string), else null.
String? _key(Object? v) => v is String && v.isNotEmpty ? v : null;
