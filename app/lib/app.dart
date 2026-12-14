import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repository.dart';
import 'l10n/app_localizations.dart';
import 'router.dart';
import 'ui/name_screen.dart';
import 'ui/page_language.dart';
import 'ui/password_screen.dart';
import 'ui/session.dart';
import 'ui/theme.dart';

/// App-wide UI language. null = follow the device.
final appLocale = ValueNotifier<Locale?>(null);

class CookbookApp extends StatefulWidget {
  const CookbookApp({super.key, this.router});

  /// Defaults to the app's router (signed in = a Supabase session).
  final GoRouter? router;

  @override
  State<CookbookApp> createState() => _CookbookAppState();
}

class _CookbookAppState extends State<CookbookApp> {
  late final StreamSubscription<AuthState> _authSub;
  late final _router = widget.router ?? buildRouter();
  final _day = buildNotebookTheme(Brightness.light);
  final _night = buildNotebookTheme(Brightness.dark);

  @override
  void initState() {
    super.initState();
    themeMode.load();
    _loadLocale();
    if (Supabase.instance.client.auth.currentUser != null) {
      offerPasswordIfNeeded(_router, const SupabasePasswordAccount());
    }
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.signedIn) {
        _loadLocale();
        _afterSignIn();
      }
      if (state.event == AuthChangeEvent.signedOut) {
        appLocale.value = null;
        myProfile.value = null;
        myProfileFailed.value = false;
      }
    });
  }

  /// A new member is asked for a name first (which then offers the password);
  /// everyone else goes straight to the password offer.
  Future<void> _afterSignIn() async {
    await reloadMyProfile();
    await askForNameIfNeeded(_router);
    if (myProfile.value?.nameChosen == false) return;
    offerPasswordIfNeeded(_router, const SupabasePasswordAccount());
  }

  Future<void> _loadLocale() async {
    if (Supabase.instance.client.auth.currentUser == null) return;
    try {
      final me = await Repository.instance.profile(Repository.instance.myId);
      final locale = Locale(me.preferredLocale);
      if (AppLocalizations.supportedLocales.contains(locale)) appLocale.value = locale;
    } catch (_) {
      // Not fatal: fall back to the device language.
    }
  }

  @override
  void dispose() {
    _authSub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([appLocale, themeMode]),
      builder: (context, _) => MaterialApp.router(
        onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
        debugShowCheckedModeBanner: false,
        theme: _day,
        darkTheme: _night,
        themeMode: themeMode.value,
        locale: appLocale.value,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        routerConfig: _router,
        builder: (context, child) {
          // Screen readers on the web read the page in its language.
          setPageLanguage(Localizations.localeOf(context).toLanguageTag());
          return child ?? const SizedBox.shrink();
        },
      ),
    );
  }
}
