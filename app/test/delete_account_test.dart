import 'package:cookbook/data/repository.dart';
import 'package:cookbook/ui/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

const _confirmText = 'This deletes your account, your recipes, comments and everything else of yours, '
    'for good. Recipes others made from yours stay theirs.';

void main() {
  late FakeRepository repo;
  var signedIn = true;
  final refresh = ValueNotifier(0);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repo = FakeRepository();
    Repository.instance = repo;
    myProfile.value = null;
    signedIn = true;
    repo.onAccountDeleted = () {
      signedIn = false;
      refresh.value++;
    };
  });

  Future<GoRouter> openEditor(WidgetTester tester) async {
    final router = await pumpNotebook(tester, location: '/me', signedIn: () => signedIn, refresh: refresh);
    await _tap(tester, find.widgetWithText(OutlinedButton, 'Edit profile'));
    return router;
  }

  testWidgets('delete asks twice in plain words', (tester) async {
    final router = await openEditor(tester);
    final button = find.widgetWithText(TextButton, 'Delete my account');
    expect(button, findsOneWidget);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));

    await _tap(tester, button);
    expect(find.text(_confirmText), findsOneWidget);
    await _tap(tester, find.widgetWithText(TextButton, 'Cancel'));

    expect(find.byType(AlertDialog), findsNothing);
    expect(repo.accountsDeleted, 0);
    expect(router.state.uri.path, isNot('/login'));
  });

  testWidgets('confirming deletes then signs out', (tester) async {
    final router = await openEditor(tester);
    await _tap(tester, find.widgetWithText(TextButton, 'Delete my account'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Delete my account'));

    expect(repo.accountsDeleted, 1);
    expect(router.state.uri.path, '/login');
  });
}
