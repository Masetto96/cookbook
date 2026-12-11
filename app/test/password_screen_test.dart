import 'dart:async';

import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/password_screen.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FakePasswordAccount implements PasswordAccount {
  FakePasswordAccount({this.offered = false, this.has = false, this.email});
  @override
  String? email;
  bool offered;
  bool offeredThrows = false;
  bool has;
  bool marked = false;
  bool hasThrows = false;

  /// When set, hasPassword waits for it (to change things mid-check).
  Completer<void>? hasGate;

  @override
  Future<bool> isOffered() async {
    if (offeredThrows) throw Exception('offline');
    return offered;
  }
  final saved = <String>[];
  Object? setError;

  int markedCount = 0;
  @override
  Future<void> markOffered() async {
    marked = true;
    markedCount++;
  }

  @override
  Future<bool> hasPassword() async {
    if (hasGate != null) await hasGate!.future;
    if (hasThrows) throw Exception('offline');
    return has;
  }

  @override
  Future<void> setPassword(String password) async {
    if (setError != null) throw setError!;
    saved.add(password);
  }
}

GoRouter _router(PasswordAccount a, bool first) => GoRouter(routes: [
      GoRoute(
          path: '/', builder: (_, __) => const Scaffold(body: Text('home'))),
      GoRoute(
          path: '/recipe/abc',
          builder: (_, __) => const Scaffold(body: Text('recipe'))),
      GoRoute(
          path: '/password',
          builder: (_, s) => Scaffold(
              body: PasswordScreen(
                  first: first || s.uri.queryParameters['first'] == '1',
                  next: s.uri.queryParameters['next'],
                  account: a))),
    ]);

Future<GoRouter> _pump(WidgetTester tester, PasswordAccount a,
    {bool first = false, bool startOnPage = true}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = _router(a, first);
  await tester.pumpWidget(MaterialApp.router(
    theme: buildNotebookTheme(Brightness.light),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: router,
  ));
  if (startOnPage) router.go('/password');
  await tester.pumpAndSettle();
  return router;
}

const _rule =
    'At least 8 characters, with a lowercase letter, a capital letter and a number.';

