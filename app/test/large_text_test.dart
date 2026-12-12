import 'package:cookbook/data/repository.dart';
import 'package:cookbook/ui/people_widgets.dart' show PersonRow;
import 'package:cookbook/ui/recipe_list.dart' show RecipeRow;
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/paper.dart' show Rules;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

/// The words in [row], each where it is drawn.
List<Rect> _words(WidgetTester tester, Finder row) => [
      for (final e in find.descendant(of: row, matching: find.byType(RichText)).evaluate())
        if ((e.widget as RichText).text.toPlainText().trim().isNotEmpty) tester.getRect(find.byWidget(e.widget)),
    ];

/// Every word of [row] inside it, and no two words on top of each other.
void _readable(WidgetTester tester, Finder row, String what) {
  final box = tester.getRect(row);
  final words = _words(tester, row);
  expect(words, isNotEmpty, reason: what);
  // Text may hang a little into the next line (descenders), as on paper:
  // up to 0.4 of a line, as OnRules allows.
  final room = box.inflate(Rules.pitch * 0.4);
  for (final w in words) {
    expect(room.contains(w.topLeft) && room.contains(w.bottomRight - const Offset(0.01, 0.01)), isTrue,
        reason: '$what: words drawn outside the row ($w in $box)');
  }
  for (var i = 0; i < words.length; i++) {
    for (var j = i + 1; j < words.length; j++) {
      final overlap = words[i].intersect(words[j]);
      expect(overlap.width > 0.5 && overlap.height > 0.5, isFalse, reason: '$what: words on top of each other');
    }
  }
}

void main() {
  setUp(() {
    Repository.instance = FakeRepository();
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
  });

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('phone, text at ${scale}x: lists keep every word in its row, none on another', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await pumpNotebook(tester, size: const Size(390, 844), location: '/recipes');
      expect(tester.takeException(), isNull);
      _readable(tester, find.byType(RecipeRow).first, 'a recipe');

      await pumpNotebook(tester, size: const Size(390, 844), location: '/friends');
      expect(tester.takeException(), isNull);
      _readable(tester, find.byType(PersonRow).first, 'a friend');
      _readable(tester, find.byType(PersonRow).last, 'a suggested cook');

      await pumpNotebook(tester, size: const Size(390, 844), location: '/people');
      expect(tester.takeException(), isNull);
      _readable(tester, find.byType(PersonRow).first, 'a person');
    });
  }

  testWidgets('text at 2x: the time boxes still show a week of hours whole', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpNotebook(tester, size: const Size(390, 844), location: '/new/write');
    final hours = find.descendant(of: find.bySemanticsLabel('Hours'), matching: find.byType(EditableText));
    await tester.ensureVisible(hours);
    await tester.enterText(hours, '168');
    await tester.pumpAndSettle();
    final scroll = tester.state<ScrollableState>(find.descendant(of: hours, matching: find.byType(Scrollable)));
    expect(scroll.position.maxScrollExtent, 0, reason: 'no part of "168" scrolled out of the box');
  });

  testWidgets('changing the servings is read out', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpNotebook(tester, location: '/recipe/r2');
    final servings = find.bySemanticsLabel(RegExp(r'For \d+ (people|person)'));
    expect(servings, findsWidgets);
    expect(tester.getSemantics(servings.first), isSemantics(isLiveRegion: true));
    handle.dispose();
  });

  // Every page, on a phone, with the text twice as big: nothing runs off it.
  for (final location in [
    '/friends', '/search', '/mine', '/recipes', '/people', '/about', '/me', '/user/u2', //
    '/new', '/new/write', '/recipe/r1', '/recipe/r2',
  ]) {
    testWidgets('phone, text at 2x: $location fits', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpNotebook(tester, size: const Size(390, 844), location: location);
      expect(tester.takeException(), isNull);
      // Down to the end of the page, for anything further down.
      final scrollables = find.byType(Scrollable);
      if (scrollables.evaluate().isNotEmpty) {
        await tester.drag(scrollables.first, const Offset(0, -3000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }

  // The Recipes tab in its other states, with the text twice as big.
  for (final (name, fallback, favorites) in [('following nobody', true, false), ('Favorites', false, true)]) {
    testWidgets('phone, text at 2x: /recipes, $name fits', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      if (fallback) (Repository.instance as FakeRepository).follows.clear();
      await pumpNotebook(tester, size: const Size(390, 844), location: '/recipes');
      if (favorites) {
        await tester.tap(find.text('Favorites'));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
