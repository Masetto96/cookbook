import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repository.dart';
import 'l10n/app_localizations.dart';
import 'router.dart';

/// App-wide UI language. null = follow the device.
final appLocale = ValueNotifier<Locale?>(null);

class CookbookApp extends StatefulWidget {
  const CookbookApp({super.key});

  @override
  State<CookbookApp> createState() => _CookbookAppState();
}

class _CookbookAppState extends State<CookbookApp> {
  late final StreamSubscription<AuthState> _authSub;
  final _router = buildRouter();

  @override
  void initState() {
    super.initState();
    _loadLocale();
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (state.event == AuthChangeEvent.signedIn) _loadLocale();
      if (state.event == AuthChangeEvent.signedOut) appLocale.value = null;
    });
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
    return ValueListenableBuilder<Locale?>(
      valueListenable: appLocale,
      builder: (context, locale, _) => MaterialApp.router(
        onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFB5542D)),
          useMaterial3: true,
        ),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        routerConfig: _router,
      ),
    );
  }
}
