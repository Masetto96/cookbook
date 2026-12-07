// The app on fake data, for screenshots: `flutter run -d chrome -t test/preview/preview_main.dart`.
// Query parameters: theme=dark|light, lang=en|it, login=1 (signed out).
import 'package:cookbook/app.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/router.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/fake_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final q = Uri.base.queryParameters;
  await Supabase.initialize(url: 'http://localhost:1', publishableKey: 'preview');
  Repository.instance = FakeRepository();
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(ThemeModeController.prefsKey, q['theme'] == 'dark' ? 'dark' : 'light');
  if (q['lang'] != null) appLocale.value = Locale(q['lang']!);
  runApp(CookbookApp(
    router: buildRouter(signedIn: () => q['login'] != '1', refresh: ValueNotifier(0)),
  ));
}
