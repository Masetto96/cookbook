import 'models.dart' show validTotalMinutes;

/// A recipe heard from a voice recording or read from a link, ready to fill
/// the editor.
///
/// Comes from the `voice-recipe` or `link-recipe` Edge Function. It is never saved as is: the
/// editor shows it and the user checks and changes it before saving.
/// [value] if it is an http(s) link, else null.
String? webLink(Object? value) {
  if (value is! String) return null;
  final uri = Uri.tryParse(value.trim());
  return uri != null && (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty ? value.trim() : null;
}

class RecipeDraft {
  const RecipeDraft({
    required this.title,
    required this.kind,
    required this.servings,
    this.totalMinutes,
    required this.description,
    required this.ingredients,
    required this.steps,
    required this.utensils,
    this.transcript = '',
    this.sourceUrl,
  });

  final String title;

  /// 'savoury' or 'sweet'.
  final String kind;

  /// 1..100.
  final int servings;

  /// Preparation and cooking together, if the source said; else null.
  final int? totalMinutes;

  /// May be empty.
  final String description;

  /// Free-text lines, e.g. "200 g farina".
  final List<String> ingredients;

  /// Method steps, one paragraph each.
  final List<String> steps;

  /// Utensil keys, e.g. 'oven', 'whisk'.
  final List<String> utensils;

  /// What the speech-to-text heard, so the user can compare ('' from links).
  final String transcript;

  /// The page the recipe was read from, to credit it; null for voice.
  final String? sourceUrl;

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
      totalMinutes: validTotalMinutes(json['total_minutes']),
      description: text(json['description']),
      ingredients: lines(json['ingredients']),
      steps: lines(json['steps']),
      utensils: lines(json['utensils']).where(_utensils.contains).toSet().toList(growable: false),
      transcript: text(json['transcript']),
      sourceUrl: webLink(json['source_url']),
    );
  }

  /// What [RecipeDraft.fromJson] reads back.
  Map<String, dynamic> toJson() => {
        'title': title,
        'kind': kind,
        'servings': servings,
        'total_minutes': totalMinutes,
        'description': description,
        'ingredients': ingredients,
        'steps': steps,
        'utensils': utensils,
        'transcript': transcript,
        'source_url': sourceUrl,
      };
}

/// A recipe read from a link, text, screenshots, a PDF or a recording, to
/// start a new recipe from. Nothing is saved until the person saves.
class ImportedDraft {
  const ImportedDraft(this.draft, {this.byVoice = false});

  /// Lenient, like [RecipeDraft.fromJson].
  factory ImportedDraft.fromJson(Map<String, dynamic> json) {
    final draft = json['draft'];
    return ImportedDraft(
      RecipeDraft.fromJson(draft is Map<String, dynamic> ? draft : const {}),
      byVoice: json['by_voice'] == true,
    );
  }

  final RecipeDraft draft;

  /// Recorded by voice, not read from somewhere: says so when it fills the page.
  final bool byVoice;

  Map<String, dynamic> toJson() => {'draft': draft.toJson(), 'by_voice': byVoice};
}
