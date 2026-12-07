/// A recipe heard from a voice recording, ready to fill the editor.
///
/// Comes from the `voice-recipe` Edge Function. It is never saved as is: the
/// editor shows it and the user checks and changes it before saving.
class RecipeDraft {
  const RecipeDraft({
    required this.title,
    required this.kind,
    required this.servings,
    required this.description,
    required this.ingredients,
    required this.steps,
    required this.utensils,
    required this.transcript,
  });

  final String title;

  /// 'savoury' or 'sweet'.
  final String kind;

  /// 1..100.
  final int servings;

  /// May be empty.
  final String description;

  /// Free-text lines, e.g. "200 g farina".
  final List<String> ingredients;

  /// Method steps, one paragraph each.
  final List<String> steps;

  /// Utensil keys, e.g. 'oven', 'whisk'.
  final List<String> utensils;

  /// What the speech-to-text heard, so the user can compare.
  final String transcript;

  static const _kinds = {'savoury', 'sweet'};
  static const _utensils = {
    'oven', 'stove', 'pot', 'pan', 'baking_tin', //
    'mixer', 'blender', 'whisk', 'rolling_pin', 'scale',
  };

  /// Lenient: anything missing or malformed falls back to a safe default.
  factory RecipeDraft.fromJson(Map<String, dynamic> json) {
    String text(Object? v) => v is String ? v.trim() : '';
    List<String> lines(Object? v) =>
        v is List ? v.map(text).where((s) => s.isNotEmpty).toList(growable: false) : const [];

    final kind = text(json['kind']);
    final servings = json['servings'];
    return RecipeDraft(
      title: text(json['title']),
      kind: _kinds.contains(kind) ? kind : 'savoury',
      servings: servings is num ? servings.round().clamp(1, 100) : 4,
      description: text(json['description']),
      ingredients: lines(json['ingredients']),
      steps: lines(json['steps']),
      utensils: lines(json['utensils']).where(_utensils.contains).toSet().toList(growable: false),
      transcript: text(json['transcript']),
    );
  }
}
