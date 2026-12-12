import 'package:cookbook/data/models.dart';
import 'package:cookbook/data/repository.dart';
import 'package:cookbook/ui/session.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:cookbook/ui/widgets/cook_avatar.dart';
import 'package:cookbook/ui/widgets/paper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

const _wide = Size(1440, 900);
const _phone = Size(390, 844);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

// A drawing or ink in the picker, by its name.
Finder _option(String label) =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.button == true && w.properties.label == label);

// The editor's big preview of my drawing.
final _preview = find.byWidgetPredicate((w) => w is CookAvatar && w.size == 96);

final _edit = find.widgetWithText(OutlinedButton, 'Edit profile');
final _change = find.widgetWithText(OutlinedButton, 'Change drawing');
final _save = find.widgetWithText(FilledButton, 'Save');

(String, String) _shown(WidgetTester tester) {
  final a = tester.widget<CookAvatar>(_preview.first);
  return (a.avatarKey, a.colorKey);
}

/// My page as saved by a newer app, with a drawing and ink this one doesn't know.
class _FromNewerApp extends FakeRepository {
  @override
  Future<Profile> profile(String id) async {
    final p = await super.profile(id);
    if (id != myId) return p;
    return Profile(id: p.id, username: p.username, displayName: p.displayName, avatarKey: 'pepper', avatarColor: 'neon');
  }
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

  for (final (name, size) in [('wide', _wide), ('phone', _phone)]) {
    testWidgets('$name: my page has my settings, not my recipes again', (tester) async {
      await pumpNotebook(tester, size: size, location: '/me');
      expect(tester.takeException(), isNull);
      expect(find.text('Ragù del giovedì'), findsNothing); // mine, on My recipes
      expect(find.widgetWithText(SectionHeading, 'Recipes'), findsNothing);
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      expect(_edit, findsOneWidget);
    });

    testWidgets('$name: someone else\'s page still lists their recipes', (tester) async {
      await pumpNotebook(tester, size: size, location: '/user/u4');
      expect(find.text('Pizza del venerdì'), findsOneWidget);
      expect(find.text('Sign out'), findsNothing);
      expect(find.text('Language'), findsNothing);
    });

    testWidgets('$name: while I edit, the settings are hidden; they come back after', (tester) async {
      await pumpNotebook(tester, size: size, location: '/me');
      await _tap(tester, _edit);
      expect(find.text('Sign out'), findsNothing);
      expect(find.text('Language'), findsNothing);
      await _tap(tester, find.widgetWithText(OutlinedButton, 'Cancel'));
      expect(find.text('Sign out'), findsOneWidget);
    });

    testWidgets('$name: a name left empty is refused', (tester) async {
      await pumpNotebook(tester, size: size, location: '/me');
      await _tap(tester, _edit);
      await tester.enterText(find.widgetWithText(TextField, 'Stefano'), '  ');
      await _tap(tester, _save);
      expect(find.text('Required'), findsOneWidget);
      expect(repo.savedAvatar, isNull);
    });
  }

  testWidgets('on a spread, Save is on the page without scrolling', (tester) async {
    await pumpNotebook(tester, size: _wide, location: '/me');
    await _tap(tester, _edit);
    final page = tester.getRect(find.ancestor(of: _save, matching: find.byType(PageScroll)));
    expect(tester.getRect(_save).bottom, lessThanOrEqualTo(page.bottom));
  });

  testWidgets('my settings are on the right page of the spread', (tester) async {
    await pumpNotebook(tester, size: _wide, location: '/me');
    final leftPage = tester.getRect(find.ancestor(of: _edit, matching: find.byType(PageScroll)));
    expect(tester.getRect(find.text('Sign out')).left, greaterThan(leftPage.right));
    expect(tester.getRect(find.text('Language')).left, greaterThan(leftPage.right));
  });

