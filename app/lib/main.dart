import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/semantics.dart' show SemanticsBinding;
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'config.dart';
import 'ui/address_bar.dart';
import 'ui/email_link.dart';
import 'ui/login_screen.dart';
import 'ui/recipes_screen.dart' show recipesSort;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // On the web, readable by screen readers from the start, without first
  // finding Flutter's hidden "Enable accessibility" button. Never released.
  if (kIsWeb) SemanticsBinding.instance.ensureSemantics();

  if (AppConfig.supabaseUrl.isEmpty || AppConfig.supabaseAnonKey.isEmpty) {
    throw StateError(
      'Missing Supabase config. Run with --dart-define-from-file=env.json '
      '(see README).',
    );
  }

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseAnonKey,
  );

  final link = EmailLink.fromUri(Uri.base);
  if (link != null) {
    await openEmailLink(link, const SupabaseEmailSignIn(),
        signedIn: () => Supabase.instance.client.auth.currentSession != null,
        currentEmail: () => Supabase.instance.client.auth.currentUser?.email);
    clearAddressQuery();
  }

  await recipesSort.load();

  // Fonts ship in assets/google_fonts: never fetch from Google (visitors' IPs).
  GoogleFonts.config.allowRuntimeFetching = false;
  runApp(const CookbookApp());
}
