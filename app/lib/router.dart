import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'ui/collection_screen.dart';
import 'ui/home_screen.dart';
import 'ui/login_screen.dart';
import 'ui/profile_screen.dart';
import 'ui/recipe_detail_screen.dart';
import 'ui/recipe_editor_screen.dart';

/// Re-evaluates redirects whenever the user signs in or out.
class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh() {
    _sub = Supabase.instance.client.auth.onAuthStateChange.listen((_) => notifyListeners());
  }
  late final StreamSubscription<AuthState> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

GoRouter buildRouter() => GoRouter(
      refreshListenable: _AuthRefresh(),
      redirect: (context, state) {
        final signedIn = Supabase.instance.client.auth.currentSession != null;
        final atLogin = state.matchedLocation == '/login';
        if (!signedIn) return atLogin ? null : '/login';
        if (atLogin) return '/';
        return null;
      },
      routes: [
        GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
        GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
        GoRoute(path: '/new', builder: (_, __) => const RecipeEditorScreen()),
        GoRoute(
          path: '/recipe/:id',
          builder: (_, s) => RecipeDetailScreen(recipeId: s.pathParameters['id']!),
        ),
        GoRoute(
          path: '/recipe/:id/edit',
          builder: (_, s) => RecipeEditorScreen(
            recipeId: s.pathParameters['id'],
            openAfterSave: s.uri.queryParameters['fork'] == '1',
          ),
        ),
        GoRoute(
          path: '/user/:id',
          builder: (_, s) => ProfileScreen(userId: s.pathParameters['id']!),
        ),
        GoRoute(
          path: '/collection/:id',
          builder: (_, s) => CollectionScreen(
            collectionId: s.pathParameters['id']!,
            name: s.uri.queryParameters['name'] ?? '',
          ),
        ),
      ],
    );
