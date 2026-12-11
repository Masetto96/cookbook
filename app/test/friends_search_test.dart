import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/home_screen.dart' show KindChoice, PersonRow;
import 'package:cookbook/ui/recipe_list.dart' show RecipeRow;
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/paper.dart' show PageTitle;
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

const _phone = Size(390, 844);
const _wide = Size(1440, 900);
final _field = find.byKey(const ValueKey('friends-filter'));
final _typing = find.descendant(of: _field, matching: find.byType(EditableText));
final _seeAll = find.textContaining('See all');

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_typing, text);
  await tester.pumpAndSettle();
}

List<String> _friendNames(WidgetTester tester) => [
      for (final row in tester.widgetList<PersonRow>(find.byType(PersonRow))) row.person.displayName,
    ];

void main() {
  late FakeRepository repo;
  setUp(() {
    repo = FakeRepository(); // follows Giulia (u2) and Nonna Lia (u3)
    Repository.instance = repo;
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
  });

  for (final (name, size) in [('phone', _phone), ('wide', _wide)]) {
    testWidgets('$name: two friends, no search field', (tester) async {
      await pumpNotebook(tester, size: size, location: '/friends');
      expect(find.byType(PersonRow), findsNWidgets(2));
      expect(_field, findsNothing);
    });
  }

  testWidgets('phone: four friends, the field is under the title, above the friends', (tester) async {
    repo.follows.addAll(['u4', 'u5']);
    await pumpNotebook(tester, size: _phone, location: '/friends');
    expect(tester.takeException(), isNull);
    expect(_field, findsOneWidget);
    expect(find.text('Search friends'), findsOneWidget);
    expect(tester.getRect(_field).top, greaterThanOrEqualTo(tester.getRect(find.byType(PageTitle)).bottom));
    expect(tester.getRect(_field).bottom, lessThanOrEqualTo(tester.getRect(find.byType(PersonRow).first).top));
    expect(find.byType(PersonRow), findsNWidgets(3));
    expect(find.text('See all 4 people ›'), findsOneWidget);
    // Not focused on arrival: no keyboard over the recipes.
    expect(tester.widget<EditableText>(_typing).focusNode.hasFocus, isFalse);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    // The line under the field is part of it: a finger there starts typing.
    final box = tester.getRect(_field);
    expect(box.height, greaterThanOrEqualTo(48));
    await tester.tapAt(Offset(box.center.dx, box.bottom - 4));
    await tester.pump();
    expect(tester.widget<EditableText>(_typing).focusNode.hasFocus, isTrue);
  });

  testWidgets('phone: typing narrows the friends, past the first three', (tester) async {
    repo.follows.addAll(['u4', 'u5']);
    await pumpNotebook(tester, size: _phone, location: '/friends');

    await _type(tester, 'a'); // all four have an a
    expect(find.byType(PersonRow), findsNWidgets(4));
    expect(_seeAll, findsNothing);

    await _type(tester, 'giu');
    expect(_friendNames(tester), ['Giulia Rossi']);

    await _type(tester, 'nonnalia'); // her username
    expect(_friendNames(tester), ['Nonna Lia']);

    await _type(tester, '');
    expect(find.byType(PersonRow), findsNWidgets(3));
    expect(find.text('See all 4 people ›'), findsOneWidget);

    await _type(tester, '   '); // only spaces: no search
    expect(find.byType(PersonRow), findsNWidgets(3));
    expect(find.text('See all 4 people ›'), findsOneWidget);
  });

  testWidgets('phone: no match says so, and the recipes stay', (tester) async {
    repo.follows.addAll(['u4', 'u5']);
    await pumpNotebook(tester, size: _phone, location: '/friends');
    await _type(tester, 'zz');
    expect(find.text('No friends match “zz”'), findsOneWidget);
    expect(find.byType(PersonRow), findsNothing);
    expect(_seeAll, findsNothing);
    expect(find.text('Branzino al forno'), findsOneWidget);
  });

  testWidgets('wide: typing narrows the left page only', (tester) async {
    repo.follows.addAll(['u4', 'u5']);
    await pumpNotebook(tester, size: _wide, location: '/friends');
    expect(tester.takeException(), isNull);
    expect(find.byType(PersonRow), findsNWidgets(4));
    expect(_field, findsOneWidget);

    await _type(tester, 'marco');
    expect(_friendNames(tester), ['Marco Bianchi']);
    expect(find.text('Branzino al forno'), findsOneWidget); // Giulia's, still on the right

    await _type(tester, 'zz');
    expect(find.text('No friends match “zz”'), findsOneWidget);
  });

  testWidgets('the search stays through a reload', (tester) async {
    repo.follows.addAll(['u4', 'u5']);
    await pumpNotebook(tester, size: _phone, location: '/friends');
    await _type(tester, 'giu');
    followsChanged.value++;
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(_typing).controller.text, 'giu');
    expect(_friendNames(tester), ['Giulia Rossi']);
  });

  testWidgets('dropping to three friends hides the field and clears the search', (tester) async {
    repo.follows.addAll(['u4', 'u5']);
    await pumpNotebook(tester, size: _phone, location: '/friends');
    await _type(tester, 'marco');
    expect(_friendNames(tester), ['Marco Bianchi']);

    repo.follows.remove('u4');
    followsChanged.value++;
    await tester.pumpAndSettle();
    expect(_field, findsNothing);
    expect(_friendNames(tester), unorderedEquals(['Giulia Rossi', 'Nonna Lia', 'Anna']));

    // Back to four: the field is empty again, nothing hidden.
    repo.follows.add('u4');
    followsChanged.value++;
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(_typing).controller.text, isEmpty);
    expect(find.byType(PersonRow), findsNWidgets(3));
  });

  testWidgets('wide: with the field, the recipes stay level with the first friend', (tester) async {
    await pumpNotebook(tester, size: _wide, location: '/friends');
    double offset() => tester.getRect(find.byType(KindChoice)).top - tester.getRect(find.byType(PersonRow).first).top;
    expect(_field, findsNothing);
    final without = offset();

    repo.follows.addAll(['u4', 'u5']);
    followsChanged.value++;
    await tester.pumpAndSettle();
    expect(_field, findsOneWidget);
    expect(offset(), closeTo(without, 0.5));
  });

  testWidgets('phone: the empty line brings the keyboard back after Back hid it', (tester) async {
    repo.follows.addAll(['u4', 'u5']);
    await pumpNotebook(tester, size: _phone, location: '/friends');
    await _type(tester, 'giu');
    expect(tester.testTextInput.isVisible, isTrue);
    // Android's Back hides the keyboard; the field keeps its focus.
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse);
    expect(tester.widget<EditableText>(_typing).focusNode.hasFocus, isTrue);

    final box = tester.getRect(_field);
    await tester.tapAt(Offset(box.center.dx, box.bottom - 4));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
  });

  for (final (name, size) in [('phone', _phone), ('wide', _wide)]) {
    testWidgets('$name: typing redraws the friends, not the recipes', (tester) async {
      repo.follows.addAll(['u4', 'u5']);
      await pumpNotebook(tester, size: size, location: '/friends');
      final recipe = find.byType(RecipeRow).first;
      final before = tester.widget<RecipeRow>(recipe);
      await _type(tester, 'giu');
      expect(_friendNames(tester), ['Giulia Rossi']);
      expect(identical(tester.widget<RecipeRow>(recipe), before), isTrue, reason: 'the recipes were rebuilt');
    });
  }

  test('the words are in all four languages', () {
    const hints = {
      'en': 'Search friends',
      'es': 'Busca entre tus amistades',
      'fr': 'Cherche parmi tes ami·es',
      'it': 'Cerca tra le amicizie',
    };
    const noMatch = {
      'en': 'No friends match “x”',
      'es': 'Ninguna amistad coincide con «x»',
      'fr': 'Aucun·e ami·e ne correspond à « x »',
      'it': 'Nessuna amicizia corrisponde a «x»',
    };
    for (final code in hints.keys) {
      final l = lookupAppLocalizations(Locale(code));
      expect(l.friendsFilterHint, hints[code], reason: code);
      expect(l.friendsNoMatch('x'), noMatch[code], reason: code);
    }
  });
}