  group('editing on a spread', () {
    testWidgets('the drawings are on the right page, big; the preview on the left follows them', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpNotebook(tester, size: _wide, location: '/me');
      await _tap(tester, _edit);
      expect(tester.takeException(), isNull);
      expect(_change, findsNothing);
      expect(find.textContaining('on the right'), findsNothing);

      final leftPage = tester.getRect(find.ancestor(of: _save, matching: find.byType(PageScroll)));
      expect(tester.getRect(_option('Whisk')).left, greaterThan(leftPage.right));
      expect(tester.getSize(_option('Whisk')), const Size.square(72));
      expect(tester.getRect(_preview).right, lessThan(leftPage.right));
      expect(_shown(tester), ('lemon', 'saffron'));

      await _tap(tester, _option('Whisk'));
      await _tap(tester, _option('Plum'));
      expect(_shown(tester), ('whisk', 'plum'));
      expect(find.bySemanticsLabel('Your drawing: Whisk, Plum'), findsOneWidget);

      await _tap(tester, _save);
      expect(repo.savedAvatar, ('whisk', 'plum'));
      handle.dispose();
    });

    testWidgets('Cancel throws the new drawing away', (tester) async {
      await pumpNotebook(tester, size: _wide, location: '/me');
      await _tap(tester, _edit);
      await _tap(tester, _option('Whisk'));
      await _tap(tester, find.widgetWithText(OutlinedButton, 'Cancel'));
      expect(repo.savedAvatar, isNull);
      await _tap(tester, _edit);
      expect(_shown(tester), ('lemon', 'saffron'));
    });

    testWidgets('turning a tablet keeps what I wrote and picked', (tester) async {
      await pumpNotebook(tester, size: _wide, location: '/me');
      await _tap(tester, _edit);
      await tester.enterText(find.widgetWithText(TextField, 'Stefano'), 'Stefy');
      await _tap(tester, _option('Whisk'));

      tester.view.physicalSize = _phone;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Stefy'), findsOneWidget);
      expect(_shown(tester), ('whisk', 'saffron'));

      await _tap(tester, _change);
      expect(tester.widget<Semantics>(_option('Whisk')).properties.selected, isTrue);
    });
  });

  testWidgets('a drawing this app doesn\'t know is read out as the one shown, and kept', (tester) async {
    final handle = tester.ensureSemantics();
    final newer = _FromNewerApp();
    Repository.instance = newer;
    await pumpNotebook(tester, size: _wide, location: '/me');
    await _tap(tester, _edit);
    expect(find.bySemanticsLabel('Your drawing: Wooden spoon, Blue-black'), findsOneWidget);
    await _tap(tester, _save);
    expect(newer.savedAvatar, ('pepper', 'neon'));
    handle.dispose();
  });

  group('editing on a phone', () {
    testWidgets('Change drawing brings the drawings up; Done puts them away; Save keeps the pick', (tester) async {
      await pumpNotebook(tester, size: _phone, location: '/me');
      await _tap(tester, _edit);
      expect(_option('Whisk'), findsNothing); // in the sheet, not on the page

      await _tap(tester, _change);
      expect(tester.takeException(), isNull);
      await _tap(tester, _option('Whisk'));
      await _tap(tester, _option('Plum'));
      await _tap(tester, find.widgetWithText(FilledButton, 'Done'));
      expect(_option('Whisk'), findsNothing);
      expect(_shown(tester), ('whisk', 'plum'));

      await _tap(tester, _save);
      expect(repo.savedAvatar, ('whisk', 'plum'));
    });

    testWidgets('tapping the drawing opens the sheet too', (tester) async {
      await pumpNotebook(tester, size: _phone, location: '/me');
      await _tap(tester, _edit);
      await _tap(tester, _preview);
      expect(_option('Whisk'), findsOneWidget);
    });

    testWidgets('closing the sheet without Done keeps the pick', (tester) async {
      await pumpNotebook(tester, size: _phone, location: '/me');
      await _tap(tester, _edit);
      await _tap(tester, _change);
      await _tap(tester, _option('Whisk'));
      await tester.tapAt(const Offset(200, 20)); // above the sheet
      await tester.pumpAndSettle();
      expect(_option('Whisk'), findsNothing);
      expect(_shown(tester), ('whisk', 'saffron'));
    });

    testWidgets('the sheet opens on what I picked before', (tester) async {
      await pumpNotebook(tester, size: _phone, location: '/me');
      await _tap(tester, _edit);
      await _tap(tester, _change);
      await _tap(tester, _option('Whisk'));
      await _tap(tester, find.widgetWithText(FilledButton, 'Done'));
      await _tap(tester, _change);
      expect(tester.widget<Semantics>(_option('Whisk')).properties.selected, isTrue);
      expect(tester.widget<Semantics>(_option('Lemon')).properties.selected, isFalse);
    });

    testWidgets('Save and Cancel stay above the tabs while the page scrolls', (tester) async {
      await pumpNotebook(tester, size: _phone, location: '/me');
      await _tap(tester, _edit);
      final cancel = find.widgetWithText(OutlinedButton, 'Cancel');
      final before = tester.getRect(_save);
      expect(before.bottom, lessThan(_phone.height - 50), reason: 'on screen, above the tabs');
      expect(tester.getRect(cancel).bottom, lessThan(_phone.height - 50));

      await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.getRect(_save), before);
      // The last taste word scrolls up clear of the buttons.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.widgetWithText(TextButton, 'Learning')).bottom, lessThanOrEqualTo(before.top));
    });

    testWidgets('a name left empty says so next to Save', (tester) async {
      await pumpNotebook(tester, size: _phone, location: '/me');
      await _tap(tester, _edit);
      await tester.enterText(find.widgetWithText(TextField, 'Stefano'), '');
      await tester.tap(_save);
      await tester.pumpAndSettle();
      final required = tester.getRect(find.text('Required'));
      expect(required.bottom, lessThanOrEqualTo(tester.getRect(_save).top));
      expect(required.top, greaterThan(0));
    });

    testWidgets('turning into a spread with the sheet up puts it away; the picks stay in step', (tester) async {
      await pumpNotebook(tester, size: _phone, location: '/me');
      await _tap(tester, _edit);
      await _tap(tester, _change);
      await _tap(tester, _option('Whisk'));

      tester.view.physicalSize = _wide;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(FilledButton, 'Done'), findsNothing);
      expect(_option('Whisk'), findsOneWidget); // only the right page's
      expect(tester.widget<Semantics>(_option('Whisk')).properties.selected, isTrue);

      await _tap(tester, _option('Plum'));
      expect(_shown(tester), ('whisk', 'plum'));
      await _tap(tester, _save);
      expect(repo.savedAvatar, ('whisk', 'plum'));
    });

    testWidgets('with the text twice as big, the editor and the sheet fit', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpNotebook(tester, size: _phone, location: '/me');
      await _tap(tester, _edit);
      expect(tester.takeException(), isNull);
      await _tap(tester, _change);
      expect(tester.takeException(), isNull);
      await _tap(tester, find.widgetWithText(FilledButton, 'Done'));
      expect(tester.takeException(), isNull);
    });
  });
}
