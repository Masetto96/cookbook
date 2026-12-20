import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/import_store.dart';
import 'data/recipe_draft.dart';
import 'data/recipe_translation.dart';
import 'data/repository.dart';
import 'ui/about_screen.dart';
import 'ui/home_screen.dart';
import 'ui/leaving/unsaved_work.dart';
import 'ui/legal_screens.dart';
import 'ui/login_screen.dart';
import 'ui/moderate_screen.dart';
import 'ui/new_recipe_screen.dart';
import 'ui/name_screen.dart';
import 'ui/password_screen.dart';
import 'ui/notebook_shell.dart';
import 'ui/profile_screen.dart';
import 'ui/recipe_detail_screen.dart';
import 'ui/recipe_editor_screen.dart';
import 'ui/recipes_screen.dart';

/// Re-evaluates redirects when the user signs in or out, and only then.
///
/// Supabase also reports token refreshes (about hourly) and user updates,
/// which change nothing for the redirects. go_router's refresh would still
/// push a pushed page again, and its onExit would ask "Leave?" in the
/// middle of writing a recipe.
class SignInChanges extends ChangeNotifier {
  SignInChanges(Stream<Object?> authEvents, this._signedIn) : _was = _signedIn() {
    _sub = authEvents.listen((_) {
      final now = _signedIn();
      if (now == _was) return;
      _was = now;
      notifyListeners();
    });
  }

  final bool Function() _signedIn;
  bool _was;
  late final StreamSubscription<Object?> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

/// Turning to another page of the notebook: a short fade, no sliding.
Page<void> _page(GoRouterState state, Widget child) => CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 160),
      reverseTransitionDuration: const Duration(milliseconds: 120),
      transitionsBuilder: (context, animation, _, child) => MediaQuery.disableAnimationsOf(context)
          ? child
          : FadeTransition(opacity: CurveTween(curve: Curves.easeOut).animate(animation), child: child),
    );

/// Pages anyone can open, signed in or not, and never redirected.
const _openPaths = {'/moderate', '/privacy', '/rules'};

