/// Supabase connection, passed at build/run time:
///   flutter run --dart-define-from-file=env.json
/// where env.json contains SUPABASE_URL and SUPABASE_ANON_KEY.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static const photosBucket = 'photos';

  /// Languages a recipe can be written in (native names, not translated).
  static const recipeLanguages = <String, String>{
    'it': 'Italiano',
    'en': 'English',
    'es': 'Español',
    'de': 'Deutsch',
    'fr': 'Français',
    'el': 'Ελληνικά',
  };

  /// Must match the CHECK constraint on recipe_ingredients.unit.
  static const units = <String>[
    'g', 'kg', 'ml', 'l', 'tsp', 'tbsp', 'cup',
    'piece', 'pinch', 'clove', 'slice', 'bunch', 'can',
  ];
}
