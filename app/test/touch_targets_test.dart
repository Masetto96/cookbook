import 'package:cookbook/data/repository.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

/// Every page, on a phone and on a wide screen: whatever can be tapped is at
/// least 48 px each way (Android's guideline, the stricter one) and has a
/// name for screen readers.
void main() {
  setUp(() {
    Repository.instance = FakeRepository();
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
  });

  for (final (name, size) in [('phone', const Size(390, 844)), ('wide', const Size(1440, 900))]) {
    for (final location in [
      '/friends', '/search', '/mine', '/recipes', '/people', '/about', '/me', '/user/u2', //
      '/new', '/new/write', '/recipe/r1', '/recipe/r2',
    ]) {
      testWidgets('$name: $location can be tapped with a finger, and every button has a name', (tester) async {
        await pumpNotebook(tester, size: size, location: location);
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      });
    }
  }

  // The Recipes tab in its other states: following nobody (the note), and
  // the phone's Favorites view.
  for (final (name, size) in [('phone', const Size(390, 844)), ('wide', const Size(1440, 900))]) {
    testWidgets('$name: /recipes following nobody can be tapped with a finger', (tester) async {
      (Repository.instance as FakeRepository).follows.clear();
      await pumpNotebook(tester, size: size, location: '/recipes');
      expect(find.text('You don\'t follow anyone with recipes yet, so here\'s what everyone is cooking.'), findsOneWidget);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });
  }

  testWidgets('phone: /recipes Favorites can be tapped with a finger', (tester) async {
    await pumpNotebook(tester, size: const Size(390, 844), location: '/recipes');
    await tester.tap(find.text('Favorites'));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });
}
