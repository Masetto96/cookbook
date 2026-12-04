/// Supabase connection, passed at build/run time:
///   flutter run --dart-define-from-file=env.json
/// where env.json contains SUPABASE_URL and SUPABASE_ANON_KEY.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static const photosBucket = 'photos';
}
