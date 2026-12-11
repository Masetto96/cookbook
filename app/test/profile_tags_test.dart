import 'package:cookbook/data/repository.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/tag_words.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  late FakeRepository repo;
  setUp(() {
    repo = FakeRepository();
    Repository.instance = repo;
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
  });

  for (final (name, size) in [('wide', const Size(1440, 900)), ('phone', const Size(390, 844))]) {
    testWidgets('$name: someone\'s page says how they cook, in words for a person', (tester) async {
      await pumpNotebook(tester, size: size, location: '/user/u4'); // Marco: baking
      expect(tester.takeException(), isNull);
      expect(find.text('Baker'), findsOneWidget);
      expect(find.text('Baking'), findsNothing);
    });

    testWidgets('$name: a page without tastes says nothing about them', (tester) async {
      await pumpNotebook(tester, size: size, location: '/user/u2');
      expect(find.text('In the kitchen'), findsNothing);
      await pumpNotebook(tester, size: size, location: '/me');
      expect(find.text('In the kitchen'), findsNothing);
    });

    testWidgets('$name: I tick my tastes on my page; they are saved and shown', (tester) async {
      await pumpNotebook(tester, size: size, location: '/me');
      await _tap(tester, find.widgetWithText(OutlinedButton, 'Edit profile'));
      expect(tester.takeException(), isNull);
      expect(find.text('In the kitchen'), findsOneWidget);
      // All twelve, the profile-only ones too.
      expect(find.widgetWithText(TextButton, 'Still learning'), findsOneWidget);
      // Each word is big enough to tap. (The page's text fields are a rule
      // tall, so the whole-page guideline can't be asked here.)
      for (final e in find.descendant(of: find.byType(WordToggles), matching: find.byType(TextButton)).evaluate()) {
        expect(e.size!.height, greaterThanOrEqualTo(44));
        expect(e.size!.width, greaterThanOrEqualTo(44));
      }

      await _tap(tester, find.widgetWithText(TextButton, 'Feeds a crowd'));
      await _tap(tester, find.widgetWithText(TextButton, 'Veggie lover'));
      await _tap(tester, find.widgetWithText(TextButton, 'Baker'));
      await _tap(tester, find.widgetWithText(TextButton, 'Baker')); // and off again
      expect(tester.takeException(), isNull);

      await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
      expect(repo.myTastes, ['vegetarian', 'crowd']);
      expect(find.text('Veggie lover · Feeds a crowd'), findsOneWidget);
    });
  }

  testWidgets('the editor starts from my tastes; cancelling keeps them', (tester) async {
    repo.myTastes = ['spicy'];
    await pumpNotebook(tester, location: '/me');
    expect(find.text('Likes it hot'), findsOneWidget);
    await _tap(tester, find.widgetWithText(OutlinedButton, 'Edit profile'));
    await _tap(tester, find.widgetWithText(TextButton, 'Sunday cook'));
    await _tap(tester, find.widgetWithText(OutlinedButton, 'Cancel'));
    expect(repo.myTastes, ['spicy']);
    expect(find.text('Likes it hot'), findsOneWidget);
  });
}