void main() {
  test('meetsPasswordRule', () {
    expect(meetsPasswordRule('Ricetta12'), isTrue);
    for (final p in ['ricetta12', 'RICETTA12', 'Ricettaaa', 'Ric12']) {
      expect(meetsPasswordRule(p), isFalse, reason: p);
    }
  });

  group('shouldOfferPassword', () {
    test(
        'already offered',
        () async => expect(
            await shouldOfferPassword(FakePasswordAccount(offered: true)),
            isFalse));
    test(
        'has a password',
        () async => expect(
            await shouldOfferPassword(FakePasswordAccount(has: true)),
            isFalse));
    test(
        'neither',
        () async =>
            expect(await shouldOfferPassword(FakePasswordAccount()), isTrue));
    test(
        'error',
        () async => expect(
            await shouldOfferPassword(FakePasswordAccount()..hasThrows = true),
            isFalse));
    test(
        'error asking whether it was offered',
        () async => expect(
            await shouldOfferPassword(
                FakePasswordAccount()..offeredThrows = true),
            isFalse));
  });

  group('signing in from the login page', () {
    late bool signedIn;
    late GoRouter router;
    late FakePasswordAccount a;

    Future<void> pumpAtLogin(WidgetTester tester) async {
      signedIn = false;
      a = FakePasswordAccount()..hasGate = Completer<void>();
      router = GoRouter(
        initialLocation: '/login',
        redirect: (_, s) {
          final atLogin = s.matchedLocation == '/login';
          if (!signedIn) return atLogin ? null : '/login';
          return atLogin ? '/' : null;
        },
        routes: [
          GoRoute(
              path: '/login',
              builder: (_, __) => const Scaffold(body: Text('login'))),
          GoRoute(
              path: '/', builder: (_, __) => const Scaffold(body: Text('home'))),
          GoRoute(
              path: '/password',
              builder: (_, s) => Scaffold(
                  body: PasswordScreen(
                      first: s.uri.queryParameters['first'] == '1',
                      account: a))),
        ],
      );
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp.router(
        theme: buildNotebookTheme(Brightness.light),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.toString(), '/login');
    }

    testWidgets('the redirect home during the checks still gets the offer',
        (tester) async {
      await pumpAtLogin(tester);
      signedIn = true;
      final offer = offerPasswordIfNeeded(router, a);
      router.refresh();
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.toString(), '/');
      a.hasGate!.complete();
      await offer;
      await tester.pumpAndSettle();
      expect(a.marked, isTrue);
      expect(router.routeInformationProvider.value.uri.toString(),
          '/password?first=1');
    });

    testWidgets('still at the login page when the checks end: offered too',
        (tester) async {
      await pumpAtLogin(tester);
      signedIn = true;
      final offer = offerPasswordIfNeeded(router, a);
      a.hasGate!.complete();
      await offer;
      await tester.pumpAndSettle();
      expect(a.marked, isTrue);
      expect(router.routeInformationProvider.value.uri.toString(),
          '/password?first=1');
    });
  });

  testWidgets('a member who moved on during the checks is left there',
      (tester) async {
    final a = FakePasswordAccount()..hasGate = Completer<void>();
    final router = await _pump(tester, a, startOnPage: false);
    final offer = offerPasswordIfNeeded(router, a);
    router.go('/recipe/abc');
    await tester.pumpAndSettle();
    a.hasGate!.complete();
    await offer;
    await tester.pumpAndSettle();
    expect(a.marked, isFalse);
    expect(router.routeInformationProvider.value.uri.toString(), '/recipe/abc');
    expect(find.text('recipe'), findsOneWidget);
  });

  testWidgets('offerPasswordIfNeeded marks offered before going',
      (tester) async {
    final a = FakePasswordAccount();
    final router = await _pump(tester, a, startOnPage: false);
    await offerPasswordIfNeeded(router, a);
    await tester.pumpAndSettle();
    expect(a.marked, isTrue);
    expect(router.routeInformationProvider.value.uri.toString(),
        '/password?first=1');
  });

  testWidgets('offer keeps where the member was going; Not now returns there',
      (tester) async {
    final a = FakePasswordAccount();
    final router = await _pump(tester, a, startOnPage: false);
    router.go('/recipe/abc');
    await tester.pumpAndSettle();
    await offerPasswordIfNeeded(router, a);
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.toString(),
        '/password?first=1&next=%2Frecipe%2Fabc');
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('recipe'), findsOneWidget);
  });

  testWidgets('two concurrent offers mark and navigate once', (tester) async {
    final a = FakePasswordAccount();
    final router = await _pump(tester, a, startOnPage: false);
    await Future.wait(
        [offerPasswordIfNeeded(router, a), offerPasswordIfNeeded(router, a)]);
    await tester.pumpAndSettle();
    expect(a.markedCount, 1);
  });

  testWidgets('does nothing when not needed', (tester) async {
    final a = FakePasswordAccount(has: true);
    final router = await _pump(tester, a, startOnPage: false);
    await offerPasswordIfNeeded(router, a);
    await tester.pumpAndSettle();
    expect(a.marked, isFalse);
    expect(router.routeInformationProvider.value.uri.toString(), '/');
  });

  testWidgets('first time: Not now goes home and saves nothing',
      (tester) async {
    final a = FakePasswordAccount();
    await _pump(tester, a, first: true);
    expect(find.text('Choose a password for next time'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(a.saved, isEmpty);
  });

  testWidgets('a password that breaks the rule is refused on the page',
      (tester) async {
    final a = FakePasswordAccount();
    await _pump(tester, a);
    await tester.enterText(find.byKey(const ValueKey('password')), 'ricetta');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();
    expect(a.saved, isEmpty);
    final err = tester.element(find.byType(PasswordScreen)).notebook.error;
    expect(tester.widget<Text>(find.text(_rule)).style?.color, err);
    // Not only a colour: bold, and read out.
    expect(tester.widget<Text>(find.text(_rule)).style?.fontWeight, FontWeight.w800);
    expect(tester.takeAnnouncements().map((a) => a.message), contains(_rule));
    await tester.enterText(find.byKey(const ValueKey('password')), 'r');
    await tester.pump();
    expect(tester.widget<Text>(find.text(_rule)).style?.color, isNot(err));
  });

  testWidgets('the eye says Show password, on or off; its tooltip says what a tap does', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, FakePasswordAccount());
    final eye = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.button == true && w.properties.label == 'Show password');
    expect(eye, findsOneWidget);
    expect(tester.widget<Semantics>(eye).properties.toggled, isFalse);
    expect(find.byTooltip('Show password'), findsOneWidget);
    tester.semantics.tap(find.semantics.byLabel('Show password'));
    await tester.pumpAndSettle();
    expect(tester.widget<Semantics>(eye).properties.toggled, isTrue);
    expect(find.byTooltip('Hide password'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a good password is saved', (tester) async {
    final a = FakePasswordAccount();
    await _pump(tester, a, first: true);
    await tester.enterText(find.byKey(const ValueKey('password')), 'Ricetta12');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();
    expect(a.saved, ['Ricetta12']);
    expect(find.text('Password saved.'), findsOneWidget);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets("Auth's weak_password is shown as the rule", (tester) async {
    final a = FakePasswordAccount()
      ..setError = const AuthException('weak', code: 'weak_password');
    await _pump(tester, a);
    await tester.enterText(find.byKey(const ValueKey('password')), 'Ricetta12');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();
    expect(find.text(_rule), findsOneWidget);
  });

  testWidgets('from the profile, no Not now', (tester) async {
    await _pump(tester, FakePasswordAccount());
    expect(find.text('Not now'), findsNothing);
    expect(find.text('Set a password'), findsOneWidget);
  });

  testWidgets('from the profile, a password already set says Change',
      (tester) async {
    await _pump(tester, FakePasswordAccount(has: true));
    expect(find.text('Change password'), findsWidgets);
    expect(find.text('Set a password'), findsNothing);
  });

  testWidgets('the email is there for password managers, not to edit',
      (tester) async {
    await _pump(tester, FakePasswordAccount(email: 'maria@example.com'));
    expect(find.text('maria@example.com'), findsOneWidget);
    final field = tester.widget<TextField>(find.descendant(
        of: find.byKey(const ValueKey('email')),
        matching: find.byType(TextField)));
    expect(field.enabled, isFalse);
    expect(field.autofillHints, [AutofillHints.username]);
  });

  bool finished(WidgetTester tester, bool save) =>
      tester.testTextInput.log.any((c) =>
          c.method == 'TextInput.finishAutofillContext' && c.arguments == save);

  testWidgets('saving asks the browser to keep the password', (tester) async {
    final a = FakePasswordAccount(email: 'maria@example.com');
    await _pump(tester, a, first: true);
    tester.testTextInput.log.clear();
    await tester.enterText(find.byKey(const ValueKey('password')), 'Ricetta12');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();
    expect(finished(tester, true), isTrue);
  });

  testWidgets('a refused password is not offered for saving', (tester) async {
    final a = FakePasswordAccount()
      ..setError = const AuthException('weak', code: 'weak_password');
    await _pump(tester, a);
    tester.testTextInput.log.clear();
    await tester.enterText(find.byKey(const ValueKey('password')), 'Ricetta12');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();
    expect(finished(tester, true), isFalse);
  });

  testWidgets('leaving without saving cancels autofill', (tester) async {
    final a = FakePasswordAccount();
    await _pump(tester, a, first: true);
    tester.testTextInput.log.clear();
    await tester.enterText(find.byKey(const ValueKey('password')), 'Ricetta12');
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(finished(tester, false), isTrue);
    expect(finished(tester, true), isFalse);
  });
}
