import 'dart:async';

import 'package:cookbook/data/repository.dart';
import 'package:cookbook/router.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/paper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

/// The router looks at its redirects again only when signing in or out
/// changes something: go_router's refresh pushes a pushed page again, and
/// its onExit then asks "Leave?" as if it were being left.
void main() {
  late StreamController<String> auth;
  late bool signedIn;

  setUp(() {
    Repository.instance = FakeRepository();
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
    auth = StreamController<String>.broadcast(sync: true);
    signedIn = true;
  });

  tearDown(() => auth.close());

  test('tells only when signed in changes', () async {
    final changes = SignInChanges(auth.stream, () => signedIn);
    addTearDown(changes.dispose);
    var told = 0;
    changes.addListener(() => told++);

    auth.add('tokenRefreshed');
    auth.add('userUpdated');
    expect(told, 0);

    signedIn = false;
    auth.add('signedOut');
    auth.add('signedOut');
    expect(told, 1);

    signedIn = true;
    auth.add('signedIn');
    expect(told, 2);
  });

  Finder title() => find.descendant(
      of: find.byWidgetPredicate((w) => w is RuledField && w.hint == 'Name of the dish'), matching: find.byType(EditableText));

  testWidgets('a token refresh while writing asks nothing and keeps the page', (tester) async {
    final changes = SignInChanges(auth.stream, () => signedIn);
    addTearDown(changes.dispose);
    final router = await pumpNotebook(tester, location: '/new', refresh: changes);
    await tester.tap(find.text('Write it myself'));
    await tester.pumpAndSettle();
    await tester.enterText(title(), 'Pane nuovo');
    await tester.pumpAndSettle();

    auth.add('tokenRefreshed');
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(router.state.uri.path, '/new/write');
    expect(tester.widget<EditableText>(title()).controller.text, 'Pane nuovo');
  });

  testWidgets('signing out still goes to the login page', (tester) async {
    final changes = SignInChanges(auth.stream, () => signedIn);
    addTearDown(changes.dispose);
    final GoRouter router = await pumpNotebook(tester, location: '/new', signedIn: () => signedIn, refresh: changes);

    signedIn = false;
    auth.add('signedOut');
    await tester.pumpAndSettle();

    expect(router.state.uri.path, '/login');
  });
}
