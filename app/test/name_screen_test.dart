import 'package:cookbook/data/models.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/name_screen.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/dialogs.dart' show errorMessage;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'helpers/fake_repository.dart';
import 'password_screen_test.dart' show FakePasswordAccount;

Profile _me({required bool nameChosen, String name = 'Cook'}) =>
    Profile(id: 'u1', username: 'cook_abc123', displayName: name, nameChosen: nameChosen);

GoRouter _router() => GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('home'))),
      GoRoute(path: '/recipe/abc', builder: (_, __) => const Scaffold(body: Text('recipe'))),
      GoRoute(path: '/password', builder: (_, __) => const Scaffold(body: Text('password'))),
      GoRoute(
          path: '/name',
          builder: (_, s) => Scaffold(body: NameScreen(next: s.uri.queryParameters['next']))),
    ]);

Future<GoRouter> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = _router();
  await tester.pumpWidget(MaterialApp.router(
    theme: buildNotebookTheme(Brightness.light),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    routerConfig: router,
  ));
  await tester.pumpAndSettle();
  return router;
}

String _path(GoRouter r) => r.routeInformationProvider.value.uri.path;

void main() {
  late FakeRepository repo;
  setUp(() {
    repo = FakeRepository();
    Repository.instance = repo;
    myProfile.value = null;
  });

  testWidgets('asks for a name when nameChosen is false', (tester) async {
    final router = await _pump(tester);
    myProfile.value = _me(nameChosen: false);
    await askForNameIfNeeded(router);
    await tester.pumpAndSettle();
    expect(_path(router), '/name');
    expect(find.text('What should we call you?'), findsOneWidget);
  });

  testWidgets('does not ask when nameChosen is true', (tester) async {
    final router = await _pump(tester);
    myProfile.value = _me(nameChosen: true, name: 'Pina');
    await askForNameIfNeeded(router);
    await tester.pumpAndSettle();
    expect(_path(router), '/');
  });

  testWidgets('saving sends the trimmed name with nameChosen true', (tester) async {
    final router = await _pump(tester);
    router.go('/name?next=${Uri.encodeComponent('/recipe/abc')}');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), '  Pina ');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(repo.nameUpdates, [('Pina', true)]);
    expect(_path(router), '/recipe/abc');
  });

  testWidgets('empty name is refused', (tester) async {
    final router = await _pump(tester);
    router.go('/name');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(repo.nameUpdates, isEmpty);
    expect(find.text('Write a name.'), findsOneWidget);
    expect(_path(router), '/name');
  });

  testWidgets('banned word is shown', (tester) async {
    final router = await _pump(tester);
    router.go('/name');
    await tester.pumpAndSettle();
    const refused = PostgrestException(message: 'banned_word', code: 'P0001', details: 'parola');
    repo.updateError = refused;
    await tester.enterText(find.byType(EditableText), 'Parola');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    final l = await AppLocalizations.delegate.load(const Locale('en'));
    expect(find.text(errorMessage(l, refused)), findsOneWidget);
    expect(_path(router), '/name');
  });

  group('afterSignIn (a restored session or a sign-in)', () {
    testWidgets('no name yet: goes to /name, no password offer', (tester) async {
      final router = await _pump(tester);
      final account = FakePasswordAccount();
      await afterSignIn(router,
          account: account, loadProfile: () async => myProfile.value = _me(nameChosen: false));
      await tester.pumpAndSettle();
      expect(_path(router), '/name');
      expect(account.marked, isFalse);
    });

    testWidgets('name chosen: the password is offered as before', (tester) async {
      final router = await _pump(tester);
      final account = FakePasswordAccount();
      await afterSignIn(router,
          account: account, loadProfile: () async => myProfile.value = _me(nameChosen: true, name: 'Pina'));
      await tester.pumpAndSettle();
      expect(_path(router), '/password');
      expect(account.marked, isTrue);
    });

    testWidgets('two triggers at once run it once', (tester) async {
      final router = await _pump(tester);
      var loads = 0;
      Future<void> load() async {
        loads++;
        myProfile.value = _me(nameChosen: false);
      }

      await Future.wait([
        afterSignIn(router, account: FakePasswordAccount(), loadProfile: load),
        afterSignIn(router, account: FakePasswordAccount(), loadProfile: load),
      ]);
      expect(loads, 1);
    });
  });
}