/// All pages but the login live inside the notebook (its tabs and page).
/// '/' is the notebook shut (its front cover), '/about' its back cover.
///
/// [signedIn] and [refresh] default to Supabase's session; tests pass their own.
GoRouter buildRouter({bool Function()? signedIn, Listenable? refresh, String initialLocation = '/'}) {
  final isSignedIn = signedIn ?? () => Supabase.instance.client.auth.currentSession != null;
  return GoRouter(
    initialLocation: initialLocation,
    refreshListenable: refresh ?? SignInChanges(Supabase.instance.client.auth.onAuthStateChange, isSignedIn),
    redirect: (context, state) {
      if (_openPaths.contains(state.matchedLocation)) return null;
      final atLogin = state.matchedLocation == '/login';
      if (!isSignedIn()) {
        // Signed out, by hand or not: an import kept for a reload must not
        // fill the editor of whoever signs in next in this tab.
        forgetImport();
        return atLogin ? null : '/login';
      }
      if (atLogin) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      // From the report email: the moderator, signed in or not.
      GoRoute(
        path: '/moderate',
        builder: (_, s) => Scaffold(
          body: SafeArea(child: ModerateScreen(token: s.uri.queryParameters['t'], action: s.uri.queryParameters['a'])),
        ),
      ),
      // The privacy and rules pages: from the login screen and from About.
      GoRoute(path: '/privacy', builder: (_, __) => const PrivacyScreen()),
      GoRoute(path: '/rules', builder: (_, __) => const RulesScreen()),
      ShellRoute(
        builder: (_, __, child) => NotebookShell(child: child),
        routes: [
          // The shut notebook: the shell draws its front cover.
          GoRoute(path: '/', pageBuilder: (_, s) => _page(s, const SizedBox.shrink())),
          GoRoute(path: '/mine', pageBuilder: (_, s) => _page(s, const MyRecipesScreen())),
          GoRoute(path: '/friends', pageBuilder: (_, s) => _page(s, const FriendsRecipesScreen())),
          GoRoute(path: '/recipes', pageBuilder: (_, s) => _page(s, const RecipesScreen())),
          // Whom I follow and everyone else, opened from Friends.
          GoRoute(path: '/people', pageBuilder: (_, s) => _page(s, const PeopleScreen())),
          GoRoute(path: '/search', pageBuilder: (_, s) => _page(s, const SearchScreen())),
          // Where the favorites used to be: old links still find them.
          GoRoute(path: '/favorites', redirect: (_, __) => '/recipes'),
          GoRoute(
            path: '/password',
            pageBuilder: (_, s) => _page(s, PasswordScreen(first: s.uri.queryParameters['first'] == '1', next: s.uri.queryParameters['next'])),
          ),
          GoRoute(
            path: '/name',
            pageBuilder: (_, s) => _page(s, NameScreen(next: s.uri.queryParameters['next'])),
          ),
          GoRoute(path: '/about', pageBuilder: (_, s) => _page(s, const AboutScreen())),
          GoRoute(
            path: '/me',
            pageBuilder: (_, s) => _page(s, ProfileScreen(userId: Repository.instance.myId)),
          ),
          // ?from=<id>: "Make it my way", starting from that recipe;
          // &translated=1: from its translation into the app's language.
          GoRoute(
            path: '/new',
            // "Make it my way" writes here; asks before losing it.
            onExit: (context, _) => UnsavedWork.mayLeave(context),
            // How to add a new recipe; with ?from=<id>, "Make it my way"
            // straight in the editor.
            pageBuilder: (_, s) => _page(
              s,
              switch (s.uri.queryParameters['from']) {
                // The translation itself comes as extra when there is one;
                // the web's back, forward and reload drop it (go_router
                // can't store it), and the editor asks for it again.
                final from? => RecipeEditorScreen(
                    forkOf: from,
                    translation: s.extra is RecipeTranslation ? s.extra as RecipeTranslation : null,
                    translated: s.uri.queryParameters['translated'] == '1',
                  ),
                null => const NewRecipeScreen(),
              },
            ),
            routes: [
              // The editor for a new recipe, blank or filled from an import;
              // back returns to /new. ?import=<id>: the import, which comes
              // as extra. The web's back, forward and reload drop the extra
              // (go_router can't store it); the copy kept in the browser tab
              // brings it back, and without one this goes to /new.
              GoRoute(
                path: 'write',
                onExit: (context, _) => UnsavedWork.mayLeave(context),
                redirect: (_, s) {
                  final id = s.uri.queryParameters['import'];
                  return id != null && s.extra is! ImportedDraft && keptImport(id) == null ? '/new' : null;
                },
                // Filled from the copy, the New recipe page no longer waits
                // for the editor's answer: saving opens the recipe in the
                // editor's place instead.
                pageBuilder: (_, s) {
                  final importId = s.uri.queryParameters['import'];
                  final extra = s.extra is ImportedDraft ? s.extra as ImportedDraft : null;
                  return _page(
                    s,
                    RecipeEditorScreen(
                      imported: extra ?? keptImport(importId),
                      popWithId: extra != null || importId == null,
                    ),
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: '/recipe/:id',
            pageBuilder: (_, s) => _page(s, RecipeDetailScreen(recipeId: s.pathParameters['id']!)),
          ),
          GoRoute(
            path: '/recipe/:id/edit',
            onExit: (context, _) => UnsavedWork.mayLeave(context),
            pageBuilder: (_, s) => _page(s, RecipeEditorScreen(recipeId: s.pathParameters['id'])),
          ),
          GoRoute(
            path: '/user/:id',
            pageBuilder: (_, s) => _page(s, ProfileScreen(userId: s.pathParameters['id']!)),
          ),
        ],
      ),
    ],
  );
}
