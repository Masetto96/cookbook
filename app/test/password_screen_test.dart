import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/password_screen.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class FakePasswordAccount implements PasswordAccount {
  FakePasswordAccount({this.offered = false, this.has = false});
  @override
  bool offered;
  bool has;
  bool marked = false;
  bool hasThrows = false;
  final saved = <String>[];
  Object? setError;

  @override
  Future<void> markOffered() async => marked = true;

  @override
  Future<bool> hasPassword() async {
    if (hasThrows) throw Exception('offline');
    return has;
  }

  @override
  Future<void> setPassword(String password) async {
    if (setError != null) throw setError!;
    saved.add(password);
  }
}

GoRouter _router(Widget password) => GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('home'))),
      GoRoute(path: '/password', builder: (_, __) => Scaffold(body: password)),
    ]);

Future<GoRouter> _pump(WidgetTester tester, PasswordAccount a, {bool first = false, bool startOnPage = true}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = _router(PasswordScreen(first: first, account: a));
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

const _rule = 'At least 8 characters, with a lowercase letter, a capital letter and a number.';

void main() {
  test('meetsPasswordRule', () {
    expect(meetsPasswordRule('Ricetta12'), isTrue);
    for (final p in ['ricetta12', 'RICETTA12', 'Ricettaaa', 'Ric12']) {
      expect(meetsPasswordRule(p), isFalse, reason: p);
    }
  });

  group('shouldOfferPassword', () {
    test('already offered', () async => expect(await shouldOfferPassword(FakePasswordAccount(offered: true)), isFalse));
    test('has a password', () async => expect(await shouldOfferPassword(FakePasswordAccount(has: true)), isFalse));
    test('neither', () async => expect(await shouldOfferPassword(FakePasswordAccount()), isTrue));
    test('error', () async => expect(await shouldOfferPassword(FakePasswordAccount()..hasThrows = true), isFalse));
  });

  testWidgets('offerPasswordIfNeeded marks offered before going', (tester) async {
    final a = FakePasswordAccount();
    final router = await _pump(tester, a, startOnPage: false);
    await offerPasswordIfNeeded(router, a);
    await tester.pumpAndSettle();
    expect(a.marked, isTrue);
    expect(router.routeInformationProvider.value.uri.toString(), '/password?first=1');
  });

  testWidgets('does nothing when not needed', (tester) async {
    final a = FakePasswordAccount(has: true);
    final router = await _pump(tester, a, startOnPage: false);
    await offerPasswordIfNeeded(router, a);
    await tester.pumpAndSettle();
    expect(a.marked, isFalse);
    expect(router.routeInformationProvider.value.uri.toString(), '/');
  });

  testWidgets('first time: Not now goes home and saves nothing', (tester) async {
    final a = FakePasswordAccount();
    await _pump(tester, a, first: true);
    expect(find.text('Choose a password for next time'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(a.saved, isEmpty);
  });

  testWidgets('a password that breaks the rule is refused on the page', (tester) async {
    final a = FakePasswordAccount();
    await _pump(tester, a);
    await tester.enterText(find.byType(TextField), 'ricetta');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();
    expect(a.saved, isEmpty);
    final shown = tester.widgetList<Text>(find.text(_rule)).toList();
    expect(shown.length, 2); // the hint and the error
    expect(shown.any((t) => t.style?.color == tester.element(find.byType(PasswordScreen)).notebook.error), isTrue);
  });

  testWidgets('a good password is saved', (tester) async {
    final a = FakePasswordAccount();
    await _pump(tester, a, first: true);
    await tester.enterText(find.byType(TextField), 'Ricetta12');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();
    expect(a.saved, ['Ricetta12']);
    expect(find.text('Password saved.'), findsOneWidget);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets("Auth's weak_password is shown as the rule", (tester) async {
    final a = FakePasswordAccount()..setError = const AuthException('weak', code: 'weak_password');
    await _pump(tester, a);
    await tester.enterText(find.byType(TextField), 'Ricetta12');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();
    expect(find.text(_rule), findsNWidgets(2));
  });

  testWidgets('from the profile, no Not now', (tester) async {
    await _pump(tester, FakePasswordAccount());
    expect(find.text('Not now'), findsNothing);
    expect(find.text('Set a password'), findsOneWidget);
  });

  testWidgets('from the profile, a password already set says Change', (tester) async {
    await _pump(tester, FakePasswordAccount(has: true));
    expect(find.text('Change password'), findsWidgets);
    expect(find.text('Set a password'), findsNothing);
  });
}
