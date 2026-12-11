import 'package:cookbook/data/repository.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

/// An ink outline drawn over something (the focus ring of PaperTap and the
/// margin buttons).
final _ring = find.byWidgetPredicate(
  (w) => w is Container && w.foregroundDecoration is BoxDecoration && (w.foregroundDecoration! as BoxDecoration).border != null,
);

/// The name screen readers give the place that has keyboard focus.
String? _focusedName() {
  final context = FocusManager.instance.primaryFocus?.context;
  String? name;
  context?.visitAncestorElements((e) {
    final w = e.widget;
    if (w is Semantics && (w.properties.label ?? '').isNotEmpty) {
      name = w.properties.label;
      return false;
    }
    return true;
  });
  return name;
}

void main() {
  setUp(() {
    Repository.instance = FakeRepository();
    myProfile.value = null;
    themeMode.value = ThemeMode.light;
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('phone, keyboard: the margin buttons and the ways to add a recipe show where focus is', (tester) async {
    await pumpNotebook(tester, size: const Size(390, 844), location: '/new');
    const expected = ['Close the notebook', 'What is this?', 'Dark pages', 'Write it myself', 'Record by voice', 'From a link'];
    final ringed = <String>{};
    for (var i = 0; i < 40 && ringed.length < expected.length; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final name = _focusedName();
      if (name == null || !expected.contains(name)) continue;
      final focused = FocusManager.instance.primaryFocus!.context!;
      final ring = find.descendant(of: find.byElementPredicate((e) => e == focused), matching: _ring);
      expect(ring, findsOneWidget, reason: '"$name" has focus but shows no outline');
      ringed.add(name);
    }
    expect(ringed, containsAll(expected), reason: 'each reached with Tab');
  });

  testWidgets('wide, keyboard: the left page first, then the right, then the tabs', (tester) async {
    await pumpNotebook(tester, size: const Size(1440, 900), location: '/friends');
    final middle = tester.getSize(find.byType(MaterialApp)).width / 2;
    final sides = <String>[];
    for (var i = 0; i < 14; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final context = FocusManager.instance.primaryFocus!.context!;
      final x = tester.getRect(find.byElementPredicate((e) => e == context)).center.dx;
      // Past the pages: the logo in the margin, then the index tabs.
      if (x < 60 || x > middle + 300) break;
      final side = x < middle ? 'left' : 'right';
      if (sides.isEmpty || sides.last != side) sides.add(side);
    }
    expect(sides, ['left', 'right'], reason: 'not back and forth between the pages');
  });
}
